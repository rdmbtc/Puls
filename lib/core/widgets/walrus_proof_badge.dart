import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/walrus_proof_service.dart';
import '../theme/app_theme.dart';

String _shortId(String v, {int head = 6, int tail = 4}) {
  if (v.length <= head + tail + 3) return v;
  return '${v.substring(0, head)}…${v.substring(v.length - tail)}';
}

/// Compact `WALRUS VERIFIED` badge showing Morse Entry ID, Walrus Blob ID,
/// a direct `testnet.arcscan.app` link, and the "Verify Proof (Walrus == Arc)" button.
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
              Icon(Icons.verified_user_rounded, size: 13, color: t.yes),
              const SizedBox(width: 4),
              Text(
                'WALRUS VERIFIED',
                style: TextStyle(
                  color: t.yes,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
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
                    'Arcscan',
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
                    'Suiscan',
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
                  'Walrus Blob',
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
                    'Verify Proof (Walrus == Arc)',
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
          color: t.textSecondary,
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
                  Icon(Icons.verified_user_rounded, color: t.yes, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Walrus == Arc Proof Verification',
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

                  final statusColor = res.matched ? t.yes : t.no;
                  final statusBg = res.matched ? t.yesBg : t.noBg;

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
                                      ? Icons.check_circle_rounded
                                      : Icons.error_rounded,
                                  color: statusColor,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    res.matched
                                        ? 'SHA-256 MATCHED · WALRUS == ARC (${proof.proofTypeLabel})'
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
                            label: 'Arc SHA-256',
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
                              color: t.textSecondary,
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
