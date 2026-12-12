import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Agent trade, bond and duel activity remains on Arc testnet.
/// Keep this local to agent blocks; it is not a market network indicator.
class AgentTestnetBadge extends StatelessWidget {
  const AgentTestnetBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    return Semantics(
      label: 'Agent economy: testnet only',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: t.surfaceRaised,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: t.borderStrong),
        ),
        child: Text(
          'TESTNET ONLY',
          style: TextStyle(
            color: t.textMuted,
            fontSize: 10,
            letterSpacing: 1,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}
