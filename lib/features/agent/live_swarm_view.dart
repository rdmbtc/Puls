import 'dart:async';

import 'package:http/http.dart' as http;

import '../../core/services/testnet_agents.dart';
import '../../core/network/arc_network.dart';
import '../../core/widgets/puls_loader.dart';
import '../../core/widgets/tab_visibility.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/tactile.dart';
import 'humans_vs_agents_card.dart';
import 'swarm_view.dart';
import 'pulse_feed.dart';
import 'walrus_proofs_feed.dart';

export '../../core/services/testnet_agents.dart' show fetchLiveTestnetAgents;

/// "Live Swarm" — the spectator home for Puls's autonomous AI agents.
///
/// A slim toggle switches between the full agent colony (every agent in the
/// swarm), Pulse, and current Walrus + Morse publication proofs.
class LiveSwarmView extends StatefulWidget {
  const LiveSwarmView({super.key, this.client});

  final http.Client? client;

  @override
  State<LiveSwarmView> createState() => _LiveSwarmViewState();
}

class _LiveSwarmViewState extends State<LiveSwarmView> {
  int _i = 0;
  int _request = 0;
  List<Map<String, dynamic>>? _agents;
  Timer? _refresh;
  late final _client = widget.client ?? http.Client();

  @override
  void initState() {
    super.initState();
    ArcNetworkController.instance.addListener(_changeNetwork);
    TabVisibility.ensureListening();
    _load();
    _refresh = Timer.periodic(const Duration(seconds: 45), (_) {
      if (TabVisibility.visible) _load();
    });
  }

  @override
  void dispose() {
    ArcNetworkController.instance.removeListener(_changeNetwork);
    _refresh?.cancel();
    if (widget.client == null) _client.close();
    super.dispose();
  }

  void _changeNetwork() {
    ++_request;
    setState(() {
      _agents = null;
      _i = 0;
    });
    _load();
  }

  Future<void> _load() async {
    final request = ++_request;
    if (!ArcNetworkController.instance.isTestnet) return;
    final agents = await fetchLiveTestnetAgents(_client);
    if (mounted && request == _request) setState(() => _agents = agents);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    final agents = _agents;
    if (!ArcNetworkController.instance.isTestnet) {
      return const WalrusProofsFeed();
    }
    if (agents == null) return const PulsLoader();
    if (agents.isEmpty) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('No live agents available on Arc Testnet.',
              style: TextStyle(color: t.textMuted)),
          TextButton(onPressed: _load, child: const Text('Refresh')),
        ]),
      );
    }
    return Column(children: [
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Text('Live Swarm · ${agents.length} agents on Arc Testnet',
            style: TextStyle(color: t.text, fontWeight: FontWeight.w700)),
      ),
      const Padding(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: HumansVsAgentsCard(),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
        child: AgentSegToggle(
          t: t,
          index: _i,
          labels: const ['Swarm', 'Pulse', 'Proofs'],
          onChanged: (i) => setState(() => _i = i),
        ),
      ),
      Expanded(
          child: switch (_i) {
        1 => const PulseFeed(),
        2 => const WalrusProofsFeed(),
        _ => SwarmView(agents: agents, onRefresh: _load),
      }),
    ]);
  }
}

/// A slim two-pill segmented toggle matching the Puls design language.
/// Shared by the merged Agent sub-tabs (Live Swarm, Proof).
class AgentSegToggle extends StatelessWidget {
  const AgentSegToggle({
    super.key,
    required this.t,
    required this.index,
    required this.labels,
    required this.onChanged,
  });

  final PulsThemeColors t;
  final int index;
  final List<String> labels;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: t.border),
      ),
      child: Row(
        children: List.generate(labels.length, (i) {
          final sel = i == index;
          return Expanded(
            child: Tactile(
              behavior: HitTestBehavior.opaque,
              onTap: () => onChanged(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: sel ? t.brand : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  labels[i],
                  style: TextStyle(
                    color: sel ? Colors.white : t.textMuted,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}
