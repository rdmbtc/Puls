import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puls/core/motion.dart';
import 'package:puls/core/theme/app_theme.dart';
import 'package:puls/core/widgets/puls_fade_in.dart';
import 'package:puls/data/models/market.dart';
import 'package:puls/features/agent/flash_arbitrage_screen.dart';
import 'package:puls/features/market/swipe_discovery_screen.dart';

Market _sampleMarket(String id, String question) => Market(
      id: id,
      slug: id,
      question: question,
      category: 'Crypto',
      context: '',
      yesPrice: 0.62,
      noPrice: 0.38,
      volume: '\$12K',
      liquidity: '\$5K',
      deadline: DateTime.now().add(const Duration(days: 7)),
      trend: 0.04,
      isFeatured: false,
      tags: const ['crypto'],
      history: const [0.55, 0.58, 0.62],
      comments: const [],
      news: const [],
    );

Widget _wrap(Widget child) => MaterialApp(
      theme: PulsTheme.dark(),
      home: child,
    );

void main() {
  testWidgets('PulsFadeIn works inside OverrideReduceMotion without initState assert',
      (tester) async {
    await tester.pumpWidget(
      _wrap(
        OverrideReduceMotion(
          child: const Scaffold(
            body: PulsFadeIn(
              child: Text('fade-target'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('fade-target'), findsOneWidget);
  });

  testWidgets('SwipeDiscoveryScreen drags YES/NO/SKIP and advances deck',
      (tester) async {
    final markets = [
      _sampleMarket('m1', 'Will BTC hit 120k?'),
      _sampleMarket('m2', 'Will ETH hit 5k?'),
    ];
    final choices = <String>[];

    await tester.pumpWidget(
      _wrap(
        SwipeDiscoveryScreen(
          markets: markets,
          onSwipeYes: (m) => choices.add('${m.id}:yes'),
          onSwipeNo: (m) => choices.add('${m.id}:no'),
          onSkip: (m) => choices.add('${m.id}:skip'),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Will BTC hit 120k?'), findsOneWidget);

    // Drag right -> YES stamp appears
    final gesture = await tester.startGesture(const Offset(200, 300));
    await gesture.moveBy(const Offset(90, 0));
    await tester.pump();
    expect(find.text('YES'), findsWidgets);

    // Drag back left -> NO stamp appears
    await gesture.moveBy(const Offset(-180, 0));
    await tester.pump();
    expect(find.text('NO'), findsWidgets);

    // Release below threshold -> snaps back cleanly
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.text('Will BTC hit 120k?'), findsOneWidget);

    // Fling right past threshold -> advances to m2 and fires onChoose
    await tester.fling(
      find.text('Will BTC hit 120k?'),
      const Offset(300, 0),
      1500,
    );
    await tester.pumpAndSettle();
    expect(choices, ['m1:yes']);
    expect(find.text('Will ETH hit 5k?'), findsOneWidget);
  });

  testWidgets('FlashArbitrageScreen drags APPROVE / REJECT without throwing',
      (tester) async {
    await tester.pumpWidget(_wrap(const FlashArbitrageScreen()));
    await tester.pump();

    expect(find.text('REJECT'), findsOneWidget);

    final gesture = await tester.startGesture(const Offset(200, 320));
    await gesture.moveBy(const Offset(80, 0));
    await tester.pump();
    expect(find.text('APPROVE'), findsOneWidget);

    await gesture.moveBy(const Offset(-160, 0));
    await tester.pump();
    expect(find.text('REJECT'), findsNWidgets(2));

    await gesture.up();
    await tester.pump(const Duration(milliseconds: 250));
  });
}
