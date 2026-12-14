import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/network/arc_network.dart';
import 'live_swarm_view.dart' show AgentSegToggle;
import 'x402_payments.dart';
import 'economy_feed.dart';
import 'walrus_proofs_feed.dart';

/// "Proof" — everything in the Puls economy that's verifiable on-chain on Arc.
///
/// A toggle switches between x402 nanopayment receipts, the Economy Explorer
/// (on-chain USDC moves), and anchored Walrus + Sui Morse storage proofs.
/// All sub-views stay warm via an [IndexedStack].
class ProofView extends StatefulWidget {
  const ProofView({
    super.key,
    this.initialIndex = 0,
    this.tabNotifier,
  });

  final int initialIndex;
  final ValueNotifier<int>? tabNotifier;

  @override
  State<ProofView> createState() => _ProofViewState();
}

class _ProofViewState extends State<ProofView> {
  late int _i; // 0 = x402 nanopayments, 1 = Economy Explorer, 2 = Walrus Proofs

  @override
  void initState() {
    super.initState();
    _i = (widget.tabNotifier?.value ?? widget.initialIndex).clamp(0, 2);
    widget.tabNotifier?.addListener(_onExternalTab);
  }

  @override
  void didUpdateWidget(covariant ProofView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tabNotifier != widget.tabNotifier) {
      oldWidget.tabNotifier?.removeListener(_onExternalTab);
      widget.tabNotifier?.addListener(_onExternalTab);
      if (widget.tabNotifier != null) {
        _i = widget.tabNotifier!.value.clamp(0, 2);
      }
    }
  }

  @override
  void dispose() {
    widget.tabNotifier?.removeListener(_onExternalTab);
    super.dispose();
  }

  void _onExternalTab() {
    final next = (widget.tabNotifier?.value ?? 0).clamp(0, 2);
    if (next != _i && mounted) {
      setState(() => _i = next);
    }
  }

  void _select(int v) {
    setState(() => _i = v);
    if (widget.tabNotifier != null && widget.tabNotifier!.value != v) {
      widget.tabNotifier!.value = v;
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: ArcNetworkController.instance,
        builder: (context, _) => _buildTabs(context),
      );

  Widget _buildTabs(BuildContext context) {
    final t = context.puls;
    final testnet = ArcNetworkController.instance.isTestnet;
    final tabs = [if (!testnet) 'Nanopayments', 'Economy', 'Walrus'];
    final selected = testnet ? (_i == 1 ? 0 : 1) : _i;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: AgentSegToggle(
            t: t,
            index: selected,
            labels: tabs,
            onChanged: (i) => _select(testnet ? i + 1 : i),
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: selected,
            sizing: StackFit.expand,
            children: [
              if (!testnet) const X402Payments(),
              EconomyFeed(key: ValueKey(testnet)),
              const WalrusProofsFeed(),
            ],
          ),
        ),
      ],
    );
  }
}
