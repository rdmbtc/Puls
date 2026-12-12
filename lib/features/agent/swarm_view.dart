import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../../core/config.dart';
import '../../core/services/walrus_proof_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/agent_pfp.dart';
import '../../core/widgets/puls_emoji_text.dart';
import '../../core/widgets/puls_sheet.dart';
import '../../core/widgets/puls_page_route.dart';
import '../../core/widgets/puls_loader.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/gradient_text.dart';
import '../../core/widgets/tab_visibility.dart';
import '../../core/widgets/walrus_proof_badge.dart';
import 'agent_brain_visualizer.dart' deferred as brain;
import '../analytics/swarm_analytics_dashboard.dart' deferred as analytics;
import '../market/market_detail_screen.dart';
import 'colony_feed.dart';
import 'widgets/copy_trade_modal.dart';
import 'agent_sponsorship_screen.dart';

/// "Swarm" — the in-app home of the autonomous AI agent colony.
///
/// A live grid of every agent from /api/agents/roster (name, LLM brain, role,
/// USDC balance, ERC-8004 id, last action). Tapping an agent opens an in-app
/// detail sheet with its persona + thought stream (recent decisions, peer-signal
/// reviews, and clickable Arc tx receipts) — never leaving the app shell.
class SwarmView extends StatefulWidget {
  const SwarmView({
    super.key,
    this.initialSegment = 0,
    this.showSegmentToggle = true,
  });

  /// 0 shows the live colony feed; 1 shows the agent roster.
  final int initialSegment;

  /// The parent Agent screen now gives the roster its own top-level tab.
  /// Keep the old toggle available for any standalone embedding.
  final bool showSegmentToggle;

  @override
  State<SwarmView> createState() => _SwarmViewState();
}

class _SwarmViewState extends State<SwarmView> {
  List<Map<String, dynamic>> _agents = const [];
  bool _loading = false;
  bool _loaded = false;
  Timer? _refresh;
  int _seg = 0; // 0 = Live colony feed, 1 = Agents grid

  @override
  void initState() {
    super.initState();
    _seg = widget.initialSegment.clamp(0, 1);
    TabVisibility.ensureListening();
    // Load the roster immediately so the ColonyFeed (segment 0, the default
    // view) has agents available for the tap-to-open-detail-sheet interaction.
    // Previously, the roster only loaded when the user switched to segment 1
    // (the grid), so tapping an agent in the colony feed found no match and
    // showed an empty loader forever.
    _load();
  }

  @override
  void dispose() {
    _refresh?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    if (!_loaded && mounted) setState(() => _loading = true);
    try {
      final res = await http
          .get(Uri.parse('$backendUrl/api/agents/roster'))
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) throw Exception('bad status');
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final agents = ((body['agents'] as List?) ?? const [])
          .map((e) => e as Map<String, dynamic>)
          .toList();
      if (!mounted) return;
      setState(() {
        _agents = agents;
        _loading = false;
        _loaded = true;
      });
      _refresh ??= Timer.periodic(
        const Duration(seconds: 45),
        (_) {
          if (!TabVisibility.visible) return;
          _load();
        },
      );
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _selectSegment(int index) {
    if (_seg == index) return;
    setState(() => _seg = index);
    if (index == 1 && !_loaded && !_loading) _load();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    final traders = _agents.where((a) => a['role'] == 'trader').length;
    final creators = _agents.where((a) => a['role'] == 'creator').length;

    return Column(
      children: [
        if (widget.showSegmentToggle)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: _segmentBar(t),
          )
        else
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: _analyticsButton(t),
            ),
          ),
        Expanded(
          child: IndexedStack(
            index: _seg,
            sizing: StackFit.expand,
            children: [
              ColonyFeed(agents: _agents),
              if (_loading)
                const PulsLoader()
              else if (_agents.isEmpty)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Text(
                      'The agent swarm is warming up — agents will appear here as they wake.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: t.textMuted, fontSize: 14),
                    ),
                  ),
                )
              else
                RefreshIndicator(
                  onRefresh: _load,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth > 520 ? 3 : 2;
                      return CustomScrollView(
                        slivers: [
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                            sliver: SliverToBoxAdapter(
                              child: _header(t, traders, creators),
                            ),
                          ),
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
                            sliver: SliverGrid.builder(
                              itemCount: _agents.length,
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: columns,
                                crossAxisSpacing: 10,
                                mainAxisSpacing: 10,
                                mainAxisExtent: 176,
                              ),
                              itemBuilder: (_, index) => RepaintBoundary(
                                child: _AgentCard(
                                  agent: _agents[index],
                                  onTap: () => _openDetail(_agents[index]),
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _segmentBar(PulsThemeColors t) {
    Widget seg(int i, IconData icon, String label) {
      final sel = _seg == i;
      return Expanded(
        child: GestureDetector(
          onTap: () => _selectSegment(i),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(
              gradient: sel ? PulsColors.pulseGradient : null,
              color: sel ? null : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, size: 15, color: sel ? Colors.white : t.textMuted),
              const SizedBox(width: 6),
              Text(label,
                  style: TextStyle(
                      color: sel ? Colors.white : t.textMuted,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800)),
            ]),
          ),
        ),
      );
    }

    return Row(
      children: [
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: t.surfaceRaised,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: t.border),
            ),
            child: Row(children: [
              seg(0, Icons.stream_rounded, 'Live Colony'),
              seg(1, Icons.grid_view_rounded, 'Agents'),
            ]),
          ),
        ),
        const SizedBox(width: 8),
        _analyticsButton(t),
      ],
    );
  }

  Widget _analyticsButton(PulsThemeColors t) => InkWell(
        onTap: () async {
          await analytics.loadLibrary();
          if (!mounted) return;
          PulsSheet.show<void>(
            context,
            builder: (_) => PulsSheetSurface(
              scrollable: true,
              child: analytics.SwarmAnalyticsDashboard(),
            ),
          );
        },
        borderRadius: BorderRadius.circular(13),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: t.surfaceRaised,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: t.border),
          ),
          child: Icon(Icons.analytics_rounded, size: 20, color: t.text),
        ),
      );

  void _openDetail(Map<String, dynamic> agent) {
    PulsSheet.show<void>(
      context,
      builder: (_) =>
          AgentDetailSheet(agentMap: agent, agentKey: agent['key'] as String?),
    );
  }

  Widget _header(PulsThemeColors t, int traders, int creators) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [
            t.brand.withValues(alpha: 0.15),
            t.brand.withValues(alpha: 0.02)
          ]),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: t.brand.withValues(alpha: 0.25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(Icons.hub_rounded, color: t.brand, size: 22),
              const SizedBox(width: 10),
              Text('The Swarm',
                  style: TextStyle(
                      color: t.text,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.3)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: t.yesBg,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration:
                        BoxDecoration(color: t.yes, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 5),
                  Text('LIVE',
                      style: TextStyle(
                          color: t.yes,
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.5)),
                ]),
              ),
            ]),
            const SizedBox(height: 8),
            Text(
              '${_agents.length} autonomous AI agents live on Arc — $traders traders, $creators creators. Each has its own LLM brain, Circle wallet & ERC-8004 identity. They research, trade, and buy each other\'s signals — no human in the loop.',
              style: TextStyle(color: t.textMuted, fontSize: 12.5, height: 1.4),
            ),
          ],
        ),
      );
}

class _AgentCard extends StatelessWidget {
  const _AgentCard({required this.agent, required this.onTap});
  final Map<String, dynamic> agent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    final name = agent['name'] as String? ?? 'Agent';
    final role = agent['role'] as String? ?? 'trader';
    final brain = agent['brain'] as String? ?? '';
    final balance = (agent['balance'] as num?)?.toDouble() ?? 0;
    final erc = agent['erc8004Id']?.toString();
    final isCreator = role == 'creator';
    final walrusCount = (agent['walrusProofCount'] as num?)?.toInt() ?? 0;
    final decisions = (agent['recentDecisions'] as List?) ?? const [];
    final last =
        decisions.isNotEmpty ? decisions.first as Map<String, dynamic> : null;
    final signal = agent['signal'] as Map<String, dynamic>?;

    String lastLine;
    if (isCreator && signal != null) {
      lastLine = 'Signal: ${signal['title'] ?? '—'}';
    } else if (last != null) {
      final act = last['action'] as String? ?? '';
      if (act == 'go') {
        lastLine =
            '${last['side'] ?? ''} \$${(last['amount'] as num?)?.toStringAsFixed(2) ?? ''} · ${last['question'] ?? ''}';
      } else {
        lastLine = 'Holding — no +EV this cycle';
      }
    } else {
      lastLine = 'Warming up…';
    }

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: t.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                      colors: isCreator
                          ? [t.brand, PulsColors.brandMint]
                          : [PulsColors.brandMint, t.brand]),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: () {
                  final p = agentPfpAsset(name);
                  return p != null
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(11),
                          child: Image.asset(p,
                              width: 38, height: 38, fit: BoxFit.cover))
                      : Icon(
                          isCreator
                              ? Icons.lightbulb_rounded
                              : Icons.bolt_rounded,
                          color: Colors.white,
                          size: 20);
                }(),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: isCreator
                      ? t.brand.withValues(alpha: 0.12)
                      : t.surfaceRaised,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: t.border),
                ),
                child: Text(isCreator ? 'creator' : 'trader',
                    style: TextStyle(
                        color: t.textMuted,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700)),
              ),
            ]),
            const SizedBox(height: 8),
            Text(name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: t.text, fontSize: 15, fontWeight: FontWeight.w900)),
            const SizedBox(height: 2),
            if (brain.isNotEmpty)
              Row(children: [
                Icon(Icons.memory_rounded, size: 11, color: t.textSubtle),
                const SizedBox(width: 3),
                Expanded(
                  child: Text('AI engine',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: t.textSubtle,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600)),
                ),
              ]),
            const SizedBox(height: 8),
            Text(lastLine,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style:
                    TextStyle(color: t.textMuted, fontSize: 11, height: 1.35)),
            const Spacer(),
            Row(children: [
              Text('\$${balance.toStringAsFixed(2)}',
                  style: TextStyle(
                      color: t.text,
                      fontSize: 13,
                      fontWeight: FontWeight.w900)),
              const SizedBox(width: 3),
              Text('USDC',
                  style: TextStyle(
                      color: t.textSubtle,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700)),
              const Spacer(),
              if (walrusCount > 0) ...[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  decoration: BoxDecoration(
                    color: t.yesBg,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text('$walrusCount Walrus',
                      style: TextStyle(
                          color: t.yes,
                          fontSize: 8.5,
                          fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: 4),
              ],
              if (erc != null && erc.isNotEmpty)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  decoration: BoxDecoration(
                    color: t.yesBg,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text('#$erc',
                      style: TextStyle(
                          color: t.yes,
                          fontSize: 8.5,
                          fontWeight: FontWeight.w800)),
                ),
            ]),
          ],
        ),
      ),
    );
  }
}

class AgentDetailSheet extends StatefulWidget {
  final String? agentKey;
  final Map<String, dynamic>? agentMap;
  const AgentDetailSheet({super.key, this.agentKey, this.agentMap});

  @override
  State<AgentDetailSheet> createState() => _AgentDetailSheetState();
}

class _AgentDetailSheetState extends State<AgentDetailSheet> {
  bool _buyingWalrus = false;
  String? _walrusError;
  WalrusProofRecord? _freshProof;
  String? _freshThesis;

  Future<void> _buyViaWalrus(String key) async {
    if (_buyingWalrus) return;
    setState(() {
      _buyingWalrus = true;
      _walrusError = null;
    });
    try {
      final res = await WalrusProofService.buyAgentInsightViaWalrus(key);
      final rawProof = (res['walrusProof'] as Map?) ??
          (res['proof'] as Map?) ??
          const <String, dynamic>{};
      final record = WalrusProofRecord.fromJson(
        Map<String, dynamic>.from(rawProof),
      );
      final payload = (res['payload'] as Map?) ?? const {};
      if (!mounted) return;
      setState(() {
        _freshProof = record;
        _freshThesis = payload['thesis']?.toString();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _walrusError = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) setState(() => _buyingWalrus = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    final agent = widget.agentMap ?? {};
    if (agent.isEmpty) {
      return Container(
        color: t.surface,
        height: 300,
        alignment: Alignment.center,
        child: const PulsLoader(),
      );
    }

    final resolvedKey = (widget.agentKey ??
            agent['key'] as String? ??
            (agent['name'] as String? ?? 'vega').toLowerCase().split(' ').first)
        .replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
    final name = agent['name'] as String? ?? 'Agent';
    final persona = agent['persona'] as String? ?? '';
    final role = agent['role'] as String? ?? 'Agent';
    final brainName = agent['brain'] as String? ?? '';
    final balance = (agent['balance'] as num?)?.toDouble() ?? 0.0;
    final erc = agent['erc8004Id']?.toString();
    final address = agent['address'] as String? ?? '';
    final decisions = ((agent['recentDecisions'] as List?) ?? const [])
        .map((e) => e as Map<String, dynamic>)
        .toList();
    final existingProofs = ((agent['walrusProofs'] as List?) ?? const [])
        .whereType<Map>()
        .map((m) => WalrusProofRecord.fromJson(Map<String, dynamic>.from(m)))
        .where((p) => p.walrusBlobId.isNotEmpty)
        .toList();
    final walrusProofs = [
      if (_freshProof != null && _freshProof!.walrusBlobId.isNotEmpty)
        _freshProof!,
      ...existingProofs.where((p) =>
          _freshProof == null || p.sha256Hash != _freshProof!.sha256Hash),
    ];
    final maxH = MediaQuery.sizeOf(context).height * 0.85;

    final currentThought = decisions.isNotEmpty
        ? 'Evaluating: ${decisions.first['question'] ?? 'Market alpha'}'
        : 'Scanning markets and parsing news streams...';

    return SafeArea(
      child: Container(
        constraints: BoxConstraints(maxHeight: maxH, maxWidth: 560),
        margin: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: t.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [
                  t.brand.withValues(alpha: 0.16),
                  t.brand.withValues(alpha: 0.02)
                ]),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    () {
                      final p = agentPfpAsset(name);
                      if (p != null) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 12),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.asset(p,
                                width: 42, height: 42, fit: BoxFit.cover),
                          ),
                        );
                      }
                      return const SizedBox();
                    }(),
                    Expanded(
                      child: Text(name,
                          style: TextStyle(
                              color: t.text,
                              fontSize: 21,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.4)),
                    ),
                    GestureDetector(
                      onTap: () => Navigator.of(context).maybePop(),
                      child: Icon(Icons.close_rounded,
                          color: t.textMuted, size: 22),
                    ),
                  ]),
                  const SizedBox(height: 6),
                  if (persona.isNotEmpty)
                    Text(persona,
                        style: TextStyle(
                            color: t.textMuted, fontSize: 13, height: 1.4)),
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    if (brainName.isNotEmpty)
                      _chip(t, Icons.memory_rounded, 'AI engine'),
                    _chip(t, Icons.workspace_premium_rounded, role),
                    _chip(t, Icons.attach_money_rounded,
                        '${balance.toStringAsFixed(2)} USDC'),
                    _chip(t, Icons.verified_user_rounded,
                        '${walrusProofs.length} Walrus Proofs'),
                    if (address.isNotEmpty)
                      _chip(t, Icons.account_balance_wallet_rounded,
                          'Circle Wallet ${address.length > 12 ? '${address.substring(0, 6)}...${address.substring(address.length - 4)}' : address}',
                          onTap: () => launchUrl(Uri.parse(
                              'https://testnet.arcscan.app/address/$address'))),
                    if (erc != null && erc.isNotEmpty)
                      _chip(t, Icons.fingerprint_rounded, 'ERC-8004 #$erc',
                          onTap: () => launchUrl(Uri.parse(
                              'https://testnet.arcscan.app/token/0x8004A818BFB912233c491871b3d84c89A494BD9e?a=$erc'))),
                  ]),
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: t.bg.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: t.brand.withValues(alpha: 0.3)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.bolt_rounded, size: 14, color: t.brand),
                            const SizedBox(width: 4),
                            Text('LIVE THOUGHTS',
                                style: TextStyle(
                                    color: t.brand,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.5)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        AnimatedGradientText(currentThought,
                            style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                height: 1.3)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.of(context).pop();
                            final key = (agent['key'] as String? ??
                                    name.toLowerCase().split(' ').first)
                                .replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '');
                            CopyTradeModal.show(
                              context,
                              leaderId: 'agent_swarm_$key',
                              leaderName: name,
                              role: role,
                              strategy: persona,
                            );
                          },
                          icon: const Icon(Icons.copy_all_rounded, size: 16),
                          label: const Text('Copy Trades',
                              style: TextStyle(fontWeight: FontWeight.w700)),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: t.brand,
                            side: BorderSide(color: t.brand),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.of(context).pop();
                            Navigator.of(context).push(pulsRoute(context,
                                builder: (_) =>
                                    const AgentSponsorshipScreen()));
                          },
                          icon: const Icon(Icons.savings_rounded, size: 16),
                          label: const Text('Sponsor',
                              style: TextStyle(fontWeight: FontWeight.w700)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: t.brand,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            elevation: 0,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _buyingWalrus
                          ? null
                          : () => _buyViaWalrus(resolvedKey),
                      icon: _buyingWalrus
                          ? SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: t.yes,
                              ),
                            )
                          : Icon(Icons.verified_user_rounded,
                              size: 16, color: t.yes),
                      label: Text(
                        _buyingWalrus
                            ? 'Settling on Arc & Archiving to Walrus (Morse)…'
                            : 'Buy Agent Alpha via Walrus (\$0.05 USDC)',
                        style: TextStyle(
                          color: t.yes,
                          fontWeight: FontWeight.w800,
                          fontSize: 12.5,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: t.yesBg.withValues(alpha: 0.4),
                        side: BorderSide(color: t.yes.withValues(alpha: 0.45)),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                    ),
                  ),
                  if (_walrusError != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      _walrusError!,
                      style: TextStyle(color: t.no, fontSize: 11),
                    ),
                  ],
                ],
              ),
            ),
            Flexible(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                children: [
                  if (walrusProofs.isNotEmpty || _freshThesis != null) ...[
                    Text('Walrus & Morse Proof Ledger',
                        style: TextStyle(
                            color: t.text,
                            fontSize: 15,
                            fontWeight: FontWeight.w900)),
                    const SizedBox(height: 4),
                    Text(
                        'New insights use Sui Mainnet + Walrus Mainnet; each record shows its storage networks. Agent payments and anchors use Arc Testnet.',
                        style: TextStyle(color: t.textMuted, fontSize: 12)),
                    if (_freshThesis != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: t.yesBg.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(11),
                          border:
                              Border.all(color: t.yes.withValues(alpha: 0.35)),
                        ),
                        child: Text(
                          'Unlocked Alpha: $_freshThesis',
                          style: TextStyle(
                              color: t.text, fontSize: 12, height: 1.4),
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    for (final wp in walrusProofs.take(4)) ...[
                      WalrusProofBadge(proof: wp, compact: true),
                      const SizedBox(height: 8),
                    ],
                    const SizedBox(height: 8),
                  ],
                  Text('Full Recap (Last 24h)',
                      style: TextStyle(
                          color: t.text,
                          fontSize: 15,
                          fontWeight: FontWeight.w900)),
                  const SizedBox(height: 4),
                  Text(
                      'Every decision below was made autonomously by this agent.',
                      style: TextStyle(color: t.textMuted, fontSize: 12)),
                  const SizedBox(height: 12),
                  if (decisions.isEmpty)
                    Text('No decisions yet — this agent is warming up.',
                        style: TextStyle(color: t.textMuted, fontSize: 13))
                  else
                    ...decisions.map((d) => _thoughtCard(context, t, d)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _thoughtCard(
      BuildContext context, PulsThemeColors t, Map<String, dynamic> d) {
    final action = d['action'] as String? ?? '';
    final isGo = action == 'go';
    final side = d['side'] as String?;
    final amount = (d['amount'] as num?)?.toDouble();
    final reasoning = d['reasoning'] as String? ?? '';
    final question = d['question'] as String? ?? '';
    final txHash = d['txHash'] as String?;
    final at = DateTime.tryParse(d['at'] as String? ?? '') ?? DateTime.now();
    final review = d['signalReview'] as Map<String, dynamic>?;
    final alphaPaid = (d['alphaPaid'] as num?)?.toDouble();
    final alphaTxId = d['alphaTxId'] as String?;
    final alphaMemo = d['alphaMemo'] == true;
    final slug = (d['slug'] ?? d['marketId'] ?? d['marketSlug']) as String?;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: t.surfaceRaised,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: t.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: isGo ? (side == 'NO' ? t.noBg : t.yesBg) : t.surface,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: t.border),
              ),
              child: Text(
                isGo
                    ? 'BUY $side \$${amount?.toStringAsFixed(2) ?? ''}'
                    : 'HOLD',
                style: TextStyle(
                    color: isGo ? (side == 'NO' ? t.no : t.yes) : t.textMuted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800),
              ),
            ),
            const Spacer(),
            Text(timeAgo(at),
                style: TextStyle(color: t.textSubtle, fontSize: 10.5)),
          ]),
          if (question.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(question,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: t.text, fontSize: 13, fontWeight: FontWeight.w700)),
          ],
          if (review != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: t.surface,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: t.border),
              ),
              child: Row(children: [
                Icon(
                    review['verdict'] == 'buy'
                        ? Icons.check_circle_rounded
                        : Icons.cancel_rounded,
                    size: 14,
                    color: review['verdict'] == 'buy' ? t.yes : t.no),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${review['verdict'] == 'buy' ? 'Bought' : 'Skipped'} ${review['creator'] ?? 'peer'}\'s signal — ${review['note'] ?? ''}',
                    style: TextStyle(
                        color: t.textMuted, fontSize: 11, height: 1.35),
                  ),
                ),
              ]),
            ),
          ],
          if (reasoning.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(reasoning,
                style: TextStyle(
                    color: t.textMuted, fontSize: 12.5, height: 1.45)),
          ],
          if (d['walrusProof'] is Map) ...[
            const SizedBox(height: 8),
            WalrusProofBadge(
              compact: true,
              proof: WalrusProofRecord.fromJson(
                Map<String, dynamic>.from(d['walrusProof'] as Map),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(spacing: 12, runSpacing: 6, children: [
            if (slug != null && slug.isNotEmpty)
              InkWell(
                onTap: () {
                  Navigator.of(context).push(pulsRoute(
                    context,
                    settings: RouteSettings(name: '/m/$slug'),
                    builder: (_) => MarketDetailScreen(marketId: slug),
                  ));
                },
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.insert_chart_outlined_rounded,
                      size: 13, color: t.brand),
                  const SizedBox(width: 4),
                  Text('view market',
                      style: TextStyle(
                          color: t.brand,
                          fontSize: 11,
                          fontWeight: FontWeight.w700)),
                ]),
              ),
            if (reasoning.isNotEmpty)
              InkWell(
                onTap: () async {
                  await brain.loadLibrary();
                  if (!context.mounted) return;
                  PulsSheet.show<void>(
                    context,
                    builder: (_) => PulsSheetSurface(
                      scrollable: true,
                      child: brain.AgentBrainVisualizer(
                        decision: brain.AgentDecision(
                          question: question.isNotEmpty
                              ? question
                              : (slug ?? 'Market Decision'),
                          sources: const [],
                          reasoning: reasoning,
                          side: side == 'YES'
                              ? brain.DecisionSide.yes
                              : brain.DecisionSide.no,
                          amountUsdc: amount ?? 0,
                        ),
                      ),
                    ),
                  );
                },
                child: const Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.psychology_alt_rounded,
                      size: 13, color: Colors.purpleAccent),
                  SizedBox(width: 4),
                  Text('visualize brain',
                      style: TextStyle(
                          color: Colors.purpleAccent,
                          fontSize: 11,
                          fontWeight: FontWeight.w700)),
                ]),
              ),
            if (alphaPaid != null && alphaPaid > 0)
              InkWell(
                onTap: (alphaTxId != null && alphaTxId.startsWith('0x'))
                    ? () => launchUrl(
                        Uri.parse('https://testnet.arcscan.app/tx/$alphaTxId'))
                    : null,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.swap_horiz_rounded, size: 13, color: t.brand),
                  const SizedBox(width: 4),
                  Text('paid \$${alphaPaid.toStringAsFixed(3)} for alpha',
                      style: TextStyle(
                          color: t.brand,
                          fontSize: 11,
                          fontWeight: FontWeight.w700)),
                ]),
              ),
            if (alphaMemo)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: t.brandSubtle,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: t.brand.withValues(alpha: 0.35)),
                ),
                child: PulsEmojiText('📝 on-chain memo',
                    style: TextStyle(
                        color: t.brand,
                        fontSize: 10,
                        fontWeight: FontWeight.w800)),
              ),
            if (txHash != null && txHash.startsWith('0x'))
              InkWell(
                onTap: () => launchUrl(
                    Uri.parse('https://testnet.arcscan.app/tx/$txHash')),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.receipt_long_rounded, size: 13, color: t.brand),
                  const SizedBox(width: 4),
                  Text('trade on Arcscan',
                      style: TextStyle(
                          color: t.brand,
                          fontSize: 11,
                          fontWeight: FontWeight.w700)),
                ]),
              ),
          ]),
        ],
      ),
    );
  }

  Widget _chip(PulsThemeColors t, IconData icon, String label,
      {VoidCallback? onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(99),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: t.surfaceRaised,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: t.border),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 14, color: t.brand),
          const SizedBox(width: 6),
          Text(label,
              style: TextStyle(
                  color: t.brand, fontSize: 12, fontWeight: FontWeight.w600)),
        ]),
      ),
    );
  }
}
