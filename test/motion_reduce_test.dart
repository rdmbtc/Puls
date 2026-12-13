import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puls/app/puls_app_state.dart';
import 'package:puls/core/motion.dart';
import 'package:puls/core/theme/app_theme.dart';
import 'package:puls/core/widgets/animated_count.dart';
import 'package:puls/core/widgets/pulse_dot.dart';
import 'package:puls/core/widgets/skeleton.dart';
import 'package:puls/data/mock/mock_market_repository.dart';

Widget _host(Widget child,
    {bool reduceMotion = false, bool systemReduceMotion = false}) {
  final appState = PulsAppState(mockRepo: MockMarketRepository());
  appState.reduceMotionOverride = reduceMotion;
  return PulsStateScope(
    notifier: appState,
    child: MaterialApp(
      theme: PulsTheme.dark(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: systemReduceMotion,
        ),
        child: child!,
      ),
      home: Scaffold(
        body: Center(
          child: child,
        ),
      ),
    ),
  );
}

void main() {
  group('reduce-motion', () {
    testWidgets('system preference stops loops even with app motion enabled',
        (tester) async {
      await tester.pumpWidget(_host(
        const Column(mainAxisSize: MainAxisSize.min, children: [
          Skeleton(),
          PulseDot(),
        ]),
        systemReduceMotion: true,
      ));
      await tester.pumpAndSettle();
      expect(tester.hasRunningAnimations, isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('subtree overrides cannot bypass system accessibility',
        (tester) async {
      bool? reduced;
      await tester.pumpWidget(_host(
        OverrideReduceMotion(child: Builder(builder: (context) {
          reduced = context.reduceMotion;
          return const Text('Motion');
        })),
        systemReduceMotion: true,
      ));
      expect(reduced, isTrue);
    });

    testWidgets('app preference changes rebuild motion consumers',
        (tester) async {
      final appState = PulsAppState(mockRepo: MockMarketRepository());
      appState.reduceMotionOverride = false;
      await tester.pumpWidget(PulsStateScope(
        notifier: appState,
        child: MaterialApp(home: Builder(builder: (context) {
          return Text(context.reduceMotion ? 'Reduced' : 'Animated');
        })),
      ));
      expect(find.text('Animated'), findsOneWidget);
      appState.setReduceMotion(true);
      await tester.pump();
      expect(find.text('Reduced'), findsOneWidget);
    });

    testWidgets('dramatic effects stop when system preference changes',
        (tester) async {
      var reduce = false;
      late StateSetter update;
      late BuildContext shakeContext;
      await tester.pumpWidget(StatefulBuilder(builder: (context, setState) {
        update = setState;
        return _host(
          CameraShake(child: Builder(builder: (context) {
            shakeContext = context;
            return const GlitchEffect(play: true, child: Text('Result'));
          })),
          systemReduceMotion: reduce,
        );
      }));
      expect(triggerCameraShake(shakeContext), isTrue);
      await tester.pump(const Duration(milliseconds: 80));
      update(() => reduce = true);
      await tester.pumpAndSettle();
      expect(triggerCameraShake(shakeContext), isFalse);
      expect(find.byType(ColorFiltered), findsNothing);
      expect(tester.hasRunningAnimations, isFalse);
      expect(tester.takeException(), isNull);
      update(() => reduce = false);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    // A repeating animation would make pumpAndSettle time out; if these settle,
    // the perpetual loops were correctly stopped.
    testWidgets('Skeleton stops looping', (tester) async {
      await tester.pumpWidget(_host(const Skeleton(), reduceMotion: true));
      await tester.pumpAndSettle();
      expect(find.byType(Skeleton), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('PulseDot stops looping', (tester) async {
      await tester.pumpWidget(_host(const PulseDot(), reduceMotion: true));
      await tester.pumpAndSettle();
      expect(find.byType(PulseDot), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('AnimatedCount jumps to the new value in one frame',
        (tester) async {
      double val = 10;
      late StateSetter setOuter;
      await tester.pumpWidget(_host(
        StatefulBuilder(builder: (context, setState) {
          setOuter = setState;
          return AnimatedCount(
            value: val,
            formatter: (v) => v.toStringAsFixed(0),
          );
        }),
        reduceMotion: true,
      ));
      expect(find.text('10'), findsOneWidget);

      setOuter(() => val = 90);
      await tester.pump(); // single frame — no tween under reduce-motion
      expect(find.text('90'), findsOneWidget);
    });
  });

  group('normal motion', () {
    testWidgets('AnimatedCount renders its value', (tester) async {
      await tester.pumpWidget(_host(
        AnimatedCount(value: 42, formatter: (v) => '${v.toStringAsFixed(0)}%'),
      ));
      await tester.pump();
      expect(find.text('42%'), findsOneWidget);
    });
  });
}
