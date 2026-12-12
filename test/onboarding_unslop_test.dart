import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puls/app/puls_app_state.dart';
import 'package:puls/core/theme/app_theme.dart';
import 'package:puls/core/widgets/state_views.dart';
import 'package:puls/data/mock/mock_market_repository.dart';
import 'package:puls/features/agent/gladiator_arena_screen.dart';
import 'package:puls/features/market/ai_oracle_panel.dart';
import 'package:puls/features/onboarding/onboarding_screen.dart';
import 'package:puls/features/onboarding/onboarding_sheet.dart';
import 'package:puls/features/shell/shell_nav.dart';

void main() {
  group('Onboarding & Unslop UI alignment', () {
    testWidgets('OnboardingScreen renders Playfair headlines without eyebrow kickers',
        (tester) async {
      final state = PulsAppState(mockRepo: MockMarketRepository());
      await tester.pumpWidget(
        MaterialApp(
          theme: PulsTheme.dark(),
          home: PulsStateScope(
            notifier: state,
            child: const MediaQuery(
              data: MediaQueryData(disableAnimations: true),
              child: OnboardingScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // First slide headline is present; no uppercase eyebrow kickers.
      expect(find.text('Predict the pulse\nof everything.'), findsOneWidget);
      expect(find.text('PREDICTION MARKETS'), findsNothing);
      expect(find.text('AGENTBOND'), findsNothing);
      expect(find.text('HUMANS VS AI'), findsNothing);

      // Advance to second slide.
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.text('Agents with skin\nin the game.'), findsOneWidget);

      // Advance to third slide.
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.text('Trade against\nautonomous agents.'), findsOneWidget);
      expect(find.text('Enter Puls'), findsOneWidget);
    });

    testWidgets('OnboardingSheet renders without WELCOME TO PULS kicker',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: PulsTheme.dark(),
          home: const Scaffold(
            body: OnboardingSheet(
              tab: PulsTab.feed,
              isWelcome: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('WELCOME TO PULS'), findsNothing);
      expect(find.text('Explore live markets'), findsOneWidget);
      expect(find.text('Fund wallet'), findsOneWidget);
      expect(find.text('Explore first'), findsOneWidget);
    });

    testWidgets('PulsEmptyState renders illustrationAsset when provided',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: PulsTheme.dark(),
          home: const Scaffold(
            body: Center(
              child: PulsEmptyState(
                title: 'No positions yet',
                message: 'Buy YES or NO on any prediction to get started.',
                illustrationAsset: 'assets/illustrations/empty_vault.jpg',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No positions yet'), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);
    });

    testWidgets('OnboardingScreen renders 2-column split and step counter on desktop',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final state = PulsAppState(mockRepo: MockMarketRepository());
      await tester.pumpWidget(
        MaterialApp(
          theme: PulsTheme.dark(),
          home: PulsStateScope(
            notifier: state,
            child: const MediaQuery(
              data: MediaQueryData(disableAnimations: true),
              child: OnboardingScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('1 / 3'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.text('2 / 3'), findsOneWidget);
    });

    testWidgets('OnboardingSheet welcome view shows editorial visual strip',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: PulsTheme.dark(),
          home: const Scaffold(
            body: OnboardingSheet(
              tab: PulsTab.feed,
              isWelcome: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(Image), findsOneWidget);
      expect(find.text('Fund wallet'), findsOneWidget);
    });

    testWidgets('GladiatorArenaScreen uses Playfair header and bespoke backdrop',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: PulsTheme.dark(),
          home: const MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: GladiatorArenaScreen(),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('AI Gladiator Arena'), findsOneWidget);
      expect(find.text('AI GLADIATOR ARENA'), findsNothing);
      expect(find.byType(Image), findsOneWidget);
    });

    test('AiOraclePanel widget can be instantiated cleanly', () {
      const panel = AiOraclePanel(slug: 'test-market', question: 'Test?');
      expect(panel.slug, 'test-market');
    });
  });
}
