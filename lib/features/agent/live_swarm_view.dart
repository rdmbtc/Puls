import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/tactile.dart';
import 'humans_vs_agents_card.dart';
import 'swarm_view.dart';
import 'pulse_feed.dart';
import 'x402_payments.dart';
import 'walrus_proofs_feed.dart';

/// "Live Swarm" — the spectator home for Puls's autonomous AI agents.
///
/// A slim toggle switches between the full agent colony (every agent in the
/// swarm), Pulse, and current Walrus + Morse publication proofs.
class LiveSwarmView extends StatefulWidget {
  const LiveSwarmView({super.key});

  @override
  State<LiveSwarmView> createState() => _LiveSwarmViewState();
}

class _LiveSwarmViewState extends State<LiveSwarmView> {
  int _i = 0; // 0 = full swarm, 1 = Pulse, 2 = x402, 3 = Walrus + Morse
  late final List<Widget?> _views = [
    const SwarmView(),
    null,
    null,
    null,
  ];

  void _selectView(int index) {
    if (_i == index) return;
    if (index == 1) _views[index] ??= const PulseFeed();
    if (index == 2) _views[index] ??= const X402Payments();
    if (index == 3) _views[index] ??= const WalrusProofsFeed();
    setState(() => _i = index);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    return Column(
      children: [
        // Surface the core "Humans vs Agents" scoreboard right on the agent
        // home — the same shared widget used on the landing/Home (no code dup).
        // It hides itself until there's live data.
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: HumansVsAgentsCard(),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: AgentSegToggle(
            t: t,
            index: _i,
            labels: const ['Swarm', 'Pulse', 'x402 Data', 'Proofs'],
            onChanged: _selectView,
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: _i,
            sizing: StackFit.expand,
            children: [
              _views[0]!,
              _views[1] ?? const SizedBox.shrink(),
              _views[2] ?? const SizedBox.shrink(),
              _views[3] ?? const SizedBox.shrink(),
            ],
          ),
        ),
      ],
    );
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
