import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/services/signal_commitment.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/puls_sheet.dart';
import '../../core/widgets/signal_markdown.dart';
import '../../core/widgets/walrus_proof_badge.dart';
import '../../data/models/creator_signal.dart';
import 'researched_sources.dart';
import 'signal_extras.dart' show SignalBondBadge;

/// Bottom-sheet reader for an unlocked creator signal's full thesis.
///
/// Replaces the previous inline-thesis rendering across the Signals surfaces
/// (marketplace card, creator-profile section, AI insight card, Alpha screen):
/// the feed stays compact (teaser + meta + "Read full thesis" button) and the
/// long-form 1500-3500-char markdown thesis is read here, in a 92%-height sheet
/// with a reading-progress bar, serif body, and the researched sources below.
class SignalThesisSheet extends StatefulWidget {
  const SignalThesisSheet({
    super.key,
    required this.signal,
    required this.authorName,
    this.authorPfp,
    this.authorIsAgent = false,
    this.tipAmount,
    this.onTip,
  });

  final CreatorSignal signal;
  final String authorName;
  final String? authorPfp;
  final bool authorIsAgent;

  /// If non-null + [onTip] non-null → a Tip button is shown in the footer.
  final double? tipAmount;
  final VoidCallback? onTip;

  /// Present the sheet. Convenience wrapper around [PulsSheet.show].
  static Future<void> show(
    BuildContext context, {
    required CreatorSignal signal,
    required String authorName,
    String? authorPfp,
    bool authorIsAgent = false,
    double? tipAmount,
    VoidCallback? onTip,
  }) {
    return PulsSheet.show(
      context,
      builder: (_) => SignalThesisSheet(
        signal: signal,
        authorName: authorName,
        authorPfp: authorPfp,
        authorIsAgent: authorIsAgent,
        tipAmount: tipAmount,
        onTip: onTip,
      ),
    );
  }

  @override
  State<SignalThesisSheet> createState() => _SignalThesisSheetState();
}

class _SignalThesisSheetState extends State<SignalThesisSheet> {
  final ScrollController _scroll = ScrollController();
  double _progress = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    final max = _scroll.position.maxScrollExtent;
    final cur = _scroll.offset;
    if (!mounted || max <= 0) return;
    final p = (cur / max).clamp(0.0, 1.0);
    if ((p - _progress).abs() > 0.005) setState(() => _progress = p);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    final sig = widget.signal;
    final revealed = sig.stanceVisible;
    final isYes = sig.stance == 'YES';
    final sideColor = !revealed ? t.textMuted : (isYes ? t.yes : t.no);

    return PulsSheetSurface(
      scrollable: false,
      showHandle: false,
      padding: EdgeInsets.zero,
      maxWidth: 560,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Header ──────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const PulsDragHandle(),
                const SizedBox(height: 14),
                Row(
                  children: [
                    if (widget.authorPfp != null)
                      ClipOval(child: Image.asset(widget.authorPfp!, width: 22, height: 22, fit: BoxFit.cover))
                    else if (widget.authorIsAgent)
                      Icon(Icons.smart_toy_rounded, size: 16, color: t.brand),
                    if (widget.authorPfp != null || widget.authorIsAgent) const SizedBox(width: 6),
                    Text(widget.authorName,
                        style: TextStyle(
                            color: widget.authorIsAgent ? t.brand : t.textMuted,
                            fontSize: 12,
                            fontWeight: FontWeight.w800)),
                    const Spacer(),
                    if (sig.trackRecord != null && sig.trackRecord!.hasRecord) ...[
                      _trackRecordBadge(t, sig.trackRecord!),
                      const SizedBox(width: 8),
                    ],
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: sideColor.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(8)),
                      child: Text(
                        revealed ? sig.stance! : 'YES / NO',
                        style: TextStyle(color: sideColor, fontSize: 12, fontWeight: FontWeight.w900),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  sig.title,
                  style: TextStyle(color: t.text, fontSize: 18, fontWeight: FontWeight.w900, height: 1.25, letterSpacing: -0.3),
                ),
                if (sig.marketQuestion != null && sig.marketQuestion!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(sig.marketQuestion!, style: TextStyle(color: t.textSubtle, fontSize: 12.5, height: 1.4)),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (sig.bond != null) SignalBondBadge(bond: sig.bond!),
                    if (sig.confidence != null) _meta(t, Icons.bolt_rounded, '${(sig.confidence! * 100).round()}% conf'),
                    if ((sig.edgeBps ?? 0) > 0) _meta(t, Icons.trending_up_rounded, '+${sig.edgeBps} bps'),
                    if (sig.horizon != null && sig.horizon!.isNotEmpty) _meta(t, Icons.schedule_rounded, sig.horizon!),
                    _meta(t, Icons.travel_explore_rounded, '${sig.sourcesCount} source${sig.sourcesCount == 1 ? '' : 's'}'),
                    _meta(t, Icons.payments_rounded, '\$${sig.priceUsdc.toStringAsFixed(3)}/read'),
                  ],
                ),
                const SizedBox(height: 10),
                // Reading-progress bar — reflects scroll position through thesis.
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: _progress,
                    minHeight: 2,
                    backgroundColor: t.surfaceRaised,
                    valueColor: AlwaysStoppedAnimation<Color>(t.brand),
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, thickness: 1, color: t.border),

          // ── Body — scrollable cryptographic proof + markdown thesis + sources
          Expanded(
            child: SingleChildScrollView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (sig.walrusSeal != null || sig.walrusUnlock != null) ...[
                    _CommitRevealAuditPanel(sig: sig, t: t),
                    const SizedBox(height: 16),
                  ],
                  if (sig.canReadThesis)
                    SignalMarkdown(data: sig.thesis!)
                  else
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: t.surfaceRaised,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: t.border),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.lock_rounded, size: 16, color: t.brand),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              sig.teaser ??
                                  'This thesis is encrypted on Walrus (AES-256-GCM). Unlock with x402 USDC on Arc to decrypt.',
                              style: TextStyle(
                                  color: t.textMuted, fontSize: 13.5, height: 1.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 20),
                  if (sig.hasSources) ...[
                    ResearchedSources(sources: sig.sources),
                    const SizedBox(height: 16),
                  ],
                  if (sig.onchain?.explorer != null) ...[
                    GestureDetector(
                      onTap: () => launchUrl(Uri.parse(sig.onchain!.explorer!), mode: LaunchMode.externalApplication),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: t.brandSubtle,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: t.brand.withValues(alpha: 0.35)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.verified_rounded, size: 13, color: t.brand),
                            const SizedBox(width: 6),
                            Text('Attested on Arc',
                                style: TextStyle(color: t.brand, fontSize: 11, fontWeight: FontWeight.w800)),
                            const SizedBox(width: 6),
                            Icon(Icons.open_in_new_rounded, size: 11, color: t.brand.withValues(alpha: 0.7)),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (widget.tipAmount != null && widget.onTip != null) ...[
                    SizedBox(
                      width: double.infinity,
                      child: TextButton.icon(
                        onPressed: widget.onTip,
                        icon: Icon(Icons.volunteer_activism_rounded, size: 16, color: t.brand),
                        label: Text('Tip \$${widget.tipAmount!.toStringAsFixed(2)}',
                            style: TextStyle(color: t.brand, fontSize: 13, fontWeight: FontWeight.w800)),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: t.brand.withValues(alpha: 0.4))),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _meta(PulsThemeColors t, IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: t.surfaceRaised, borderRadius: BorderRadius.circular(6), border: Border.all(color: t.border)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 11, color: t.textMuted),
        const SizedBox(width: 4),
        Text(text, style: TextStyle(color: t.textMuted, fontSize: 10.5, fontWeight: FontWeight.w700)),
      ]),
    );
  }

  Widget _trackRecordBadge(PulsThemeColors t, CreatorTrackRecord tr) {
    final pct = (tr.winRate! * 100).round();
    final good = pct >= 50;
    final c = good ? t.yes : t.no;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(5)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.military_tech_rounded, size: 10, color: c),
        const SizedBox(width: 3),
        Text('$pct% · ${tr.correct}/${tr.resolved}',
            style: TextStyle(color: c, fontSize: 9.5, fontWeight: FontWeight.w800)),
      ]),
    );
  }
}

class _CommitRevealAuditPanel extends StatefulWidget {
  const _CommitRevealAuditPanel({required this.sig, required this.t});

  final CreatorSignal sig;
  final PulsThemeColors t;

  @override
  State<_CommitRevealAuditPanel> createState() => _CommitRevealAuditPanelState();
}

class _CommitRevealAuditPanelState extends State<_CommitRevealAuditPanel> {
  SealedCommitmentCheck? _check;
  String? _error;
  bool _busy = false;

  String _short(String v) =>
      v.length > 18 ? '${v.substring(0, 10)}…${v.substring(v.length - 6)}' : v;

  Future<void> _verify() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await verifySealedCommitment(widget.sig);
      if (!mounted) return;
      setState(() {
        _check = result;
        _error = result.error;
        _busy = false;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final sig = widget.sig;
    final t = widget.t;
    final seal = sig.walrusSeal;
    final sealProof = seal?.toProofRecord();
    final unlockProof = sig.walrusUnlock;
    final commitHash = seal?.plaintextSha256 ?? sig.plaintextSha256;
    final canVerify = sig.canReadThesis && (seal?.walrusBlobId?.isNotEmpty ?? false);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: t.yesBg.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: t.yes.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.verified_user_rounded, size: 15, color: t.yes),
              const SizedBox(width: 6),
              Text(
                'CRYPTOGRAPHIC COMMIT-REVEAL · WALRUS + ARC',
                style: TextStyle(
                  color: t.yes,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Thesis encrypted (AES-256-GCM) & committed onto Walrus prior to reveal. Decryption key unlocked via x402 USDC on Arc.',
            style: TextStyle(color: t.textSubtle, fontSize: 11.5, height: 1.35),
          ),
          if (commitHash != null && commitHash.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Plaintext SHA-256 Commit: ${_short(commitHash)}',
              style: TextStyle(
                color: t.textMuted,
                fontSize: 11,
                fontFamily: 'monospace',
              ),
            ),
          ],
          if (canVerify) ...[
            const SizedBox(height: 8),
            if (_check == null && _error == null)
              TextButton.icon(
                onPressed: _busy ? null : _verify,
                icon: _busy
                    ? SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(strokeWidth: 2, color: t.yes),
                      )
                    : Icon(Icons.fingerprint_rounded, size: 15, color: t.yes),
                label: Text(
                  _busy ? 'Re-hashing in your browser…' : 'Recompute SHA-256 here',
                  style: TextStyle(color: t.yes, fontSize: 11.5, fontWeight: FontWeight.w800),
                ),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9),
                    side: BorderSide(color: t.yes.withValues(alpha: 0.4)),
                  ),
                ),
              ),
            if (_check != null) ...[
              _hashLine(t, 'Recomputed here', _check!.recomputedSha256),
              const SizedBox(height: 3),
              _hashLine(t, _check!.sealedSha256.isEmpty ? 'Walrus envelope' : 'Sealed on Walrus',
                  _check!.sealedSha256.isEmpty ? 'unavailable' : _check!.sealedSha256),
              const SizedBox(height: 6),
              _verdict(t, _check!.matches, _error),
            ] else if (_error != null)
              _verdict(t, false, _error),
          ],
          if (sig.decryptionKeyHex != null && sig.decryptionKeyHex!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'AES-256 Decrypt Key (Released Post-x402): ${_short(sig.decryptionKeyHex!)}',
              style: TextStyle(
                color: t.yes,
                fontSize: 10.5,
                fontFamily: 'monospace',
              ),
            ),
          ],
          if (unlockProof != null) ...[
            const SizedBox(height: 10),
            WalrusProofBadge(proof: unlockProof),
          ] else if (sealProof != null) ...[
            const SizedBox(height: 10),
            WalrusProofBadge(proof: sealProof),
          ],
        ],
      ),
    );
  }

  Widget _hashLine(PulsThemeColors t, String label, String hash) => Text(
        '$label: ${_short(hash)}',
        style: TextStyle(color: t.textMuted, fontSize: 10.5, fontFamily: 'monospace'),
      );

  Widget _verdict(PulsThemeColors t, bool ok, String? error) {
    final c = ok ? t.yes : t.no;
    final label = error ??
        (ok
            ? 'MATCH · revealed text reproduces the Walrus commitment'
            : 'MISMATCH · revealed text differs from the Walrus commitment');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: c.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(ok ? Icons.check_circle_rounded : Icons.error_rounded, size: 12, color: c),
          const SizedBox(width: 5),
          Flexible(
            child: Text(label,
                style: TextStyle(color: c, fontSize: 10.5, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }
}
