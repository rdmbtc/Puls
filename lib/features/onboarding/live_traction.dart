import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../../core/config.dart' show backendUrl;
import '../../core/network/arc_network.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/gradient_text.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/count_up_text.dart';
import 'landing_kit.dart';

/// Network-specific counts supplied by /api/stats.
class LiveTractionSection extends StatefulWidget {
  const LiveTractionSection({super.key});

  @override
  State<LiveTractionSection> createState() => _LiveTractionSectionState();
}

class _LiveTractionSectionState extends State<LiveTractionSection> {
  Map<String, dynamic>? _stats;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await http
          .get(Uri.parse('$backendUrl/api/stats'))
          .timeout(const Duration(seconds: 8));
      if (!mounted || res.statusCode != 200) return;
      final j = json.decode(res.body) as Map<String, dynamic>;
      if (mounted) setState(() => _stats = j);
    } catch (_) {
      // Never break the landing on a stats hiccup.
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: ArcNetworkController.instance,
        builder: (context, _) => _buildStats(context),
      );

  Widget _buildStats(BuildContext context) {
    final selection = ArcNetworkController.instance;
    final network = selection.network;
    final networks = _stats?['networks'];
    final current = networks is Map ? networks[network.name] : null;
    if (current is! Map ||
        current['arcChainId'] != network.chainId ||
        !network.matches(current)) {
      return const SizedBox.shrink();
    }
    final payments = current['nanopayments'];
    final stats = <(int, String, String)>[];
    void add(Object? value, String label, String sub) {
      if (value is int && value >= 0) stats.add((value, label, sub));
    }

    if (selection.isTestnet) {
      add(current['agents'], 'Testnet agents', 'Live wallets');
      add(current['marketsDeployed'], 'Markets deployed', 'Testnet markets');
      add(current['trades'], 'Trades', 'Test USDC');
    } else {
      add(current['pariMarkets'], 'Pari markets', 'Public deployment');
      add(current['walrusProofs'], 'Walrus receipts', 'Walrus Mainnet');
      if (payments is Map) add(payments['count'], 'x402 payments', 'USDC');
    }
    if (stats.isEmpty) return const SizedBox.shrink();
    final t = context.puls;
    final isMobile = MediaQuery.sizeOf(context).width < 760;

    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: isMobile ? 16 : 48, vertical: isMobile ? 52 : 96),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: Column(
            children: [
              const LandingEyebrow(label: 'LIVE ON-CHAIN TRACTION', live: true),
              const SizedBox(height: 20),
              LandingHeadline(
                lead: selection.networkLabel,
                accent: 'activity',
                isMobile: isMobile,
              ),
              SizedBox(height: isMobile ? 36 : 60),
              if (isMobile)
                Column(
                  children: [
                    for (var i = 0; i < stats.length; i++) ...[
                      if (i > 0) const SizedBox(height: 14),
                      _TractionCard(
                          value: stats[i].$1,
                          label: stats[i].$2,
                          sub: stats[i].$3),
                    ],
                  ],
                )
              else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < stats.length; i++) ...[
                      if (i > 0) const SizedBox(width: 16),
                      Expanded(
                        child: _TractionCard(
                            value: stats[i].$1,
                            label: stats[i].$2,
                            sub: stats[i].$3),
                      ),
                    ],
                  ],
                ),
              const SizedBox(height: 18),
              Text(
                'Source · /api/stats',
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: t.textSubtle,
                    fontSize: 12,
                    fontWeight: FontWeight.w500),
              ),
              if (!selection.isTestnet) ...[
                const SizedBox(height: 10),
                _VerifyOnArcLink(t: t),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _VerifyOnArcLink extends StatelessWidget {
  const _VerifyOnArcLink({required this.t});
  final PulsThemeColors t;

  @override
  Widget build(BuildContext context) {
    final config = ArcNetworkController.instance.config;
    final explorer =
        Uri.parse('${config.explorerUrl}/address/${config.trustedFactory}');
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => launchUrl(explorer, mode: LaunchMode.externalApplication),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('View the Pari factory on Arc Mainnet',
                style: TextStyle(
                    color: t.brand, fontSize: 12, fontWeight: FontWeight.w800)),
            const SizedBox(width: 4),
            Icon(Icons.north_east_rounded, size: 13, color: t.brand),
          ],
        ),
      ),
    );
  }
}

class _TractionCard extends StatelessWidget {
  const _TractionCard(
      {required this.value, required this.label, required this.sub});
  final num value;
  final String label;
  final String sub;

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: t.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CountUpText(
            value.toDouble(),
            builder: (context, v) => CachedGradientMask(
              gradient: PulsColors.pulseGradient,
              child: Text(
                withThousands(v.round()),
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 38,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -1.5,
                    height: 1.0,
                    fontFeatures: PulsColors.tabularFigures),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(label,
              style: TextStyle(
                  color: t.text,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2)),
          const SizedBox(height: 4),
          Text(sub,
              style:
                  TextStyle(color: t.textMuted, fontSize: 12.5, height: 1.4)),
        ],
      ),
    );
  }
}
