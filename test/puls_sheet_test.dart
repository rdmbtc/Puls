import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puls/core/theme/app_theme.dart';
import 'package:puls/core/widgets/puls_sheet.dart';

void main() {
  testWidgets('sheet stays above keyboard and scrolls tall content',
      (tester) async {
    tester.view.physicalSize = const Size(390, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(
      theme: PulsTheme.dark(),
      home: Builder(builder: (context) {
        return Scaffold(
          body: TextButton(
            onPressed: () => PulsSheet.show<void>(
              context,
              builder: (_) => PulsSheetSurface(
                scrollable: true,
                child: Column(
                  children: List.generate(
                      20,
                      (i) => SizedBox(
                            height: 48,
                            child: Text('Detail $i'),
                          )),
                ),
              ),
            ),
            child: const Text('Open sheet'),
          ),
        );
      }),
    ));
    await tester.tap(find.text('Open sheet'));
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final surface = tester.getRect(find.byType(PulsSheetSurface));
    expect(surface.bottom, lessThanOrEqualTo(400));
    await tester.scrollUntilVisible(
      find.text('Detail 19'),
      250,
      scrollable: find.byType(Scrollable),
    );
    expect(find.text('Detail 19').hitTestable(), findsOneWidget);
  });

  testWidgets('system reduced motion opens sheet without entrance frames',
      (tester) async {
    Duration? entranceDuration;
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(MaterialApp(
      theme: PulsTheme.dark(),
      home: Builder(
          builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => PulsSheet.show<void>(
                    context,
                    builder: (sheetContext) {
                      entranceDuration =
                          ModalRoute.of(sheetContext)!.transitionDuration;
                      return const PulsSheetSurface(child: Text('Ready'));
                    },
                  ),
                  child: const Text('Open sheet'),
                ),
              )),
    ));
    await tester.tap(find.text('Open sheet'));
    await tester.pump();
    expect(find.text('Ready').hitTestable(), findsOneWidget);
    expect(entranceDuration, Duration.zero);
  });
}
