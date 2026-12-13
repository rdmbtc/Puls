import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puls/core/theme/app_theme.dart';
import 'package:puls/data/pari/pari_models.dart';
import 'package:puls/features/market/pari/pari_market_widgets.dart';

import 'pari_api_test.dart' as fixtures;

const _generatedQuestion = 'Will Coinbase BTC/USD spot exceed \$47780.90 at '
    '2026-12-14T01:47:37.000Z? '
    'Resolve from first Coinbase spot at/after deadline.';

Widget _overview(String question) {
  final json = fixtures.market()
    ..['question'] = question
    ..['resolved'] = false
    // Deliberately distinct from the price observation time in the question.
    ..['deadline'] = 4102444800;
  return MaterialApp(
    theme: PulsTheme.dark(),
    home: Scaffold(
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: PariMarketOverview(
            market: PariMarket.fromJson(json),
            pools: const SizedBox.shrink(),
            isTestnet: false,
          ),
        ),
      ),
    ),
  );
}

void main() {
  test('makes generated Coinbase headings readable without changing precision',
      () {
    expect(pariQuestionLabel(_generatedQuestion),
        'Will Bitcoin exceed \$47,780.90?');
    expect(
        pariQuestionLabel('Will Coinbase ETH/USD spot exceed \$1234567.001 at '
            '2026-12-14T01:47:37Z?'),
        'Will Ethereum exceed \$1,234,567.001?');
  });

  test('preserves unfamiliar questions and invalid Coinbase conditions', () {
    final questions = [
      'Will Bitcoin exceed \$50,000 before the end of 2026?',
      _generatedQuestion.replaceFirst('BTC/USD', 'UNKNOWN/USD'),
      _generatedQuestion.replaceFirst('2026-12-14', '2026-13-14'),
      _generatedQuestion.replaceFirst('01:47:37', '25:47:37'),
      _generatedQuestion.replaceFirst('at/after', 'before'),
    ];
    for (final question in questions) {
      expect(pariQuestionLabel(question), question);
    }
  });

  testWidgets('keeps source and observation time accessible after shortening',
      (tester) async {
    await tester.pumpWidget(_overview(_generatedQuestion));
    expect(find.text('Will Bitcoin exceed \$47,780.90?'), findsOneWidget);
    expect(find.text('Coinbase · BTC/USD'), findsOneWidget);
    expect(
        find.text('Price check · Dec 14, 2026 · 01:47:37 UTC'), findsOneWidget);
    expect(find.text('Betting closes'), findsOneWidget);
    expect(find.text('Jan 1, 2100 · 00:00 UTC'), findsOneWidget);
    expect(find.byKey(const ValueKey('pari-original-question')), findsNothing);

    final rules = find.byKey(const ValueKey('pari-resolution-rules'));
    await tester.ensureVisible(rules);
    await tester.tap(find.text('Resolution rules'));
    await tester.pumpAndSettle();
    final source = tester.widget<SelectableText>(
        find.byKey(const ValueKey('pari-original-question')));
    expect(source.data, _generatedQuestion);
    expect(source.data, contains('01:47:37.000Z'));
    expect(tester.takeException(), isNull);
  });

  test('normalizes dates with offsets to UTC for every market view', () {
    expect(pariDeadlineLabel(DateTime.parse('2026-12-14T06:47:37+05:00')),
        'Dec 14, 2026 · 01:47:37 UTC');
  });

  testWidgets('displays an arbitrary market question once without rewriting',
      (tester) async {
    const question = 'Will the first crewed Mars mission launch by 2035?';
    await tester.pumpWidget(_overview(question));
    expect(find.text(question), findsOneWidget);
    expect(find.byKey(const ValueKey('pari-resolution-rules')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
