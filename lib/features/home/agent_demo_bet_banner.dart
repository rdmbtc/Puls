import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/services/walrus_proof_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/walrus_proof_badge.dart';
import '../../data/models/market.dart';

/// Prominent 1-click demo banner on the HomeScreen so hackathon judges can
/// trigger a live autonomous AI agent USDC bet on Arc Testnet + Walrus proof
/// via Morse CLI in ~10 seconds without configuring a wallet.
class AgentDemoBetBanner extends StatefulWidget {
  const AgentDemoBetBanner({
    super.key,
    this.featuredMarket,
  });

  final Market? featuredMarket;

  @override
  State<AgentDemoBetBanner> createState() => _AgentDemoBetBannerState();
}

class _AgentDemoBetBannerState extends State<AgentDemoBetBanner> {
  bool _running = false;
  String? _error;
  String? _betTxHash;
  WalrusProofRecord? _proof;
  int _totalProofs = 0;
  String? _registryExplorerUrl;
  List<WalrusProofRecord> _recentProofs = const [];

  @override
  void initState() {
    super.initState();
    _loadRecent();
  }

  Future<void> _loadRecent() async {
    final res = await WalrusProofService.fetchRecentProofs();
    if (!mounted || res.isEmpty) return;
    final list = (res['proofs'] as List<WalrusProofRecord>?) ?? const [];
    setState(() {
      _totalProofs = (res['totalProofs'] as int?) ?? list.length;
      _registryExplorerUrl = res['explorerUrl']?.toString();
      _recentProofs = list;
      _proof ??= list.isNotEmpty ? list.first : null;
    });
  }

  Future<void> _runDemo() async {
    if (_running) return;
    setState(() {
      _running = true;
      _error = null;
    });

    try {
      final m = widget.featuredMarket;
      final res = await WalrusProofService.runDemoAgentBet(
        marketId: m?.id,
        marketAddress: m?.contractAddress,
        side: 'YES',
        amountUsdc: '0.10',
      );

      final bet = (res['bet'] as Map?) ?? const {};
      final proofMap = (res['proof'] as Map?) ?? const {};
      final anchorMap = (proofMap['anchor'] as Map?) ?? const {};

      final record = WalrusProofRecord(
        marketId: (proofMap['marketId'] ?? m?.id ?? '1').toString(),
        sha256Hash: (proofMap['sha256Hash'] ?? '').toString(),
        morseEntryId: (proofMap['entryId'] ?? '').toString(),
        walrusBlobId: (proofMap['walrusBlobId'] ?? '').toString(),
        proofType: 1,
        anchorTxHash: anchorMap['txHash']?.toString(),
        betTxHash: bet['betTxHash']?.toString(),
        suiTxDigest: proofMap['suiTxDigest']?.toString(),
        agentId: 'puls-autonomous-agent-v1',
        side: bet['side']?.toString(),
        amountUsdc: bet['amountUsdc']?.toString(),
        walrusViewUrl: proofMap['walrusViewUrl']?.toString(),
      );

      if (record.walrusBlobId.isNotEmpty) {
        WalrusProofService.cacheProof(record);
      }

      if (!mounted) return;
      setState(() {
        _betTxHash = bet['betTxHash']?.toString();
        _proof = record;
        _totalProofs = _totalProofs + 1;
        _recentProofs = [record, ..._recentProofs.where((p) => p.sha256Hash != record.sha256Hash)].take(5).toList();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) {
        setState(() => _running = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.puls;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: t.surfaceRaised,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: t.brand.withValues(alpha: 0.35), width: 1.5),
        boxShadow: PulsColors.brandGlow(intensity: 0.14, blur: 18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.bolt_rounded, color: t.yes, size: 16),
                            const SizedBox(width: 6),
                            Text(
                              'LIVE VERIFIABLE AI AGENT DEMO · ARC + WALRUS',
                              style: TextStyle(
                                color: t.yes,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.0,
                              ),
                            ),
                          ],
                        ),
                        if (_totalProofs > 0)
                          GestureDetector(
                            onTap: _registryExplorerUrl == null
                                ? null
                                : () => launchUrl(
                                      Uri.parse(_registryExplorerUrl!),
                                      mode: LaunchMode.externalApplication,
                                    ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: t.yesBg,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                    color: t.yes.withValues(alpha: 0.4)),
                              ),
                              child: Text(
                                '$_totalProofs ON-CHAIN PROOFS',
                                style: TextStyle(
                                  color: t.yes,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _running
                          ? 'Step 1/3: Settling USDC on Arc Testnet → Uploading AI receipt to Walrus via Morse → Anchoring SHA-256 on Arc (~25-40s)…'
                          : 'Execute a live autonomous USDC bet on Arc Testnet, upload AI reasoning to Walrus via Morse, and verify SHA-256 on-chain — zero wallet setup.',
                      style: TextStyle(
                        color: t.textSecondary,
                        fontSize: 12.5,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onTap: _running ? null : _runDemo,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                  decoration: BoxDecoration(
                    gradient: _running ? null : PulsColors.pulseGradient,
                    color: _running ? t.surface : null,
                    borderRadius: BorderRadius.circular(12),
                    border: _running
                        ? Border.all(color: t.borderStrong)
                        : null,
                    boxShadow: _running
                        ? null
                        : PulsColors.neonGlow(intensity: 0.25),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_running) ...[
                        SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: t.brand,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Executing USDC Bet & Morse Proof…',
                          style: TextStyle(
                            color: t.text,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ] else ...[
                        const Icon(Icons.smart_toy_rounded,
                            size: 16, color: Colors.white),
                        const SizedBox(width: 8),
                        const Text(
                          '1-Click AI Agent Bet + Walrus Proof',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: t.noBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: t.no.withValues(alpha: 0.35)),
              ),
              child: Text(
                _error!,
                style: TextStyle(color: t.no, fontSize: 11.5),
              ),
            ),
          ],
          if (_proof != null) ...[
            const SizedBox(height: 12),
            if ((_betTxHash ?? _proof!.betTxHash)?.isNotEmpty == true)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: GestureDetector(
                  onTap: () => launchUrl(
                    Uri.parse(
                        'https://testnet.arcscan.app/tx/${_betTxHash ?? _proof!.betTxHash}'),
                    mode: LaunchMode.externalApplication,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_circle_rounded, size: 13, color: t.yes),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          'USDC Bet Confirmed on Arc: ${_betTxHash ?? _proof!.betTxHash}',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: t.brand,
                            fontSize: 11,
                            fontFamily: PulsColors.fontMono,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(Icons.open_in_new_rounded, size: 11, color: t.brand),
                    ],
                  ),
                ),
              ),
            WalrusProofBadge(proof: _proof!),
            if (_recentProofs.length > 1) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Recent proofs:',
                    style: TextStyle(
                      color: t.textMuted,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  for (final item in _recentProofs)
                    GestureDetector(
                      onTap: () => setState(() {
                        _proof = item;
                        _betTxHash = item.betTxHash;
                      }),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: _proof?.sha256Hash == item.sha256Hash
                              ? t.brand.withValues(alpha: 0.16)
                              : t.surface,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: _proof?.sha256Hash == item.sha256Hash
                                ? t.brand.withValues(alpha: 0.5)
                                : t.border,
                          ),
                        ),
                        child: Text(
                          'Morse #${item.morseEntryId.isEmpty ? "?" : item.morseEntryId}${item.amountUsdc != null ? " · ${item.amountUsdc} USDC" : ""}',
                          style: TextStyle(
                            color: _proof?.sha256Hash == item.sha256Hash
                                ? t.brand
                                : t.textSecondary,
                            fontSize: 9.5,
                            fontFamily: PulsColors.fontMono,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}
