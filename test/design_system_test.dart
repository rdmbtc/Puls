import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puls/app/puls_app_state.dart';
import 'package:puls/core/services/walrus_proof_service.dart';
import 'package:puls/core/theme/app_theme.dart';
import 'package:puls/core/widgets/walrus_proof_badge.dart';
import 'package:puls/data/mock/mock_market_repository.dart';
import 'package:puls/features/agent/proof_view.dart';
import 'package:puls/features/agent/walrus_proofs_feed.dart';
import 'package:puls/features/feed/prediction_feed_card.dart';

void main() {
  group('brand/DESIGN.md alignment', () {
    test('dark theme tokens match brand/DESIGN.md', () {
      final theme = PulsTheme.dark();
      final puls = theme.extension<PulsThemeColors>()!;

      expect(puls.bg, const Color(0xFF0A0E1A));
      expect(puls.surface, const Color(0xFF121829));
      expect(puls.surfaceRaised, const Color(0xFF1B2236));
      expect(puls.border, const Color(0xFF222B40));
      expect(puls.borderStrong, const Color(0xFF303B54));
      expect(puls.text, const Color(0xFFEAF0FF));
      expect(puls.textMuted, const Color(0xFF9AA6C0));
      expect(puls.textSubtle, const Color(0xFF5E6A85));
      expect(puls.yes, const Color(0xFF2DD4BF));
      expect(puls.no, const Color(0xFFF87171));
      expect(PulsColors.brandMint, const Color(0xFF34E5C0));
      expect(PulsColors.pulsePink, const Color(0xFFF65FA9));
    });

    test('pulsCardDecoration in dark mode is matte without neon glow shadows',
        () {
      final puls = PulsTheme.dark().extension<PulsThemeColors>()!;
      final deco = pulsCardDecoration(puls, isDark: true, raised: true);
      expect(deco.color, const Color(0xFF121829));
      expect(deco.boxShadow, isNull);
    });

    testWidgets('PredictionFeedCard renders tabular YES/NO percentages',
        (tester) async {
      final market = MockMarketRepository().markets.first;
      final yesPct = (market.yesPrice * 100).round();
      final noPct = 100 - yesPct;

      await tester.pumpWidget(
        MaterialApp(
          theme: PulsTheme.dark(),
          home: Scaffold(
            body: PredictionFeedCard(
              market: market,
              isWatchlisted: false,
              onWatchlist: () {},
              onDetails: () {},
              onChoose: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('$yesPct%'), findsOneWidget);
      expect(find.text('$noPct%'), findsOneWidget);
    });

    testWidgets('ArcWalrusProofSection renders Arc + Walrus Proof block',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: PulsTheme.dark(),
          home: const Scaffold(
            body: ArcWalrusProofSection(
              marketId: 'test-market-id',
              contractAddress: '0x1234567890abcdef1234567890abcdef12345678',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Arc + Walrus Proof'), findsOneWidget);
      expect(find.text('Arc Contract'), findsOneWidget);
      expect(find.text('ARC TESTNET'), findsOneWidget);
    });

    testWidgets(
        'ArcWalrusProofSection renders populated Walrus + Arcscan proof links',
        (tester) async {
      const proof = WalrusProofRecord(
        marketId: 'm-123',
        sha256Hash: '0xabc123',
        morseEntryId: '0xmorseentry1234567890abcdef',
        walrusBlobId: 'walrus_blob_1234567890abcdef',
        proofType: 1,
        anchorTxHash: '0xanchortx1234567890abcdef',
        arcChainId: 5042002,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: PulsTheme.dark(),
          home: const Scaffold(
            body: ArcWalrusProofSection(
              marketId: 'm-123',
              initialProof: proof,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Arc + Walrus Proof'), findsOneWidget);
      expect(find.text('PROOF RECORD'), findsOneWidget);
      expect(find.text('Walrus Blob ID'), findsOneWidget);
      expect(find.text('Morse Entry'), findsOneWidget);
      expect(find.text('Arcscan Tx'), findsOneWidget);
      expect(find.text('Verify SHA-256'), findsOneWidget);
    });

    testWidgets('ProofView tabNotifier switches directly to Walrus sub-tab',
        (tester) async {
      final notifier = ValueNotifier<int>(0);
      addTearDown(notifier.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: PulsTheme.dark(),
          home: Scaffold(body: ProofView(tabNotifier: notifier)),
        ),
      );

      notifier.value = 2;
      await tester.pump();

      expect(find.byType(WalrusProofsFeed), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    test('PulsAppState defaults to dark-first ThemeMode.dark', () {
      final state = PulsAppState(mockRepo: MockMarketRepository());
      expect(state.themeMode, ThemeMode.dark);
    });
  });
}
