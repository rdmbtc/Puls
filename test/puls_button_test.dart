import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puls/core/theme/app_theme.dart';
import 'package:puls/core/widgets/puls_button.dart';

Widget _host(Widget child, {bool reduced = false, double textScale = 1}) =>
    MaterialApp(
      theme: PulsTheme.dark(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: reduced,
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: Scaffold(body: Center(child: child)),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('dev.erykkruk/haptic_kit'), (_) async => null);
  });

  testWidgets('pointer and keyboard activate once per action', (tester) async {
    var taps = 0;
    await tester.pumpWidget(_host(PulsButton(
      label: 'Open market',
      onTap: () => taps++,
    )));
    await tester.tap(find.byType(PulsButton));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(taps, 3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('loading remains readable, announces state and blocks activation',
      (tester) async {
    final semantics = tester.ensureSemantics();
    var taps = 0;
    await tester.pumpWidget(_host(
        PulsButton(
          label: 'Confirm trade',
          loading: true,
          trailing: false,
          onTap: () => taps++,
        ),
        reduced: true));
    await tester.tap(find.byType(PulsButton));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(taps, 0);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
        tester.getSemantics(find.bySemanticsLabel('Confirm trade')),
        matchesSemantics(
          label: 'Confirm trade',
          value: 'Loading',
          isButton: true,
          hasEnabledState: true,
          isEnabled: false,
          isLiveRegion: true,
          textDirection: TextDirection.ltr,
        ));
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('disabled button cannot be activated', (tester) async {
    var taps = 0;
    await tester.pumpWidget(_host(PulsButton(
      label: 'Unavailable',
      enabled: false,
      onTap: () => taps++,
    )));
    await tester.tap(find.byType(PulsButton));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(taps, 0);
  });

  testWidgets('large text wraps on a narrow viewport without clipping',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_host(
      Padding(
        padding: const EdgeInsets.all(16),
        child: PulsButton(
          label: 'Connect your wallet to confirm this trade',
          onTap: () {},
        ),
      ),
      textScale: 2,
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final labelRect =
        tester.getRect(find.text('Connect your wallet to confirm this trade'));
    final buttonRect = tester.getRect(find.byType(PulsButton));
    expect(buttonRect.contains(labelRect.topLeft), isTrue);
    expect(buttonRect.contains(labelRect.bottomRight), isTrue);
    expect(buttonRect.height, greaterThan(54));
  });
}
