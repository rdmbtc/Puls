import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/tactile.dart';
import 'humans_vs_agents_card.dart';
import 'swarm_view.dart';

/// The spectator overview for Puls's autonomous AI agents.
///
/// The colony timeline is the primary view. Pulse, payments, signals, and proof
/// live in the screen's secondary tools menu so the first view stays focused.
class LiveSwarmView extends StatelessWidget {
  const LiveSwarmView({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: HumansVsAgentsCard(),
        ),
        Expanded(
          child: SwarmView(showSegmentToggle: false),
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
