import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/walrus_proof_service.dart';
import '../theme/app_theme.dart';

String _shortId(String v, {int head = 6, int tail = 4}) {
  if (v.length <= head + tail + 3) return v;
  return '${v.substring(0, head)}…${v.substring(v.length - tail)}';
}

/// Compact proof metadata with explicit networks and a local SHA-256 check.
class WalrusProofBadge extends StatelessWidget {
  const WalrusProofBadge({
    super.key,
    required this.proof,
    this.compact = false,
  });

  final WalrusProofRecord proof;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    final txUrl = proof.arcscanTxUrl;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 6 : 8,
      ),
      decoration: BoxDecoration(
        color: t.yesBg.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: t.yes.withValues(alpha: 0.28)),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.description_outlined, size: 13, color: t.textMuted),
              const SizedBox(width: 4),
              Text(
                'PROOF RECORD',
                style: TextStyle(
                  color: t.yes,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
          Text(proof.networkLabel,
              style: TextStyle(color: t.textMuted, fontSize: 10)),
          _MonoChip(
            label: 'Morse',
            value: _shortId(proof.morseEntryId),
            t: t,
          ),
          _MonoChip(
            label: 'Blob',
            value: _shortId(proof.walrusBlobId),
            t: t,
          ),
          if (txUrl != null)
            GestureDetector(
              onTap: () => launchUrl(
                Uri.parse(txUrl),
                mode: LaunchMode.externalApplication,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Arc Testnet Tx',
                    style: TextStyle(
                      color: t.brand,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(Icons.open_in_new_rounded, size: 10, color: t.brand),
                ],
              ),
            ),
          if (proof.suiscanTxUrl != null)
            GestureDetector(
              onTap: () => launchUrl(
                Uri.parse(proof.suiscanTxUrl!),
                mode: LaunchMode.externalApplication,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    proof.suiNetworkLabel,
                    style: TextStyle(
                      color: t.brand,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(Icons.open_in_new_rounded, size: 10, color: t.brand),
                ],
              ),
            ),
          GestureDetector(
            onTap: () => launchUrl(
              Uri.parse(proof.walrusAggregatorUrl),
              mode: LaunchMode.externalApplication,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  proof.walrusNetworkLabel,
                  style: TextStyle(
                    color: t.brand,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 2),
                Icon(Icons.open_in_new_rounded, size: 10, color: t.brand),
              ],
            ),
          ),
          GestureDetector(
            onTap: () => showWalrusVerifyDialog(context, proof),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: t.surfaceRaised,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: t.borderStrong),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.fingerprint_rounded, size: 11, color: t.text),
                  const SizedBox(width: 4),
                  Text(
                    'Verify SHA-256',
                    style: TextStyle(
                      color: t.text,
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
    );
  }
}

/// Async loader wrapper that fetches `/api/proofs/:marketId` and renders
/// [WalrusProofBadge] only when anchored proofs exist for the market.
class MarketWalrusProofLoader extends StatefulWidget {
  const MarketWalrusProofLoader({
    super.key,
    required this.marketId,
    this.compact = false,
  });

  final String marketId;
  final bool compact;

  @override
  State<MarketWalrusProofLoader> createState() =>
      _MarketWalrusProofLoaderState();
}

class _MarketWalrusProofLoaderState extends State<MarketWalrusProofLoader> {
  WalrusProofRecord? _latest;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant MarketWalrusProofLoader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.marketId != widget.marketId) {
      _load();
    }
  }

  Future<void> _load() async {
    final proofs = await WalrusProofService.fetchMarketProofs(widget.marketId);
    if (!mounted) return;
    setState(() {
      _latest = proofs.isNotEmpty ? proofs.last : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final proof = _latest;
    if (proof == null) return const SizedBox.shrink();
    return WalrusProofBadge(proof: proof, compact: widget.compact);
  }
}

/// Full **Arc + Walrus Proof** section for [MarketDetailScreen].
///
/// Always renders a matte `#121829` card with `1px` `#222B40` hairline border
/// surfacing the Walrus Blob ID, Morse Entry ID, Arcscan tx/contract links,
/// and the live client-side `Verify Proof (Walrus == Arc)` check.
class ArcWalrusProofSection extends StatefulWidget {
  const ArcWalrusProofSection({
    super.key,
    required this.marketId,
    this.marketSlug = '',
    this.contractAddress = '',
    this.initialProof,
  });

  final String marketId;
  final String marketSlug;
  final String contractAddress;
  final WalrusProofRecord? initialProof;

  @override
  State<ArcWalrusProofSection> createState() => _ArcWalrusProofSectionState();
}

class _ArcWalrusProofSectionState extends State<ArcWalrusProofSection> {
  WalrusProofRecord? _proof;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    if (widget.initialProof != null) {
      _proof = widget.initialProof;
      _loading = false;
    } else {
      _load();
    }
  }

  @override
  void didUpdateWidget(covariant ArcWalrusProofSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.marketId != widget.marketId ||
        oldWidget.marketSlug != widget.marketSlug) {
      _load();
    }
  }

  Future<void> _load() async {
    var proofs = await WalrusProofService.fetchMarketProofs(widget.marketId);
    if (proofs.isEmpty &&
        widget.marketSlug.isNotEmpty &&
        widget.marketSlug != widget.marketId) {
      proofs = await WalrusProofService.fetchMarketProofs(widget.marketSlug);
    }
    if (!mounted) return;
    setState(() {
      _proof = proofs.isNotEmpty ? proofs.last : null;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    final proof = _proof;
    final hasContract = widget.contractAddress.isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: t.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                proof != null
                    ? Icons.verified_user_rounded
                    : Icons.shield_outlined,
                size: 16,
                color: proof != null ? t.yes : t.textMuted,
              ),
              const SizedBox(width: 8),
              Text(
                'Arc + Walrus Proof',
                style: TextStyle(
                  color: t.text,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: proof != null ? t.yesBg : t.surfaceRaised,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: proof != null
                        ? t.yes.withValues(alpha: 0.35)
                        : t.border,
                  ),
                ),
                child: Text(
                  _loading
                      ? 'CHECKING'
                      : (proof != null ? 'PROOF RECORD' : 'ARC TESTNET'),
                  style: TextStyle(
                    color: proof != null ? t.yes : t.textMuted,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (proof != null) ...[
            Text(proof.networkLabel,
                style: TextStyle(color: t.textMuted, fontSize: 11)),
            const SizedBox(height: 8),
            if (proof.walrusBlobId.isNotEmpty) ...[
              _ProofLinkRow(
                label: 'Walrus Blob ID',
                value: _shortId(proof.walrusBlobId, head: 10, tail: 8),
                url: proof.walrusAggregatorUrl,
                t: t,
              ),
              const SizedBox(height: 8),
            ],
            if (proof.morseEntryId.isNotEmpty)
              _ProofLinkRow(
                label: 'Morse Entry',
                value: _shortId(proof.morseEntryId, head: 10, tail: 8),
                url: proof.suiscanTxUrl,
                t: t,
              ),
            if (proof.arcscanTxUrl != null) ...[
              const SizedBox(height: 8),
              _ProofLinkRow(
                label: 'Arcscan Tx',
                value: _shortId(
                    proof.anchorTxHash ?? proof.betTxHash ?? '',
                    head: 10,
                    tail: 8),
                url: proof.arcscanTxUrl,
                t: t,
              ),
            ],
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => showWalrusVerifyDialog(context, proof),
                icon: Icon(Icons.fingerprint_rounded, size: 16, color: t.yes),
                label: Text(
                  'Verify SHA-256',
                  style: TextStyle(
                    color: t.text,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  backgroundColor: t.surfaceRaised,
                  side: BorderSide(color: t.borderStrong),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                ),
              ),
            ),
          ] else ...[
            if (hasContract) ...[
              _ProofLinkRow(
                label: 'Arc Contract',
                value: _shortId(widget.contractAddress, head: 10, tail: 8),
                url:
                    'https://testnet.arcscan.app/address/${widget.contractAddress}',
                t: t,
              ),
              const SizedBox(height: 8),
            ],
            Text(
              'Walrus blob proofs & Morse entries anchor automatically when autonomous AI agents trade or settle this market on Arc.',
              style: TextStyle(
                color: t.textMuted,
                fontSize: 12,
                height: 1.45,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ProofLinkRow extends StatelessWidget {
  const _ProofLinkRow({
    required this.label,
    required this.value,
    required this.url,
    required this.t,
  });

  final String label;
  final String value;
  final String? url;
  final PulsThemeColors t;

  @override
  Widget build(BuildContext context) {
    final row = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: t.surfaceRaised,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: t.border),
      ),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              color: t.textMuted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Spacer(),
          Text(
            value,
            style: TextStyle(
              color: t.text,
              fontSize: 12,
              fontFamily: PulsColors.fontMono,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (url != null) ...[
            const SizedBox(width: 6),
            Icon(Icons.open_in_new_rounded, size: 13, color: t.yes),
          ],
        ],
      ),
    );
    if (url == null) return row;
    return InkWell(
      onTap: () =>
          launchUrl(Uri.parse(url!), mode: LaunchMode.externalApplication),
      borderRadius: BorderRadius.circular(8),
      child: row,
    );
  }
}

class _MonoChip extends StatelessWidget {
  const _MonoChip({
    required this.label,
    required this.value,
    required this.t,
  });

  final String label;
  final String value;
  final PulsThemeColors t;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: t.border),
      ),
      child: Text(
        '$label: $value',
        style: TextStyle(
          color: t.textMuted,
          fontSize: 9.5,
          fontFamily: PulsColors.fontMono,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Opens a Puls-styled verification dialog that fetches raw bytes from Walrus
/// (falling back to `/api/walrus/blob/:blobId` on CORS), hashes via
/// `crypto.subtle.digest('SHA-256')`, and compares against Arc's `sha256Hash`.
Future<void> showWalrusVerifyDialog(
  BuildContext context,
  WalrusProofRecord proof,
) {
  return showDialog<void>(
    context: context,
    builder: (_) => _WalrusVerifyDialog(proof: proof),
  );
}

class _WalrusVerifyDialog extends StatefulWidget {
  const _WalrusVerifyDialog({required this.proof});

  final WalrusProofRecord proof;

  @override
  State<_WalrusVerifyDialog> createState() => _WalrusVerifyDialogState();
}

class _WalrusVerifyDialogState extends State<_WalrusVerifyDialog> {
  late Future<WalrusVerifyResult> _verifyFuture;

  @override
  void initState() {
    super.initState();
    _verifyFuture = WalrusProofService.verifyProof(
      blobId: widget.proof.walrusBlobId,
      expectedSha256: widget.proof.sha256Hash,
      walrusViewUrl: widget.proof.walrusAggregatorUrl,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    final proof = widget.proof;

    return Dialog(
      backgroundColor: t.surfaceRaised,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: t.borderStrong),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.fingerprint_rounded, color: t.textMuted, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Walrus SHA-256 Verification',
                      style: TextStyle(
                        color: t.text,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: t.textMuted),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              FutureBuilder<WalrusVerifyResult>(
                future: _verifyFuture,
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 32),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircularProgressIndicator(color: t.brand),
                            const SizedBox(height: 12),
                            Text(
                              'Downloading raw Walrus blob & computing SHA-256 via WebCrypto…',
                              style: TextStyle(color: t.textMuted, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  final res = snap.data;
                  if (res == null || res.error != null) {
                    return Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: t.noBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: t.no.withValues(alpha: 0.4)),
                      ),
                      child: Text(
                        res?.error ?? 'Verification failed',
                        style: TextStyle(color: t.no, fontSize: 12),
                      ),
                    );
                  }

                  final statusColor = res.matched ? t.textMuted : t.no;
                  final statusBg = res.matched ? t.surface : t.noBg;

                  return Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: statusBg,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                  color: statusColor.withValues(alpha: 0.4)),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  res.matched
                                      ? Icons.fingerprint_rounded
                                      : Icons.error_rounded,
                                  color: statusColor,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    res.matched
                                        ? 'HASH MATCH · Arc Testnet confirmation not checked'
                                        : 'SHA-256 MISMATCH — PROOF TAMPERED',
                                    style: TextStyle(
                                      color: statusColor,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          _KVRow(
                            label: 'Networks',
                            value: proof.networkLabel,
                            t: t,
                          ),
                          _KVRow(
                            label: 'Morse Entry ID',
                            value: proof.morseEntryId,
                            t: t,
                          ),
                          _KVRow(
                            label: 'Walrus Blob ID',
                            value: proof.walrusBlobId,
                            t: t,
                          ),
                          _KVRow(
                            label: 'Recorded SHA-256',
                            value: res.expectedSha256,
                            t: t,
                          ),
                          _KVRow(
                            label: 'WebCrypto SHA-256',
                            value: res.computedSha256,
                            t: t,
                          ),
                          _KVRow(
                            label: 'Fetch Source',
                            value: res.usedProxyFallback
                                ? 'Proxy Fallback (/api/walrus/blob)'
                                : 'Direct Walrus Aggregator',
                            t: t,
                          ),
                          Wrap(
                            spacing: 14,
                            runSpacing: 6,
                            children: [
                              if (proof.arcscanTxUrl != null)
                                GestureDetector(
                                  onTap: () => launchUrl(
                                    Uri.parse(proof.arcscanTxUrl!),
                                    mode: LaunchMode.externalApplication,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'View Anchor Tx on Arcscan',
                                        style: TextStyle(
                                          color: t.brand,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Icon(Icons.open_in_new_rounded,
                                          size: 12, color: t.brand),
                                    ],
                                  ),
                                ),
                              if (proof.suiscanTxUrl != null)
                                GestureDetector(
                                  onTap: () => launchUrl(
                                    Uri.parse(proof.suiscanTxUrl!),
                                    mode: LaunchMode.externalApplication,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'View Morse Entry on Suiscan',
                                        style: TextStyle(
                                          color: t.brand,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Icon(Icons.open_in_new_rounded,
                                          size: 12, color: t.brand),
                                    ],
                                  ),
                                ),
                              GestureDetector(
                                onTap: () => launchUrl(
                                  Uri.parse(proof.walrusAggregatorUrl),
                                  mode: LaunchMode.externalApplication,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Raw Walrus Blob',
                                      style: TextStyle(
                                        color: t.brand,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(Icons.open_in_new_rounded,
                                        size: 12, color: t.brand),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Text(
                            'Immutable AI Agent / Oracle JSON Payload',
                            style: TextStyle(
                              color: t.textMuted,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: t.surface,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: t.border),
                            ),
                            child: SelectableText(
                              res.prettyJson,
                              style: TextStyle(
                                color: t.text,
                                fontSize: 11,
                                fontFamily: PulsColors.fontMono,
                                height: 1.45,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KVRow extends StatelessWidget {
  const _KVRow({required this.label, required this.value, required this.t});

  final String label;
  final String value;
  final PulsThemeColors t;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              label,
              style: TextStyle(
                color: t.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: TextStyle(
                color: t.text,
                fontSize: 11,
                fontFamily: PulsColors.fontMono,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
