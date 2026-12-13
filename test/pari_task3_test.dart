import 'dart:convert';
import 'dart:ui' show SemanticsAction, SemanticsFlag;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:puls/core/theme/app_theme.dart';
import 'package:puls/core/utils/kv_store.dart';
import 'package:puls/data/pari/pari_api_client.dart';
import 'package:puls/features/market/pari/pari_markets_screen.dart';
import 'package:puls/features/wallet/pari_wallet_bridge.dart';

import 'pari_api_test.dart' as fixtures;

const address = '0x1111111111111111111111111111111111111111';
const betKey = ValueKey('pari-bet-button');
const claimKey = ValueKey('pari-claim-button');
const multiplierKey = ValueKey('pari-current-multiplier');
const payoutKey = ValueKey('pari-current-payout');

Map<String, dynamic> openMarket({String yes = '2.96', String no = '1.49'}) =>
    fixtures.market()
      ..['resolved'] = false
      ..['claimsClosed'] = false
      ..['deadline'] = 4102444800
      ..['multiplierYes'] = yes
      ..['multiplierNo'] = no;

class ApiHarness {
  ApiHarness({Map<String, dynamic>? initial})
      : snapshot = initial ?? openMarket() {
    api = PariApiClient(client: MockClient(_respond));
  }
  Map<String, dynamic> snapshot;
  Map<String, dynamic>? nextDetail;
  bool unavailable = false;
  bool sessionUnavailable = false;
  bool previewUnavailable = false;
  bool empty = false;
  bool canClaim = true;
  bool claimed = false;
  int details = 0;
  int previews = 0;
  late final PariApiClient api;
  bool revokeOnSecondPreview = false;

  Future<http.Response> _respond(http.Request request) async {
    final path = request.url.path;
    if (unavailable ||
        (sessionUnavailable && path == '/api/pari/factory') ||
        (previewUnavailable && path.contains('/preview/'))) {
      return http.Response('unavailable', 503);
    }
    Object reply;
    switch (path) {
      case '/api/pari/status':
        reply = fixtures.status();
      case '/api/pari/factory':
        reply = fixtures.factory();
      case '/api/pari/markets':
        reply = {
          'ok': true,
          'total': empty ? 0 : 1,
          'items': empty ? [] : [snapshot],
        };
      case '/api/pari/markets/0':
        details++;
        reply = {'ok': true, 'market': nextDetail ?? snapshot};
      case '/api/pari/preview/0':
        previews++;
        reply = {
          'ok': true,
          'marketId': 0,
          'user': request.url.queryParameters['user'],
          'onChain': '2.96',
          'claimed': claimed,
          'canClaim': canClaim && !(revokeOnSecondPreview && previews > 1),
        };
      default:
        throw StateError('Unexpected endpoint $path');
    }
    return http.Response(jsonEncode(reply), 200);
  }
}

class RecordingWallet extends PariWalletActions {
  int bets = 0;
  int claims = 0;
  @override
  Future<PariWalletResult> bet(PariSession session, String marketId, bool side,
      String amountUsdc, String expectedAddress,
      {String? expectedMultiplier}) async {
    bets++;
    return const PariWalletResult(error: 'Mock wallet received bet');
  }

  @override
  Future<PariWalletResult> claim(
      PariSession session, String marketId, String expectedAddress) async {
    claims++;
    return const PariWalletResult(error: 'Mock wallet received claim');
  }
}

Widget screen(ApiHarness harness) => MaterialApp(
    theme: PulsTheme.dark(),
    home: PariMarketsScreen(api: harness.api, initialMarketId: '0'));

Widget panel(ApiHarness harness, RecordingWallet wallet) => MaterialApp(
    theme: PulsTheme.dark(),
    home: Scaffold(
        body: SingleChildScrollView(
            child: PariMarketPanel(
                market: PariMarket.fromJson(harness.snapshot),
                session: PariSession.fromApi(
                    fixtures.status(), fixtures.factory(), const PariConfig()),
                api: harness.api,
                walletAddress: address,
                walletActions: wallet,
                onConnect: () {}))));

String textAt(WidgetTester tester, Key key) =>
    tester.widget<Text>(find.byKey(key)).data!;

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    const storageKey =
        'pari_claim_5042002_${PariConfig.testnetFactory}_0_$address';
    kvRemove(storageKey);
    kvRemove('${storageKey}_pending');
  });

  testWidgets('two API pool snapshots update odds and payout on the 15s poll',
      (tester) async {
    final harness = ApiHarness();
    await tester.pumpWidget(screen(harness));
    await tester.pumpAndSettle();
    expect(textAt(tester, multiplierKey), 'Current multiplier ×2.96');
    expect(textAt(tester, payoutKey), 'Estimated payout 2.96 USDC');
    expect(
        find.text('At the current pool. Final payout is fixed at resolution.'),
        findsOneWidget);
    expect(find.text(pariPayoutWarning), findsOneWidget);
    expect(harness.details, 1);
    expect(find.text('Arc Testnet · test USDC'), findsOneWidget);
    expect(find.textContaining('TESTNET ONLY'), findsNothing);

    // The second response changes both pools and the authoritative contract odds.
    harness.snapshot = openMarket(yes: '1.90', no: '2.06')
      ..['poolYes'] = '2.20'
      ..['poolNo'] = '2.00'
      ..['poolTotal'] = '4.20';
    await tester.pump(const Duration(seconds: 14));
    await tester.pumpAndSettle();
    expect(harness.details, 1);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(harness.details, 2);
    expect(textAt(tester, multiplierKey), 'Current multiplier ×1.90');
    expect(textAt(tester, payoutKey), 'Estimated payout 1.90 USDC');
    expect(find.text('Pool 2.20 USDC'), findsOneWidget);
    final amount = find.byWidgetPredicate((widget) =>
        widget is TextField && widget.decoration?.labelText == 'Stake amount');
    await tester.enterText(amount, '2');
    await tester.pump();
    expect(textAt(tester, payoutKey), 'Estimated payout 3.80 USDC');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 15));
    expect(harness.details, 2, reason: 'Closing the screen stops polling');
    harness.api.dispose();
  });

  testWidgets('desktop outcome cards and ticket controls share the preview',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final harness = ApiHarness();
    await tester.pumpWidget(screen(harness));
    await tester.pumpAndSettle();
    expect(textAt(tester, multiplierKey), 'Current multiplier ×2.96');
    final no = find.byKey(const ValueKey('pari-outcome-no'));
    await tapVisible(tester, no);
    expect(textAt(tester, multiplierKey), 'Current multiplier ×1.49');
    expect(textAt(tester, payoutKey), 'Estimated payout 1.49 USDC');
    await tapVisible(tester, find.widgetWithText(OutlinedButton, r'$5'));
    expect(textAt(tester, payoutKey), 'Estimated payout 7.45 USDC');
    expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('pari-stake-amount')))
            .controller!
            .text,
        '5.00');
    await tapVisible(tester, find.widgetWithText(OutlinedButton, 'YES'));
    expect(textAt(tester, multiplierKey), 'Current multiplier ×2.96');
    expect(textAt(tester, payoutKey), 'Estimated payout 14.80 USDC');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    harness.api.dispose();
  });

  testWidgets('mobile outcome cards select the single stake form',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final harness = ApiHarness();
    addTearDown(harness.api.dispose);
    await tester.pumpWidget(screen(harness));
    await tester.pumpAndSettle();

    final yes = find.byKey(const ValueKey('pari-outcome-yes'));
    final no = find.byKey(const ValueKey('pari-outcome-no'));
    final amount = find.byKey(const ValueKey('pari-stake-amount'));
    expect(find.text('Stake on YES'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'YES'), findsNothing);
    expect(find.widgetWithText(OutlinedButton, 'NO'), findsNothing);
    expect(
        tester
            .getSemantics(yes)
            .getSemanticsData()
            .hasFlag(SemanticsFlag.isSelected),
        isTrue);
    expect(
        tester
            .getSemantics(no)
            .getSemanticsData()
            .hasAction(SemanticsAction.tap),
        isTrue);
    expect(tester.getTopLeft(amount).dy - tester.getBottomLeft(no).dy,
        lessThan(80));

    await tapVisible(tester, no);
    expect(
        tester
            .getSemantics(yes)
            .getSemanticsData()
            .hasFlag(SemanticsFlag.isSelected),
        isFalse);
    expect(
        tester
            .getSemantics(no)
            .getSemanticsData()
            .hasFlag(SemanticsFlag.isSelected),
        isTrue);
    expect(find.text('Stake on NO'), findsOneWidget);
    await tester.ensureVisible(amount);
    await tester.enterText(amount, '2');
    await tester.pump();
    expect(textAt(tester, payoutKey), 'Estimated payout 2.98 USDC');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('empty search and clearing preserve the selected market',
      (tester) async {
    final harness = ApiHarness();
    await tester.pumpWidget(screen(harness));
    await tester.pumpAndSettle();
    final search = find.byWidgetPredicate((widget) =>
        widget is TextField && widget.decoration?.hintText == 'Search markets');
    await tester.enterText(search, 'no-matching-market');
    await tester.pumpAndSettle();
    expect(find.text('No markets found'), findsOneWidget);
    expect(find.text(fixtures.market()['question'] as String), findsOneWidget);
    expect(textAt(tester, multiplierKey), 'Current multiplier ×2.96');
    await tapVisible(tester, find.byTooltip('Clear search'));
    expect(find.text('No markets found'), findsNothing);
    expect(find.text(fixtures.market()['question'] as String), findsOneWidget);
    expect(textAt(tester, multiplierKey), 'Current multiplier ×2.96');
    expect(tester.widget<TextField>(search).controller!.text, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    harness.api.dispose();
  });

  testWidgets('mobile market picker remains usable with the keyboard open',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    final harness = ApiHarness();
    await tester.pumpWidget(screen(harness));
    await tester.pumpAndSettle();
    final search = find.byWidgetPredicate((widget) =>
        widget is TextField && widget.decoration?.hintText == 'Search markets');
    await tester.enterText(search, 'E2E');
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Browse markets · 1'));
    expect(find.text('Choose a market'), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.pumpAndSettle();
    final pickerSearch = find.byWidgetPredicate((widget) =>
        widget is TextField &&
        widget.decoration?.hintText == 'Search by question or market ID');
    await tester.enterText(pickerSearch, 'no matching market');
    await tester.pumpAndSettle();
    expect(find.text('No markets found'), findsOneWidget);
    await tester.enterText(pickerSearch, 'E2E');
    await tester.pumpAndSettle();
    await tapVisible(
        tester, find.text(fixtures.market()['question'] as String).last);
    expect(find.text('Choose a market'), findsNothing);
    expect(textAt(tester, multiplierKey), 'Current multiplier ×2.96');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    harness.api.dispose();
  });

  testWidgets('empty markets show launch state and refresh', (tester) async {
    final harness = ApiHarness()..empty = true;
    await tester.pumpWidget(MaterialApp(
        theme: PulsTheme.dark(), home: PariMarketsScreen(api: harness.api)));
    await tester.pumpAndSettle();
    expect(find.text('Markets are launching'), findsOneWidget);
    expect(find.text('Arc Testnet · test USDC'), findsOneWidget);
    expect(find.text('Refresh'), findsWidgets);
    expect(find.byKey(betKey), findsNothing);
    expect(find.byKey(claimKey), findsNothing);
    harness.empty = false;
    await tapVisible(tester, find.widgetWithText(OutlinedButton, 'Refresh'));
    expect(find.text('×2.96'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    harness.api.dispose();
  });

  testWidgets(
      'an authoritative empty catalog clears the previously open market',
      (tester) async {
    final harness = ApiHarness();
    await tester.pumpWidget(screen(harness));
    await tester.pumpAndSettle();
    expect(find.text('×2.96'), findsOneWidget);
    expect(harness.details, 1);
    harness.empty = true;
    await tester.pump(const Duration(seconds: 15));
    await tester.pumpAndSettle();
    expect(find.text('Markets are launching'), findsOneWidget);
    expect(find.text('×2.96'), findsNothing);
    expect(find.byKey(betKey), findsNothing);
    expect(find.byKey(claimKey), findsNothing);
    expect(harness.details, 1, reason: 'No detail fetch for an empty catalog');
    await tester.pumpWidget(const SizedBox.shrink());
    harness.api.dispose();
  });

  testWidgets('API outage keeps last pools with timestamp and retry',
      (tester) async {
    final harness = ApiHarness();
    await tester.pumpWidget(screen(harness));
    await tester.pumpAndSettle();
    harness.unavailable = true;
    await tester.pump(const Duration(seconds: 15));
    await tester.pumpAndSettle();
    expect(find.text('×2.96'), findsOneWidget);
    expect(find.text('Pool 1.00 USDC'), findsOneWidget);
    expect(find.textContaining(RegExp(r'last updated \d{2}:\d{2}')),
        findsOneWidget);
    expect(find.text('Retry'), findsWidgets);
    harness.unavailable = false;
    await tapVisible(tester, find.text('Retry').first);
    expect(
        find.textContaining(RegExp(r'last updated \d{2}:\d{2}')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    harness.api.dispose();
  });

  testWidgets('RPC/session failure preserves pools and hides claim',
      (tester) async {
    final harness = ApiHarness(initial: fixtures.market())
      ..sessionUnavailable = true;
    await tester.pumpWidget(screen(harness));
    await tester.pumpAndSettle();
    expect(find.text('×2.96'), findsOneWidget);
    expect(find.text('×1.49'), findsOneWidget);
    expect(find.text('Pool 1.00 USDC'), findsOneWidget);
    expect(find.byKey(claimKey), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    harness.api.dispose();
  });

  testWidgets('RPC preview failure keeps pools and hides claim',
      (tester) async {
    final harness =
        ApiHarness(initial: fixtures.market()..['claimsClosed'] = false)
          ..previewUnavailable = true;
    await tester.pumpWidget(panel(harness, RecordingWallet()));
    await tester.pumpAndSettle();
    expect(find.text('×2.96'), findsOneWidget);
    expect(find.byKey(claimKey), findsNothing);
    expect(find.text('Unable to check payout. Refresh to try again.'),
        findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    harness.api.dispose();
  });

  testWidgets('claim rechecks canClaim and never sends a revoked claim',
      (tester) async {
    final harness =
        ApiHarness(initial: fixtures.market()..['claimsClosed'] = false)
          ..revokeOnSecondPreview = true;
    final wallet = RecordingWallet();
    await tester.pumpWidget(panel(harness, wallet));
    await tester.pumpAndSettle();
    expect(
        tester.widget<FilledButton>(find.byKey(claimKey)).onPressed, isNotNull);
    await tapVisible(tester, find.byKey(claimKey));
    expect(harness.previews, greaterThanOrEqualTo(2));
    expect(wallet.claims, 0);
    expect(find.byKey(claimKey), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    harness.api.dispose();
  });

  for (final continueBet in [false, true]) {
    testWidgets(
        'odds drop above 5% requires ${continueBet ? 'acceptance' : 'confirmation and cancellation'}',
        (tester) async {
      final harness = ApiHarness()..nextDetail = openMarket(yes: '2.81');
      final wallet = RecordingWallet();
      await tester.pumpWidget(panel(harness, wallet));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byKey(betKey));
      expect(wallet.bets, 0);
      expect(find.text('Odds changed from ×2.96 to ×2.81. Continue?'),
          findsOneWidget);
      await tapVisible(tester, find.text(continueBet ? 'Continue' : 'Cancel'));
      expect(wallet.bets, continueBet ? 1 : 0);
      await tester.pumpWidget(const SizedBox.shrink());
      harness.api.dispose();
    });
  }

  testWidgets('a drop of exactly 5% sends without an extra confirmation',
      (tester) async {
    final harness = ApiHarness(initial: openMarket(yes: '4.00'))
      ..nextDetail = openMarket(yes: '3.80');
    final wallet = RecordingWallet();
    await tester.pumpWidget(panel(harness, wallet));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pari-awaiting-result')), findsOneWidget);
    expect(find.text('This position did not win'), findsNothing);
    await tapVisible(tester, find.byKey(betKey));
    expect(find.byType(AlertDialog), findsNothing);
    expect(wallet.bets, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    harness.api.dispose();
  });

  testWidgets('fresh deadline checked on device prevents a closed-market bet',
      (tester) async {
    final harness = ApiHarness()..nextDetail = (openMarket()..['deadline'] = 1);
    final wallet = RecordingWallet();
    await tester.pumpWidget(panel(harness, wallet));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(betKey));
    expect(wallet.bets, 0);
    await tester.pumpWidget(const SizedBox.shrink());
    harness.api.dispose();
  });

  testWidgets('deadline revalidated after accepting changed odds',
      (tester) async {
    final harness = ApiHarness()..nextDetail = openMarket(yes: '2.81');
    final wallet = RecordingWallet();
    await tester.pumpWidget(panel(harness, wallet));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(betKey));
    expect(find.byType(AlertDialog), findsOneWidget);
    harness.nextDetail = openMarket(yes: '2.81')..['deadline'] = 1;
    await tapVisible(tester, find.text('Continue'));
    expect(wallet.bets, 0);
    expect(harness.details, 2);
    await tester.pumpWidget(const SizedBox.shrink());
    harness.api.dispose();
  });
}
