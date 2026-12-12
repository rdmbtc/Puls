import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/services/walrus_proof_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/puls_sheet.dart';
import '../../core/widgets/walrus_proof_badge.dart';
import '../../data/models/market.dart';

/// Clean, people-first AI Forecasters strip for the HomeScreen.
/// Explains in plain language what the AI analysts do while keeping 1-click
/// live execution and full Walrus == Arc audit inspection one tap away.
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
        suiNetwork: proofMap['suiNetwork']?.toString(),
        suiExplorerUrl:
            (proofMap['suiscanTxUrl'] ?? proofMap['suiExplorerUrl'])?.toString(),
        walrusNetwork: proofMap['walrusNetwork']?.toString(),
      );

      if (record.walrusBlobId.isNotEmpty) {
        WalrusProofService.cacheProof(record);
      }

      if (!mounted) return;
      setState(() {
        _betTxHash = bet['betTxHash']?.toString();
        _proof = record;
        _totalProofs = _totalProofs + 1;
        _recentProofs = [
          record,
          ..._recentProofs.where((p) => p.sha256Hash != record.sha256Hash),
        ].take(6).toList();
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error =
            'AI analyst node is busy right now — please try again in a moment.';
      });
    } finally {
      if (mounted) {
        setState(() => _running = false);
      }
    }
  }

  void _openAuditSheet() {
    PulsSheet.show<void>(
      context,
      builder: (ctx) => _AuditTrailSheet(
        totalProofs: _totalProofs,
        registryExplorerUrl: _registryExplorerUrl,
        proofs: _recentProofs,
        initialProof: _proof,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.puls;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: t.border),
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
                constraints: const BoxConstraints(maxWidth: 540),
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
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: t.yes,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 7),
                            Text(
                              'AUTONOMOUS AI ANALYSTS',
                              style: TextStyle(
                                color: t.textMuted,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.0,
                              ),
                            ),
                          ],
                        ),
                        if (_totalProofs > 0)
                          GestureDetector(
                            onTap: _openAuditSheet,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 9, vertical: 3),
                              decoration: BoxDecoration(
                                color: t.yesBg,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                    color: t.yes.withValues(alpha: 0.35)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.verified_outlined,
                                      size: 11, color: t.yes),
                                  const SizedBox(width: 4),
                                  Text(
                                    '$_totalProofs Verified Calls',
                                    style: TextStyle(
                                      color: t.yes,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'See how our AI analysts trade in real time',
                      style: TextStyle(
                        color: t.text,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _running
                          ? 'Researching market odds, placing a live \$0.10 USDC trade, and archiving the reasoning permanently…'
                          : 'Every autonomous forecast is settled in USDC on Arc and permanently archived on Walrus so anyone can audit the real track record.',
                      style: TextStyle(
                        color: t.textMuted,
                        fontSize: 12.5,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  GestureDetector(
                    onTap: _running ? null : _runDemo,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 15, vertical: 10),
                      decoration: BoxDecoration(
                        color: _running ? t.surfaceRaised : t.brand,
                        borderRadius: BorderRadius.circular(11),
                        border: _running ? Border.all(color: t.border) : null,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_running) ...[
                            SizedBox(
                              width: 13,
                              height: 13,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: t.brand,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Running AI Trade…',
                              style: TextStyle(
                                color: t.text,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ] else ...[
                            const Icon(Icons.play_arrow_rounded,
                                size: 17, color: Colors.white),
                            const SizedBox(width: 6),
                            const Text(
                              'Watch AI Trade Live',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (_proof != null || _recentProofs.isNotEmpty)
                    OutlinedButton.icon(
                      onPressed: _openAuditSheet,
                      icon: Icon(Icons.fact_check_outlined,
                          size: 15, color: t.text),
                      label: Text(
                        'Audit Trail',
                        style: TextStyle(
                          color: t.text,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: t.border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 13, vertical: 10),
                      ),
                    ),
                ],
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: t.surfaceRaised,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: t.border),
              ),
              child: Text(
                _error!,
                style: TextStyle(color: t.textMuted, fontSize: 12),
              ),
            ),
          ],
          if (_betTxHash != null && _proof != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: t.yesBg.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: t.yes.withValues(alpha: 0.3)),
              ),
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_circle_rounded, size: 15, color: t.yes),
                      const SizedBox(width: 7),
                      Text(
                        'AI placed ${_proof!.side ?? 'YES'} (\$${_proof!.amountUsdc ?? '0.10'} USDC) and archived the reasoning',
                        style: TextStyle(
                          color: t.text,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  TextButton(
                    onPressed: () =>
                        showWalrusVerifyDialog(context, _proof!),
                    child: Text(
                      'Verify Proof →',
                      style: TextStyle(
                        color: t.brand,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AuditTrailSheet extends StatefulWidget {
  const _AuditTrailSheet({
    required this.totalProofs,
    required this.registryExplorerUrl,
    required this.proofs,
    this.initialProof,
  });

  final int totalProofs;
  final String? registryExplorerUrl;
  final List<WalrusProofRecord> proofs;
  final WalrusProofRecord? initialProof;

  @override
  State<_AuditTrailSheet> createState() => _AuditTrailSheetState();
}

class _AuditTrailSheetState extends State<_AuditTrailSheet> {
  late WalrusProofRecord? _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.initialProof ??
        (widget.proofs.isNotEmpty ? widget.proofs.first : null);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    return PulsSheetSurface(
      scrollable: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.verified_user_rounded, color: t.yes, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Verifiable AI Audit Trail · Arc + Walrus',
                    style: TextStyle(
                      color: t.text,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (widget.registryExplorerUrl != null)
                  TextButton(
                    onPressed: () => launchUrl(
                      Uri.parse(widget.registryExplorerUrl!),
                      mode: LaunchMode.externalApplication,
                    ),
                    child: Text(
                      'Registry Contract ↗',
                      style: TextStyle(
                        color: t.brand,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'New forecast records use Sui Mainnet + Walrus Mainnet. Agent trades and SHA-256 anchors use Arc Testnet (${widget.totalProofs} total proofs); historical records keep their original storage networks.',
              style: TextStyle(color: t.textMuted, fontSize: 12.5, height: 1.4),
            ),
            const SizedBox(height: 14),
            if (widget.proofs.isNotEmpty) ...[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final item in widget.proofs)
                    GestureDetector(
                      onTap: () => setState(() => _selected = item),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: _selected?.sha256Hash == item.sha256Hash
                              ? t.brandSubtle
                              : t.surfaceRaised,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: _selected?.sha256Hash == item.sha256Hash
                                ? t.brand
                                : t.border,
                          ),
                        ),
                        child: Text(
                          'Morse #${item.morseEntryId.isEmpty ? "?" : item.morseEntryId}${item.amountUsdc != null ? " · \$${item.amountUsdc}" : ""}',
                          style: TextStyle(
                            color: _selected?.sha256Hash == item.sha256Hash
                                ? t.brand
                                : t.textMuted,
                            fontSize: 11,
                            fontFamily: PulsColors.fontMono,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
            ],
            if (_selected != null) WalrusProofBadge(proof: _selected!),
          ],
        ),
      ),
    );
  }
}
