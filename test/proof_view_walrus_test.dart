import 'package:flutter/material.dart';
import 'dart:convert';
import 'dart:async';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:puls/core/network/arc_network.dart';
import 'package:puls/core/services/testnet_agents.dart' show testnetAgentEvents;
import 'package:flutter_test/flutter_test.dart';
import 'package:puls/core/theme/app_theme.dart';
import 'package:puls/core/services/walrus_proof_service.dart';
import 'package:puls/features/agent/live_swarm_view.dart';
import 'package:puls/features/agent/proof_view.dart';
import 'package:puls/features/agent/walrus_proofs_feed.dart';
import 'package:puls/features/comments/comment_thread.dart';

void main() {
  final selector = ArcNetworkController.instance;
  setUp(() => selector.select(ArcNetwork.testnet));
  tearDown(() => selector.select(ArcNetwork.testnet));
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
    selector.select(ArcNetwork.mainnet);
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

    selector.select(ArcNetwork.testnet);
    await tester.pump();
    expect(find.text('Nanopayments'), findsNothing);

    // Unmount cleanly so periodic refresh timers cancel before test teardown.
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('swarm history requires a live wallet and matching Arc provenance', () {
    final data = {
      'network': 'testnet',
      'arcChainId': 5042002,
      'enabled': true,
      'events': <Map<String, dynamic>>[
        {'agentKey': 'active', 'action': 'go'},
        {'agentKey': 'active', 'paymentChainId': 5042},
        {
          'agentKey': 'active',
          'walrusProof': {'arcChainId': 5042}
        },
        {'agentKey': 'inactive', 'arcChainId': 5042002},
      ],
    };
    final agents = [
      {'key': 'active'}
    ];
    expect(testnetAgentEvents(data, agents).single['action'], 'go');
    expect(testnetAgentEvents(data, const []), isEmpty);
    selector.select(ArcNetwork.mainnet);
    expect(testnetAgentEvents(data, agents), isEmpty);
  });

  testWidgets('empty roster hides Live Swarm', (tester) async {
    final client = MockClient((request) async => http.Response('{}', 200));
    await tester.pumpWidget(MaterialApp(
      theme: PulsTheme.dark(),
      home: Scaffold(body: LiveSwarmView(client: client)),
    ));
    await tester.pump();
    expect(find.text('Swarm'), findsNothing);
    expect(
        find.text('No live agents available on Arc Testnet.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    client.close();
  });

  test('live swarm needs testnet stats and matching in-memory wallets',
      () async {
    var count = 1;
    final client = MockClient((request) async {
      final stats = request.url.path == '/api/stats';
      final response = stats
          ? {'testnetAgentsCount': count}
          : {
              'network': 'testnet',
              'arcChainId': 5042002,
              'enabled': true,
              'agents': [
                {
                  'key': 'wrong',
                  'network': 'mainnet',
                  'arcChainId': 5042,
                  'address': '0x${'1' * 40}'
                },
                {
                  'key': 'right',
                  'network': 'testnet',
                  'arcChainId': 5042002,
                  'address': '0x${'2' * 40}'
                }
              ],
            };
      return http.Response(jsonEncode(response), 200);
    });
    expect((await fetchLiveTestnetAgents(client)).single['key'], 'right');
    count = 0;
    expect(await fetchLiveTestnetAgents(client), isEmpty);
    count = 1;
    selector.select(ArcNetwork.mainnet);
    expect(await fetchLiveTestnetAgents(client), isEmpty);
    client.close();
  });

  testWidgets('old testnet responses cannot replace selected mainnet proofs',
      (tester) async {
    final old = Completer<Map<String, dynamic>>();
    await tester.pumpWidget(MaterialApp(
      theme: PulsTheme.dark(),
      home: Scaffold(body: WalrusProofsFeed(loadProofs: () async {
        if (selector.isTestnet) return old.future;
        return {'arcChainId': 5042, 'proofs': <WalrusProofRecord>[]};
      })),
    ));
    selector.select(ArcNetwork.mainnet);
    await tester.pump();
    old.complete({
      'arcChainId': 5042002,
      'totalProofs': 987,
      'proofs': <WalrusProofRecord>[]
    });
    await tester.pump();
    expect(find.text('987'), findsNothing);
    expect(find.text('Arc Mainnet receipts'), findsOneWidget);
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
          'arcChainId': 5042002,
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
                    'arcChainId': 5042002,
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
