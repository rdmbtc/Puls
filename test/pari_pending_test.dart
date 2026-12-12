import 'dart:convert';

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

const user = '0x1111111111111111111111111111111111111111';
const otherUser = '0x2222222222222222222222222222222222222222';
final hash = '0x${'a' * 64}';
final session = PariSession.fromApi(
    fixtures.status(), fixtures.factory(), const PariConfig());
String claimKey([String address = user]) =>
    'pari_claim_5042002_${PariConfig.testnetFactory}_0_$address';

class PendingWallet extends PariWalletActions {
  int sends = 0;
  bool confirmed = false;
  final bool approval;
  PendingWallet({this.approval = false});
  @override
  Future<PariWalletResult> bet(PariSession session, String marketId, bool side,
      String amountUsdc, String expectedAddress,
      {String? expectedMultiplier}) async {
    sends++;
    return PariWalletResult(
        pending: true,
        txHash: approval ? null : hash,
        approvalTxHash: approval ? hash : null);
  }

  @override
  Future<PariWalletResult> claim(
      PariSession session, String marketId, String expectedAddress) async {
    sends++;
    return PariWalletResult(pending: true, txHash: hash);
  }

  @override
  Future<PariWalletResult> receipt(PariSession session, String txHash) async =>
      PariWalletResult(txHash: txHash, pending: !confirmed);
}

PariApiClient api({bool resolved = true}) =>
    PariApiClient(client: MockClient((request) async {
      final data = switch (request.url.path) {
        '/api/pari/status' => fixtures.status(),
        '/api/pari/factory' => fixtures.factory(),
        '/api/pari/markets' => {
            'ok': true,
            'total': 1,
            'items': [fixtures.market()]
          },
        '/api/pari/markets/0' => {
            'ok': true,
            'market': fixtures.market()
              ..['resolved'] = resolved
              ..['claimsClosed'] = false
              ..['deadline'] = 4102444800
          },
        _ => {
            'ok': true,
            'marketId': 0,
            'user': request.url.queryParameters['user'],
            'onChain': '2.96',
            'claimed': false,
            'canClaim': true,
          },
      };
      return http.Response(jsonEncode(data), 200);
    }));

Widget host(Widget child) => MaterialApp(
    theme: PulsTheme.dark(),
    home: Scaffold(body: SingleChildScrollView(child: child)));

void main() {
  setUp(() {
    for (final address in [user, otherUser]) {
      kvRemove(claimKey(address));
      kvRemove('${claimKey(address)}_pending');
    }
  });

  for (final kind in ['bet', 'approval', 'claim']) {
    testWidgets('$kind stays locked across remount until receipt confirms',
        (tester) async {
      final wallet = PendingWallet(approval: kind == 'approval');
      final client = api(resolved: kind == 'claim');
      final market = PariMarket.fromJson(fixtures.market()
        ..['resolved'] = kind == 'claim'
        ..['claimsClosed'] = false
        ..['deadline'] = 4102444800);
      Widget panel() => PariMarketPanel(
          market: market,
          session: session,
          api: client,
          walletAddress: user,
          walletActions: wallet,
          onConnect: () {});
      final key =
          ValueKey(kind == 'claim' ? 'pari-claim-button' : 'pari-bet-button');
      await tester.pumpWidget(host(panel()));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(key));
      await tester.tap(find.byKey(key));
      await tester.pump();
      expect(wallet.sends, 1);
      expect(tester.widget<FilledButton>(find.byKey(key)).onPressed, isNull);
      expect(kvGet('${claimKey()}_pending'), isNotNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(host(panel()));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(find.byKey(key)).onPressed, isNull);
      await tester.pump(const Duration(seconds: 5));
      expect(tester.widget<FilledButton>(find.byKey(key)).onPressed, isNull);
      wallet.confirmed = true;
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(kvGet('${claimKey()}_pending'), isNull);
      expect(wallet.sends, 1);
      if (kind == 'claim') {
        expect(find.byKey(key), findsNothing);
        expect(find.text('Claimed'), findsOneWidget);
      } else {
        expect(
            tester.widget<FilledButton>(find.byKey(key)).onPressed, isNotNull);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      client.dispose();
    });
  }

  testWidgets('pending claim and preview do not leak to another wallet',
      (tester) async {
    final wallet = PendingWallet();
    final client = api();
    final market =
        PariMarket.fromJson(fixtures.market()..['claimsClosed'] = false);
    Widget panel(String address) => PariMarketPanel(
        market: market,
        session: session,
        api: client,
        walletAddress: address,
        walletActions: wallet,
        onConnect: () {});
    await tester.pumpWidget(host(panel(user)));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('pari-claim-button')));
    await tester.tap(find.byKey(const ValueKey('pari-claim-button')));
    await tester.pump();
    await tester.pumpWidget(host(panel(otherUser)));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<FilledButton>(
                find.byKey(const ValueKey('pari-claim-button')))
            .onPressed,
        isNotNull);
    expect(kvGet('${claimKey()}_pending'), isNotNull);
    await tester.pumpWidget(const SizedBox.shrink());
    client.dispose();
  });

  testWidgets('full market screen fits a 320 pixel viewport', (tester) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final client = api();
    await tester.pumpWidget(MaterialApp(
        theme: PulsTheme.dark(), home: PariMarketsScreen(api: client)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final canvas = tester.widget<Scaffold>(find.byType(Scaffold).first);
    expect(canvas.backgroundColor,
        PulsTheme.dark().extension<PulsThemeColors>()!.bg);
    expect(find.text('×2.96'), findsOneWidget);
    expect(find.text('×1.49'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    client.dispose();
  });
}
