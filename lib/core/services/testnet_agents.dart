import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../network/arc_network.dart';
import '../../data/pari/pari_config.dart';

bool _testnetDecision(Map row) {
  final proof = row['walrusProof'];
  return ArcNetwork.testnet.matches(row) &&
      (proof == null || (proof is Map && ArcNetwork.testnet.matches(proof)));
}

/// Match activity to the current live roster, including responses that
/// arrive after a roster refresh.
List<Map<String, dynamic>> testnetAgentEvents(
  Map feed,
  Iterable<Map<String, dynamic>> agents,
) {
  const network = ArcNetwork.testnet;
  final events = feed['events'];
  if (!ArcNetworkController.instance.isTestnet ||
      !network.matches(feed) ||
      feed['network'] != network.name ||
      feed['arcChainId'] != network.chainId ||
      feed['enabled'] != true ||
      events is! List) {
    return const [];
  }
  final keys = agents.map((agent) => agent['key']).toSet();
  return events
      .whereType<Map<String, dynamic>>()
      .where((event) =>
          keys.contains(event['agentKey']) && _testnetDecision(event))
      .toList();
}

/// Display only initialized wallets returned by the live roster.
/// A configured agent name or a historical trade alone is insufficient.
Future<List<Map<String, dynamic>>> fetchLiveTestnetAgents(
    http.Client client) async {
  if (!ArcNetworkController.instance.isTestnet) return const [];
  try {
    final responses = await Future.wait([
      for (final path in ['stats', 'agents/roster'])
        client
            .get(Uri.parse('$backendUrl/api/$path'))
            .timeout(const Duration(seconds: 15))
    ]);
    if (responses.any((r) => r.statusCode != 200) ||
        !ArcNetworkController.instance.isTestnet) {
      return const [];
    }
    final stats = jsonDecode(utf8.decode(responses.first.bodyBytes)) as Map;
    final roster = jsonDecode(utf8.decode(responses.last.bodyBytes)) as Map;
    final testnet = stats['networks']?['testnet'];
    final count = stats['testnetAgentsCount'] ?? testnet?['agents'];
    final rosterCount = roster['count'] ?? count;
    const network = ArcNetwork.testnet;
    if (count is! int ||
        count <= 0 ||
        (testnet != null &&
            (!network.matches(testnet) ||
                testnet['arcChainId'] != network.chainId ||
                testnet['agents'] != count)) ||
        !network.matches(roster) ||
        roster['network'] != network.name ||
        roster['arcChainId'] != network.chainId ||
        roster['enabled'] != true ||
        rosterCount is! int ||
        rosterCount <= 0) {
      return const [];
    }
    final keys = <String>{};
    final wallets = <String>{};
    return (roster['agents'] as List)
        .whereType<Map<String, dynamic>>()
        .where((agent) {
          final key = agent['key'];
          final address = '${agent['address']}'.toLowerCase();
          if (!network.matches(agent) ||
              agent['network'] != network.name ||
              agent['arcChainId'] != network.chainId ||
              key is! String ||
              key.trim().isEmpty ||
              !PariConfig.isEvmAddress(address) ||
              address == PariConfig.zeroAddress ||
              keys.contains(key) ||
              wallets.contains(address)) {
            return false;
          }
          keys.add(key);
          wallets.add(address);
          return true;
        })
        .take(rosterCount < count ? rosterCount : count)
        .map((agent) {
          final decisions = agent['recentDecisions'];
          final proofs = agent['walrusProofs'];
          return {
            ...agent,
            if (decisions is List)
              'recentDecisions':
                  decisions.whereType<Map>().where(_testnetDecision).toList(),
            if (proofs is List)
              'walrusProofs':
                  proofs.whereType<Map>().where(network.matches).toList(),
          };
        })
        .toList();
  } catch (_) {
    return const [];
  }
}
