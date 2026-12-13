import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puls/core/widgets/puls_fade_in.dart';

void main() {
  testWidgets('a system preference change finishes an entrance immediately',
      (tester) async {
    final reduced = ValueNotifier(false);
    addTearDown(reduced.dispose);
    await tester.pumpWidget(MaterialApp(
      home: ValueListenableBuilder<bool>(
        valueListenable: reduced,
        builder: (context, reduce, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
          child: child!,
        ),
        child: const PulsFadeIn(child: Text('Visible content')),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 40));
    reduced.value = true;
    await tester.pump();

    final fade = tester.widget<FadeTransition>(find.descendant(
      of: find.byType(PulsFadeIn),
      matching: find.byType(FadeTransition),
    ));
    expect(fade.opacity.value, 1);
    await tester.pumpAndSettle();
    expect(tester.binding.transientCallbackCount, 0);
  });
}
