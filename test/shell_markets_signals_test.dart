import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puls/app/puls_app.dart';
import 'package:puls/app/puls_app_state.dart';
import 'package:puls/core/theme/app_theme.dart';
import 'package:puls/core/widgets/walrus_proof_badge.dart';
import 'package:puls/data/mock/mock_market_repository.dart';
import 'package:puls/data/models/market.dart';
import 'package:puls/features/agent/agent_screen.dart';
import 'package:puls/features/agent/proof_view.dart';
import 'package:puls/features/agent/walrus_proofs_feed.dart';
import 'package:puls/features/feed/feed_screen.dart';
import 'package:puls/features/feed/prediction_feed_card.dart';
import 'package:puls/features/market/pari/pari_markets_screen.dart';
import 'package:puls/features/market/signals_marketplace.dart';
import 'package:puls/features/onboarding/onboarding_flags.dart';
import 'package:puls/features/shell/puls_bottom_nav.dart';
import 'package:puls/features/shell/puls_shell.dart';
import 'package:puls/features/shell/web_shell.dart';
import 'package:puls/features/signals/signals_screen.dart';
import 'package:puls/features/wallet/wallet_service.dart';

class _MarketState extends PulsAppState {
  _MarketState() : super(mockRepo: MockMarketRepository()) {
    reduceMotionOverride = true;
  }

  @override
  FeedStatus get feedStatus => FeedStatus.loaded;
  @override
  set feedStatus(FeedStatus _) {}
  @override
  List<Market> get feedMarkets => mockRepo.markets;
  @override
  List<Market> get markets => mockRepo.markets;
  @override
  List<String> get categories => mockRepo.categories;
}

class _SignalsWallet extends ChangeNotifier implements WalletService {
  @override
  WalletState get state => const WalletState();
  @override
  Future<Map<String, dynamic>> getSignals({String? creatorUserId}) async =>
      {'signals': []};
  @override
  Future<Map<String, dynamic>> getAgentRoster() async => {'agents': []};
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _host(Widget child) => WalletServiceScope(
      service: _SignalsWallet(),
      child: PulsStateScope(
        notifier: _MarketState(),
        child: MaterialApp(theme: PulsTheme.dark(), home: child),
      ),
    );

void main() {
  testWidgets('Agent keeps visible tabs and opens Walrus proofs', (tester) async {
    agentSubTabRequest.value = 0;
    await tester.binding.setSurfaceSize(const Size(1440, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_host(const AgentScreen()));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining('Live Swarm'), findsNothing);
    for (final label in ['Agents', 'My Agent', 'Signals', 'Proof']) {
      expect(find.widgetWithText(Tab, label), findsOneWidget);
    }
    await tester.tap(find.text('Arc + Walrus Proofs · Inspect Blob IDs & Arcscan tx'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(ProofView), findsOneWidget);
    expect(find.byType(WalrusProofsFeed), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('desktop shell opens Signals from five primary destinations',
      (tester) async {
    OnboardingFlags.markWelcomeSeen();
    await tester.binding.setSurfaceSize(const Size(1440, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_host(const WebShell()));
    await tester.pump(const Duration(milliseconds: 300));

    for (final label in ['Markets', 'Portfolio', 'Creators', 'Agent', 'Signals']) {
      expect(find.text(label), findsWidgets);
    }
    expect(find.text('Profile'), findsNothing);
    await tester.tap(find.text('Signals'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(SignalsScreen), findsOneWidget);
    expect(find.byType(SignalsMarketplace), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('Markets keeps rich prediction cards and Walrus proof loaders',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_host(const FeedScreen()));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(PredictionFeedCard), findsWidgets);
    expect(find.byType(MarketWalrusProofLoader), findsWidgets);
    expect(find.byType(PariMarketsScreen), findsNothing);
    expect(find.text('On-chain markets'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('On-chain markets'));
    await tester.tap(find.text('On-chain markets'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(PariMarketsScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('fifth navigation destination opens the shared Signals market',
      (tester) async {
    OnboardingFlags.markWelcomeSeen();
    await tester.binding.setSurfaceSize(const Size(430, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_host(const PulsShell()));
    await tester.pump(const Duration(milliseconds: 300));
    final signalsNav = find.descendant(
        of: find.byType(PulsBottomNav), matching: find.byTooltip('Signals'));
    await tester.tap(signalsNav);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(SignalsScreen), findsOneWidget);
    expect(find.byType(SignalsMarketplace), findsOneWidget);
    expect(find.text('Walrus Sealed Alpha · x402'), findsOneWidget);
    expect(find.text('No published signals yet'), findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(PulsBottomNav), matching: find.text('Profile')),
        findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
