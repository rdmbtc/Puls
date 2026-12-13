import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puls/core/widgets/lazy_indexed_stack.dart';

Widget _host({required int index, required int childCount}) {
  return MaterialApp(
    home: Scaffold(
      body: LazyIndexedStack(
        index: index,
        children: [
          for (var i = 0; i < childCount; i++)
            _CounterTab(key: ValueKey(i), label: 'Tab $i'),
        ],
      ),
    ),
  );
}

class _CounterTab extends StatefulWidget {
  const _CounterTab({super.key, required this.label});

  final String label;

  @override
  State<_CounterTab> createState() => _CounterTabState();
}

class _CounterTabState extends State<_CounterTab> {
  int _count = 0;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: TextButton(
        onPressed: () => setState(() => _count++),
        child: Text('${widget.label}: $_count'),
      ),
    );
  }
}

void main() {
  testWidgets('adding a selected tab preserves already visited tab state',
      (tester) async {
    await tester.pumpWidget(_host(index: 0, childCount: 1));
    await tester.tap(find.text('Tab 0: 0'));
    await tester.pump();

    await tester.pumpWidget(_host(index: 1, childCount: 2));

    expect(tester.takeException(), isNull);
    expect(find.text('Tab 1: 0'), findsOneWidget);

    await tester.pumpWidget(_host(index: 0, childCount: 2));

    expect(find.text('Tab 0: 1'), findsOneWidget);
  });

  testWidgets('removed tabs stay deferred when added again', (tester) async {
    await tester.pumpWidget(_host(index: 2, childCount: 3));
    await tester.tap(find.text('Tab 2: 0'));
    await tester.pump();

    await tester.pumpWidget(_host(index: 0, childCount: 1));
    expect(find.text('Tab 2: 1', skipOffstage: false), findsNothing);

    await tester.pumpWidget(_host(index: 0, childCount: 3));

    expect(tester.takeException(), isNull);
    expect(find.text('Tab 1: 0', skipOffstage: false), findsNothing);
    expect(find.text('Tab 2: 0', skipOffstage: false), findsNothing);

    await tester.pumpWidget(_host(index: 2, childCount: 3));

    expect(find.text('Tab 2: 0'), findsOneWidget);
  });
}
