import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puls/core/theme/app_theme.dart';
import 'package:puls/core/services/walrus_proof_service.dart';
import 'package:puls/features/agent/live_swarm_view.dart';
import 'package:puls/features/agent/proof_view.dart';
import 'package:puls/features/agent/walrus_proofs_feed.dart';
import 'package:puls/features/comments/comment_thread.dart';

void main() {
  test(
      'Comment.fromJson resolves agent fallback author when author map missing',
      () {
    final c = Comment.fromJson({
      'id': 'c1',
      'user_id': 'agent_swarm_atlas',
      'body': 'Bullish macro setup',
      'created_at': '2026-12-07T14:00:00Z',
    });
    expect(c.authorName, 'Atlas 📈');
    expect(c.isAgent, isTrue);
  });

  testWidgets('ProofView exposes Nanopayments, Economy, and Walrus tabs',
      (tester) async {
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

  testWidgets(
      'Live Swarm exposes Walrus and Morse proofs alongside existing views',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: PulsTheme.dark(),
      home: const Scaffold(body: LiveSwarmView()),
    ));
    expect(find.text('Swarm'), findsOneWidget);
    expect(find.text('Pulse'), findsOneWidget);
    expect(find.text('x402 Data'), findsOneWidget);
    expect(find.text('Proofs'), findsOneWidget);
    await tester.tap(find.text('Proofs'));
    await tester.pump();
    expect(find.byType(WalrusProofsFeed), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'proof feed defaults to Mainnet storage and keeps Testnet history separate',
      (tester) async {
    WalrusProofRecord receipt(String name, String network) =>
        WalrusProofRecord.fromJson({
          'marketId': name,
          'question': name,
          'sha256Hash': '0xhash',
          'walrusBlobId': 'blob-$name',
          'morseEntryId': '7',
          'walrusNetwork': network,
          'suiNetwork': network,
        });
    await tester.pumpWidget(MaterialApp(
      theme: PulsTheme.dark(),
      home: Scaffold(
          body: WalrusProofsFeed(
              loadProofs: () async => {
                    'totalProofs': 2,
                    'proofs': [
                      receipt('Current mainnet thesis', 'mainnet'),
                      receipt('Historical testnet thesis', 'testnet')
                    ],
                  })),
    ));
    await tester.pump();
    expect(find.text('Current mainnet thesis'), findsOneWidget);
    expect(find.text('Historical testnet thesis'), findsNothing);
    expect(
        find.text('Published on Walrus · Arc anchor pending'), findsOneWidget);
    await tester.tap(find.text('Testnet history'));
    await tester.pump();
    expect(find.text('Current mainnet thesis'), findsNothing);
    expect(find.text('Historical testnet thesis'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
