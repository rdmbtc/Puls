import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puls/core/theme/app_theme.dart';
import 'package:puls/core/widgets/glass_card.dart';

Widget _host(Widget child, {bool reduced = false}) => MaterialApp(
      theme: PulsTheme.dark(),
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: Scaffold(body: Center(child: child)),
      ),
    );

void main() {
  testWidgets('interactive chip responds to touch and keyboard',
      (tester) async {
    var taps = 0;
    await tester.pumpWidget(_host(GlassChip(
      label: 'Saved',
      icon: Icons.bookmark_outline,
      onTap: () => taps++,
    )));

    expect(
        tester.getSize(find.byType(InkWell)).height, greaterThanOrEqualTo(44));
    await tester.tap(find.text('Saved'));
    await tester.pumpAndSettle();
    expect(taps, 1);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(taps, 2);

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(taps, 3);
  });

  testWidgets('static panels do not expose a button', (tester) async {
    await tester.pumpWidget(_host(const GlassCard(child: Text('Receipt'))));
    expect(find.byType(InkWell), findsNothing);
    expect(find.text('Receipt'), findsOneWidget);
  });

  testWidgets('OS reduced motion keeps clickable panel still during hover',
      (tester) async {
    await tester.pumpWidget(_host(
      GlassCard(
        onTap: () {},
        padding: const EdgeInsets.all(20),
        child: const Text('Inspect market'),
      ),
      reduced: true,
    ));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byType(GlassCard)));
    await tester.pumpAndSettle();

    final panel = tester.widget<AnimatedContainer>(
      find.descendant(
        of: find.byType(GlassCard),
        matching: find.byType(AnimatedContainer),
      ),
    );
    expect(panel.duration, Duration.zero);
    expect(panel.transform!.getTranslation().y, 0);
    final pressed = await tester.startGesture(
      tester.getCenter(find.byType(GlassCard)),
    );
    await tester.pump();
    expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);
    await pressed.up();
    await tester.pumpAndSettle();
  });
}
