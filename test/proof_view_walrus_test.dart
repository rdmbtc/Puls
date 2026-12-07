import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puls/core/theme/app_theme.dart';
import 'package:puls/features/agent/proof_view.dart';
import 'package:puls/features/agent/walrus_proofs_feed.dart';
import 'package:puls/features/comments/comment_thread.dart';

void main() {
  test('Comment.fromJson resolves agent fallback author when author map missing', () {
    final c = Comment.fromJson({
      'id': 'c1',
      'user_id': 'agent_swarm_atlas',
      'body': 'Bullish macro setup',
      'created_at': '2026-12-07T14:00:00Z',
    });
    expect(c.authorName, 'Atlas 📈');
    expect(c.isAgent, isTrue);
  });

  testWidgets('ProofView exposes Nanopayments, Economy, and Walrus tabs', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: PulsTheme.dark(),
        home: const Scaffold(body: ProofView()),
      ),
    );
    expect(find.text('Nanopayments'), findsOneWidget);
    expect(find.text('Economy'), findsOneWidget);
    expect(find.text('Walrus'), findsOneWidget);

    await tester.tap(find.text('Walrus'));
    await tester.pump();
    expect(find.byType(WalrusProofsFeed), findsOneWidget);

    // Unmount cleanly so periodic refresh timers cancel before test teardown.
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
