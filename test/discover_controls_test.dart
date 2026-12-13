import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puls/app/puls_app_state.dart';
import 'package:puls/core/theme/app_theme.dart';
import 'package:puls/data/mock/mock_market_repository.dart';
import 'package:puls/data/models/market.dart';
import 'package:puls/features/discover/discover_screen.dart';

Market _market(String id, double volume, DateTime deadline) => Market(
      id: id,
      slug: '',
      question: 'Will $id happen?',
      category: 'Crypto',
      context: '',
      yesPrice: .6,
      noPrice: .4,
      volume: '\$${volume.toStringAsFixed(0)}',
      volume24hr: volume,
      liquidity: '\$100',
      deadline: deadline,
      trend: .02,
      isFeatured: false,
      tags: const [],
      history: const [],
      comments: const [],
      news: const [],
    );

class _DiscoverState extends PulsAppState {
  _DiscoverState() : super(mockRepo: MockMarketRepository()) {
    reduceMotionOverride = true;
  }

  @override
  FeedStatus get feedStatus => FeedStatus.loaded;
  @override
  set feedStatus(FeedStatus _) {}
  @override
  List<Market> get markets => [
        _market('Alpha', 10, DateTime(2030, 1, 1)),
        _market('Beta', 100, DateTime(2030, 2, 1)),
      ];
  @override
  List<String> get categories => const ['Crypto'];
}

void main() {
  testWidgets('Discover sorts markets and clears search on a narrow screen',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final state = _DiscoverState();
    addTearDown(state.dispose);
    await tester.pumpWidget(PulsStateScope(
      notifier: state,
      child: MaterialApp(
        theme: PulsTheme.dark(),
        home: const DiscoverScreen(),
      ),
    ));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Sort markets'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('24h volume'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Will Beta happen?')).dy,
        lessThan(tester.getTopLeft(find.text('Will Alpha happen?')).dy));

    await tester.tap(find.byTooltip('Sort markets'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ending soon'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Will Alpha happen?')).dy,
        lessThan(tester.getTopLeft(find.text('Will Beta happen?')).dy));

    await tester.enterText(find.byType(TextField), 'Alpha');
    await tester.pumpAndSettle();
    expect(find.text('Will Alpha happen?'), findsOneWidget);
    expect(find.text('Will Beta happen?'), findsNothing);
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text, '');
    expect(find.text('Will Beta happen?'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
