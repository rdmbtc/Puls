import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puls/core/theme/app_theme.dart';
import 'package:puls/features/shell/puls_bottom_nav.dart';

import 'package:puls/app/puls_app_state.dart';
import 'package:puls/data/mock/mock_market_repository.dart';

Widget _host(Widget child,
    {bool disableAnimations = false, double textScale = 1}) {
  final appState = PulsAppState(mockRepo: MockMarketRepository());
  appState.reduceMotionOverride = disableAnimations;
  return PulsStateScope(
    notifier: appState,
    child: MaterialApp(
      theme: PulsTheme.dark(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        backgroundColor: const Color(0xFF000000),
        bottomNavigationBar: child,
      ),
    ),
  );
}

// The five fixed destinations now start with Markets.
const _expectedLabels = [
  'Markets',
  'Portfolio',
  'Creators',
  'Agent',
  'Signals'
];

PulsBottomNav _nav({
  required int index,
  required ValueChanged<int> onTap,
}) =>
    PulsBottomNav(
      index: index,
      isDark: true,
      onTap: onTap,
    );

// The gliding pill is the AnimatedPositioned wearing the brand gradient.
AnimatedPositioned _pill(WidgetTester tester) =>
    tester.widget<AnimatedPositioned>(
      find.descendant(
        of: find.byType(PulsBottomNav),
        matching: find.byType(AnimatedPositioned),
      ),
    );

void main() {
  setUpAll(() async {
    final font = FontLoader(PulsColors.fontSans)
      ..addFont(rootBundle.load('assets/fonts/DMSans-Medium.ttf'))
      ..addFont(rootBundle.load('assets/fonts/DMSans-Bold.ttf'));
    await font.load();
  });

  testWidgets('renders all five tab labels', (tester) async {
    await tester.pumpWidget(_host(_nav(index: 0, onTap: (_) {})));

    for (final label in _expectedLabels) {
      expect(find.text(label), findsOneWidget);
    }
  });

  testWidgets('the single gliding pill wears the pulseGradient',
      (tester) async {
    await tester.pumpWidget(_host(_nav(index: 0, onTap: (_) {})));

    // Exactly one gliding pill, not one-per-tab.
    final pills = find.descendant(
      of: find.byType(PulsBottomNav),
      matching: find.byType(AnimatedPositioned),
    );
    expect(pills, findsOneWidget);

    final deco =
        (_pill(tester).child as DecoratedBox).decoration as BoxDecoration;
    expect(deco.gradient, PulsColors.pulseGradient);
  });

  testWidgets('the pill glides to the right as the active index advances',
      (tester) async {
    await tester.pumpWidget(_host(_nav(index: 0, onTap: (_) {})));
    final leftAt0 = _pill(tester).left!;

    await tester.pumpWidget(_host(_nav(index: 4, onTap: (_) {})));
    await tester.pumpAndSettle();
    final leftAt4 = _pill(tester).left!;

    expect(leftAt4, greaterThan(leftAt0));
  });

  testWidgets('tapping a tab reports its index', (tester) async {
    final taps = <int>[];
    await tester.pumpWidget(_host(_nav(index: 0, onTap: taps.add)));

    await tester.tap(find.text('Agent'));
    await tester.pump();
    expect(taps, [3]);
  });

  testWidgets('Signals is the fifth destination instead of Profile',
      (tester) async {
    final taps = <int>[];
    await tester.pumpWidget(_host(_nav(index: 0, onTap: taps.add)));
    expect(find.text('Profile'), findsNothing);
    await tester.tap(find.text('Signals'));
    await tester.pump();
    expect(taps, [4]);
  });

  testWidgets('tapping the active tab still fires onTap (refresh hook)',
      (tester) async {
    final taps = <int>[];
    await tester.pumpWidget(_host(_nav(index: 0, onTap: taps.add)));

    await tester.tap(find.text('Markets'));
    await tester.pump();
    expect(taps, [0]);
  });

  testWidgets('reduce-motion snaps the glide instantly (settles, no hang)',
      (tester) async {
    await tester.pumpWidget(_host(
      _nav(index: 2, onTap: (_) {}),
      disableAnimations: true,
    ));

    // A looping/long animation would hang pumpAndSettle; reduce-motion must not.
    await tester.pumpAndSettle();
    expect(_pill(tester).duration, Duration.zero);
  });

  testWidgets('keyboard Tab and Enter activate a destination', (tester) async {
    final taps = <int>[];
    await tester.pumpWidget(_host(_nav(index: 0, onTap: taps.add)));

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();

    expect(taps, [1]);
  });

  testWidgets('screen reader can activate a named destination', (tester) async {
    final semantics = tester.ensureSemantics();
    final taps = <int>[];
    await tester.pumpWidget(_host(_nav(index: 0, onTap: taps.add)));

    final node = tester.getSemantics(find.bySemanticsLabel('Signals'));
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    tester.binding.performSemanticsAction(SemanticsActionEvent(
      type: SemanticsAction.tap,
      nodeId: node.id,
      viewId: tester.view.viewId,
    ));
    await tester.pump();
    expect(taps, [4]);
    semantics.dispose();
  });

  testWidgets('fits the five labels on a standard 320 px screen',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_host(_nav(index: 0, onTap: (_) {})));

    for (final label in _expectedLabels) {
      expect(find.text(label), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'narrow dock keeps full names and tap targets at double text size',
      (tester) async {
    final semantics = tester.ensureSemantics();
    addTearDown(semantics.dispose);
    final taps = <int>[];
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester
        .pumpWidget(_host(_nav(index: 0, onTap: taps.add), textScale: 2));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Markets'), findsOneWidget);
    expect(find.text('Portfolio'), findsNothing);
    for (final label in _expectedLabels) {
      expect(find.byTooltip(label), findsOneWidget);
      final node = tester.getSemantics(find.bySemanticsLabel(label));
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      expect(
          node.flagsCollection.isSelected.toBoolOrNull(), label == 'Markets');
    }
    for (final element in find.byType(InkWell).evaluate()) {
      final target = tester.getSize(find.byWidget(element.widget));
      expect(target.width, greaterThanOrEqualTo(44));
      expect(target.height, greaterThanOrEqualTo(44));
    }

    await tester.longPress(find.byTooltip('Portfolio'));
    await tester.pumpAndSettle();
    expect(find.text('Portfolio'), findsOneWidget);
    expect(taps, isEmpty);
    Tooltip.dismissAllToolTips();
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Portfolio'));
    await tester.pump();
    expect(taps, [1]);

    await tester
        .pumpWidget(_host(_nav(index: 1, onTap: taps.add), textScale: 2));
    await tester.pumpAndSettle();
    expect(find.text('Portfolio'), findsOneWidget);
    expect(find.text('Markets'), findsNothing);
  });
}
