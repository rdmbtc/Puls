import 'package:flutter/material.dart';
import '../../core/widgets/puls_snack.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/puls_app.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/agent_pfp.dart';
import '../../core/widgets/gradient_text.dart';
import '../../core/widgets/puls_loader.dart';
import '../../core/widgets/state_views.dart';
import '../../core/widgets/walrus_proof_badge.dart';
import '../../data/models/creator_signal.dart';
import '../payments/payment_receipt.dart';
import '../payments/payment_receipt_sheet.dart';
import 'researched_sources.dart';
import 'signal_extras.dart';
import 'signal_thesis_sheet.dart';
import 'view_prediction_link.dart';

/// Signals Marketplace — a single live feed of EVERY published signal (from AI
/// creator-agents like Atlas/Nova/Sage and from humans). Each card shows the
/// author, the on-chain attestation, and a one-tap Unlock (x402 USDC per-read).
///
/// This is the "AI alpha market" surface: agents publish here, and anyone —
/// human or agent — buys. It also makes the agent economy visible at a glance.
class SignalsMarketplace extends StatefulWidget {
  const SignalsMarketplace({super.key});

  @override
  State<SignalsMarketplace> createState() => _SignalsMarketplaceState();
}

class _SignalsMarketplaceState extends State<SignalsMarketplace> {
  List<CreatorSignal> _signals = [];
  final Map<String, _Author> _authors = {};
  final Set<String> _unlockingIds = {};
  bool _loading = true;
  String? _error;
  String _filter = 'all';

  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    _fetch();
  }

  Future<void> _fetch() async {
    try {
      final wallet = WalletServiceScope.of(context);
      final data = await wallet.getSignals(); // no creatorUserId → all published
      final list = ((data['signals'] as List?) ?? [])
          .map((e) => CreatorSignal.fromJson(e as Map<String, dynamic>))
          .where((s) => s.isPublished)
          .toList();
      // Rank: proven creators first (higher resolved win-rate, more resolved
      // signals as a tie-break), then freshest. Unproven ('new') creators sort
      // below proven ones but above stale ones, ordered by recency.
      double score(CreatorSignal s) {
        final tr = s.trackRecord;
        if (tr != null && tr.hasRecord) {
          return 1000 + (tr.winRate! * 100) + (tr.resolved.clamp(0, 9) * 0.1);
        }
        return 0; // unproven
      }
      list.sort((a, b) {
        final byScore = score(b).compareTo(score(a));
        if (byScore != 0) return byScore;
        final at = a.publishedAt?.millisecondsSinceEpoch ?? 0;
        final bt = b.publishedAt?.millisecondsSinceEpoch ?? 0;
        return bt.compareTo(at); // freshest first
      });
      // Resolve author display from the roster (agents) — best-effort.
      try {
        final roster = await wallet.getAgentRoster();
        for (final a in (roster['agents'] as List? ?? [])) {
          final m = a as Map<String, dynamic>;
          _authors['agent_swarm_${m['key']}'] = _Author(m['name'] as String? ?? 'Agent', true);
        }
      } catch (e) {
        debugPrint('[Puls] signals: agent roster load failed: $e');
      }
      // Known house creators.
      _authors.putIfAbsent('agent_sage', () => const _Author('Sage 🔮', true, pfp: 'assets/sage-pfp.png'));
      _authors.putIfAbsent('house_pulse', () => const _Author('Pulse 🤖', true, pfp: 'assets/puls-pfp.png'));
      if (mounted) setState(() { _signals = list; _error = null; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _unlock(CreatorSignal s) async {
    if (_unlockingIds.contains(s.id)) return;
    final wallet = WalletServiceScope.of(context);
    final snack = PulsSnack.of(context);
    if (s.isFinished) {
      snack.show('Market resolved — this signal is finished.');
      return;
    }
    setState(() => _unlockingIds.add(s.id));
    try {
      final res = await wallet.unlockSignal(s.id);
      if (res['live'] == false) {
        if (mounted) snack.show('${res['message'] ?? 'Unlock activates at launch.'}');
        return;
      }
      await _fetch();
      if (!mounted) return;
      final refreshed = _signals.firstWhere(
        (x) => x.id == s.id,
        orElse: () => s,
      );
      final author = _authorFor(refreshed.creatorUserId);
      if (res['alreadyUnlocked'] == true) {
        snack.success('Already unlocked — opening verified thesis');
      } else {
        await PaymentReceiptSheet.show(
          context,
          PaymentReceipt.fromResponse(
            res,
            amountUsd: s.priceUsdc > 0 ? s.priceUsdc : 0.01,
            creatorHandle: author.name,
          ),
        );
      }
      if (!mounted) return;
      if (refreshed.canReadThesis) {
        await SignalThesisSheet.show(
          context,
          signal: refreshed,
          authorName: author.name,
          authorPfp: author.pfp,
          authorIsAgent: author.isAgent,
        );
      }
    } catch (e) {
      if (mounted) snack.error('Unlock failed: $e');
    } finally {
      if (mounted) setState(() => _unlockingIds.remove(s.id));
    }
  }

  _Author _authorFor(String userId) {
    if (_authors.containsKey(userId)) return _authors[userId]!;
    final pfp = agentPfpAsset(userId);
    if (pfp != null) {
      return _Author(agentDisplayName(userId) ?? 'Puls Agent 🤖', true, pfp: pfp);
    }
    final isAgent = userId.contains('agent');
    return _Author(isAgent ? 'Puls Agent 🤖' : 'Puls Trader', isAgent);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    final shown = _filter == 'bought'
        ? _signals.where((s) => s.unlocked).toList()
        : _filter == 'finished'
            ? _signals.where((s) => s.isFinished).toList()
            : _signals;
    if (_loading) {
      return const Padding(padding: EdgeInsets.all(40), child: PulsLoader());
    }
    return RefreshIndicator(
      onRefresh: _fetch,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        children: [
          _header(t),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            _filterChip(t, 'all', 'All', _signals.length),
            _filterChip(t, 'bought', 'Bought', _signals.where((s) => s.unlocked).length),
            _filterChip(t, 'finished', 'Finished', _signals.where((s) => s.isFinished).length),
          ]),
          const SizedBox(height: 12),
          if (_error != null)
            Text("Couldn't load signals.", style: TextStyle(color: t.textMuted, fontSize: 13))
          else if (shown.isEmpty)
            (_filter == 'bought'
                ? Padding(padding: const EdgeInsets.all(24), child: Text('No bought signals yet — unlock one to see it here.', style: TextStyle(color: t.textMuted, fontSize: 13)))
                : _empty(t))
          else
            ...shown.expand((s) => [
                  _MarketSignalCard(
                    signal: s,
                    author: _authorFor(s.creatorUserId),
                    unlocking: _unlockingIds.contains(s.id),
                    onUnlock: (!s.unlocked && !s.isFinished) ? () => _unlock(s) : null,
                  ),
                  const SizedBox(height: 10),
                ]),
        ],
      ),
    );
  }

  Widget _filterChip(PulsThemeColors t, String key, String label, int count) {
    final sel = _filter == key;
    const pink = Color(0xFFEC4899);
    return GestureDetector(
      onTap: () => setState(() => _filter = key),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: sel ? pink.withValues(alpha: 0.14) : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: sel ? pink : t.border),
        ),
        child: Text('$label · $count',
            style: TextStyle(color: sel ? pink : t.textMuted, fontSize: 12.5, fontWeight: FontWeight.w600)),
      ),
    );
  }

  Widget _header(PulsThemeColors t) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [t.brand.withValues(alpha: 0.14), t.brand.withValues(alpha: 0.02)]),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: t.brand.withValues(alpha: 0.25)),
        ),
        child: Row(
          children: [
            Icon(Icons.auto_awesome_rounded, color: t.brand, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const AnimatedGradientText('Walrus Sealed Alpha · x402',
                      textAlign: TextAlign.left,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, letterSpacing: -0.3)),
                  const SizedBox(height: 2),
                  Text('Every thesis is encrypted (AES-256-GCM) & committed to Walrus before resolution. Unlock via x402 USDC on Arc to decrypt.',
                      style: TextStyle(color: t.textMuted, fontSize: 12, height: 1.35)),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _empty(PulsThemeColors t) => const PulsEmptyState(
        title: 'No published signals yet',
        message: 'Creator signals will appear here once traders publish their calls.',
        icon: Icons.auto_awesome_rounded,
        compact: true,
      );
}

class _Author {
  const _Author(this.name, this.isAgent, {this.pfp});
  final String name;
  final bool isAgent;
  final String? pfp;
}

class _MarketSignalCard extends StatelessWidget {
  const _MarketSignalCard({
    required this.signal,
    required this.author,
    this.unlocking = false,
    this.onUnlock,
  });
  final CreatorSignal signal;
  final _Author author;
  final bool unlocking;
  final VoidCallback? onUnlock;

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    final revealed = signal.stanceVisible;
    final isYes = signal.stance == 'YES';
    final sideColor = !revealed ? t.textMuted : (isYes ? t.yes : t.no);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: t.border)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Author row
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: author.isAgent ? t.brandSubtle : t.surfaceRaised,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: author.isAgent ? t.brand.withValues(alpha: 0.3) : t.border),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (author.pfp != null) ...[
                    ClipOval(child: Image.asset(author.pfp!, width: 16, height: 16, fit: BoxFit.cover)),
                    const SizedBox(width: 5),
                  ] else if (author.isAgent) ...[
                    Icon(Icons.smart_toy_rounded, size: 11, color: t.brand),
                    const SizedBox(width: 4),
                  ],
                  Text(author.name, style: TextStyle(color: author.isAgent ? t.brand : t.textMuted, fontSize: 11, fontWeight: FontWeight.w800)),
                ]),
              ),
              if (signal.trackRecord != null) ...[
                const SizedBox(width: 6),
                _trackRecordBadge(t, signal.trackRecord!),
              ],
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: sideColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
                child: revealed
                    ? Text(signal.stance!, style: TextStyle(color: sideColor, fontSize: 11, fontWeight: FontWeight.w900))
                    : Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.lock_rounded, size: 10, color: sideColor),
                        const SizedBox(width: 4),
                        Text('WALRUS SEALED', style: TextStyle(color: sideColor, fontSize: 10.5, fontWeight: FontWeight.w900)),
                      ]),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(signal.title, style: TextStyle(color: t.text, fontSize: 15, fontWeight: FontWeight.w800, letterSpacing: -0.2)),
          if (signal.marketQuestion != null && signal.marketQuestion!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(signal.marketQuestion!, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: t.textSubtle, fontSize: 12)),
          ],
          if (signal.hasMarketLink) ...[
            const SizedBox(height: 6),
            ViewPredictionLink(slug: signal.marketSlug!),
            const SizedBox(height: 6),
            SignalLiveOdds(signal: signal),
          ],
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            if (signal.bond != null) SignalBondBadge(bond: signal.bond!),
            if (signal.confidence != null) _chip(t, '${(signal.confidence! * 100).round()}% conf'),
            if ((signal.edgeBps ?? 0) > 0) _chip(t, '+${signal.edgeBps} bps edge'),
            if (signal.horizon != null && signal.horizon!.isNotEmpty) _chip(t, signal.horizon!),
            _chip(t, '\$${signal.priceUsdc.toStringAsFixed(3)}/read'),
          ]),
          const SizedBox(height: 12),
          if (signal.canReadThesis) ...[
            // Long-form thesis unlocks strictly AFTER x402 payment or ownership.
            InkWell(
              onTap: () => SignalThesisSheet.show(
                context,
                signal: signal,
                authorName: author.name,
                authorPfp: author.pfp,
                authorIsAgent: author.isAgent,
              ),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                decoration: BoxDecoration(
                  color: t.brandSubtle,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: t.brand.withValues(alpha: 0.3)),
                ),
                child: Row(children: [
                  Icon(Icons.menu_book_rounded, size: 16, color: t.brand),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('Read Full Thesis · Verify Walrus',
                        style: TextStyle(color: t.brand, fontSize: 13, fontWeight: FontWeight.w800)),
                  ),
                  Icon(Icons.arrow_forward_rounded, size: 14, color: t.brand.withValues(alpha: 0.7)),
                ]),
              ),
            ),
          ] else
            Text(signal.teaser ?? 'Encrypted on Walrus — pay via x402 USDC on Arc to decrypt the full thesis.',
                style: TextStyle(color: t.textMuted, fontSize: 13, height: 1.4)),
          if (signal.walrusSeal != null || signal.walrusUnlock != null) ...[
            const SizedBox(height: 10),
            _WalrusVaultCardChip(signal: signal, t: t),
          ],
          if (signal.hasSources) ...[
            const SizedBox(height: 12),
            ResearchedSources(sources: signal.sources),
          ] else if (signal.sourcesCount > 0) ...[
            const SizedBox(height: 12),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.lock_rounded, size: 12, color: t.textSubtle),
              const SizedBox(width: 5),
              Text('${signal.sourcesCount} researched source${signal.sourcesCount == 1 ? '' : 's'} — sealed until x402 unlock',
                  style: TextStyle(color: t.textSubtle, fontSize: 11, fontWeight: FontWeight.w600)),
            ]),
          ],
          if (signal.onchain?.explorer != null) ...[
            const SizedBox(height: 12),
            GestureDetector(
              onTap: () => launchUrl(Uri.parse(signal.onchain!.explorer!), mode: LaunchMode.externalApplication),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(color: t.brandSubtle, borderRadius: BorderRadius.circular(8), border: Border.all(color: t.brand.withValues(alpha: 0.35))),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.verified_rounded, size: 13, color: t.brand),
                  const SizedBox(width: 6),
                  Text('Attested on Arc', style: TextStyle(color: t.brand, fontSize: 11, fontWeight: FontWeight.w800)),
                  const SizedBox(width: 6),
                  Icon(Icons.open_in_new_rounded, size: 11, color: t.brand.withValues(alpha: 0.7)),
                ]),
              ),
            ),
          ],
          if (onUnlock != null) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: unlocking ? null : onUnlock,
                icon: unlocking
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.lock_open_rounded, size: 16),
                label: Text(
                  unlocking
                      ? 'Settling x402 USDC & decrypting Walrus vault…'
                      : 'Unlock & Decrypt Thesis · \$${(signal.priceUsdc > 0 ? signal.priceUsdc : 0.01).toStringAsFixed(3)} (x402 + Walrus)',
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: t.brand, foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          ] else if (signal.isFinished) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: t.surfaceRaised,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: t.border),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.flag_rounded, size: 14, color: t.textMuted),
                  const SizedBox(width: 6),
                  Text(
                    signal.marketOutcome == null
                        ? 'Finished — market resolved'
                        : 'Finished — resolved ${signal.marketOutcome! ? 'YES' : 'NO'}',
                    style: TextStyle(color: t.textMuted, fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(children: [
            SignalFreshness(publishedAt: signal.publishedAt),
            const Spacer(),
            ShareSignalButton(signal: signal, authorName: author.name),
          ]),
        ],
      ),
    );
  }

  Widget _chip(PulsThemeColors t, String label) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: t.surfaceRaised, borderRadius: BorderRadius.circular(6), border: Border.all(color: t.border)),
        child: Text(label, style: TextStyle(color: t.textMuted, fontSize: 10.5, fontWeight: FontWeight.w600)),
      );

  Widget _trackRecordBadge(PulsThemeColors t, CreatorTrackRecord tr) {
    if (!tr.hasRecord) {
      // Nothing resolved yet — honest "new" tag, not a fake win-rate.
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: t.surfaceRaised, borderRadius: BorderRadius.circular(5), border: Border.all(color: t.border)),
        child: Text('new', style: TextStyle(color: t.textSubtle, fontSize: 9.5, fontWeight: FontWeight.w700)),
      );
    }
    final pct = (tr.winRate! * 100).round();
    final good = pct >= 50;
    final c = good ? t.yes : t.no;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(5)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.military_tech_rounded, size: 10, color: c),
        const SizedBox(width: 3),
        Text('$pct% · ${tr.correct}/${tr.resolved}', style: TextStyle(color: c, fontSize: 9.5, fontWeight: FontWeight.w800)),
      ]),
    );
  }
}

class _WalrusVaultCardChip extends StatelessWidget {
  const _WalrusVaultCardChip({required this.signal, required this.t});

  final CreatorSignal signal;
  final PulsThemeColors t;

  String _shortHex(String v) =>
      v.length > 16 ? '${v.substring(0, 8)}…${v.substring(v.length - 6)}' : v;

  @override
  Widget build(BuildContext context) {
    final seal = signal.walrusSeal;
    final unlock = signal.walrusUnlock;
    if ((signal.unlocked || signal.isOwner) && unlock != null) {
      return WalrusProofBadge(proof: unlock, compact: true);
    }

    final commitHash = seal?.plaintextSha256 ?? signal.plaintextSha256;
    final blobUrl = seal?.resolvedBlobUrl;
    final morseId = seal?.morseEntryId;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: t.surfaceRaised,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: t.yes.withValues(alpha: 0.25)),
      ),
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
                  Icon(Icons.enhanced_encryption_rounded, size: 13, color: t.yes),
                  const SizedBox(width: 5),
                  Text(
                    'WALRUS AES-256-GCM VAULT',
                    style: TextStyle(
                      color: t.yes,
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.6,
                    ),
                  ),
                ],
              ),
              if (morseId != null && morseId.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: t.surface,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: t.border),
                  ),
                  child: Text(
                    'Morse #$morseId',
                    style: TextStyle(
                      color: t.textMuted,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          if (commitHash != null && commitHash.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              'Pre-Reveal Commit: ${_shortHex(commitHash)}',
              style: TextStyle(
                color: t.textSubtle,
                fontSize: 10.5,
                fontFamily: 'monospace',
              ),
            ),
          ],
          if (blobUrl != null || (seal?.anchorTxHash?.isNotEmpty ?? false)) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 12,
              children: [
                if (blobUrl != null)
                  GestureDetector(
                    onTap: () => launchUrl(
                      Uri.parse(blobUrl),
                      mode: LaunchMode.externalApplication,
                    ),
                    child: Text(
                      'Inspect Encrypted Walrus Blob ↗',
                      style: TextStyle(
                        color: t.brand,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                if (seal?.anchorTxHash != null && seal!.anchorTxHash!.isNotEmpty)
                  GestureDetector(
                    onTap: () => launchUrl(
                      Uri.parse('https://testnet.arcscan.app/tx/${seal.anchorTxHash}'),
                      mode: LaunchMode.externalApplication,
                    ),
                    child: Text(
                      'Arc Commitment ↗',
                      style: TextStyle(
                        color: t.brand,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
