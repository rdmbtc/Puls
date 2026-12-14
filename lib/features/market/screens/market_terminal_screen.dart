import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../../../core/config.dart' show backendUrl;
import '../../../core/motion.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/glass_card.dart';
import '../../../core/widgets/gradient_text.dart';
import '../../../core/widgets/puls_avatar.dart';
import '../../agent/widgets/decision_log_panel.dart';
import '../../agent/widgets/swarm_visualizer.dart';
import '../../../app/puls_app_state.dart';
import '../widgets/terminal_event_binder.dart';
import '../widgets/live_trade_tape.dart';
import '../widgets/market_depth_chart.dart';
import '../widgets/battle_scoreboard.dart';
import '../widgets/pnl_chart.dart';
import '../../../core/network/arc_network.dart';
import '../../../core/services/testnet_agents.dart';
import '../../../core/rendering/swarm_painter.dart';
import '../pari/pari_markets_screen.dart';
import '../widgets/resolution_timeline.dart';
import '../widgets/agent_strategy_cards.dart';
import '../widgets/agent_heatmap.dart';
import '../widgets/bond_slash_feed.dart';
import '../widgets/arbitrage_scanner.dart';
import '../widgets/command_bar.dart';
import '../widgets/onchain_inspector.dart';

/// Cyberpunk high-tech grid background with neon color blobs
class _TerminalGridBackground extends StatefulWidget {
  const _TerminalGridBackground({required this.child});
  final Widget child;

  @override
  State<_TerminalGridBackground> createState() => _TerminalGridBackgroundState();
}

class _TerminalGridBackgroundState extends State<_TerminalGridBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 24),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      if (_ctrl.isAnimating) _ctrl.stop();
    } else {
      if (!_ctrl.isAnimating) _ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Canvas Dark Navy Base
        Positioned.fill(
          child: Container(
            color: const Color(0xFF060913),
          ),
        ),
        // Animated gradient blobs
        AnimatedBuilder(
          animation: _ctrl,
          builder: (context, child) {
            final progress = _ctrl.value * 2 * math.pi;
            final offset1 = Offset(
              math.sin(progress) * 45,
              math.cos(progress * 0.8) * 35,
            );
            final offset2 = Offset(
              math.cos(progress * 0.9) * 55,
              math.sin(progress * 0.7) * 45,
            );
            return Stack(
              children: [
                // Neon radial gradient blob 1 (top-left)
                Positioned(
                  top: -150 + offset1.dy,
                  left: -150 + offset1.dx,
                  child: Container(
                    width: 450,
                    height: 450,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          const Color(0xFF2DD4BF).withValues(alpha: 0.12),
                          const Color(0xFF2DD4BF).withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ),
                // Neon radial gradient blob 2 (bottom-right)
                Positioned(
                  bottom: -200 + offset2.dy,
                  right: -100 + offset2.dx,
                  child: Container(
                    width: 550,
                    height: 550,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          const Color(0xFFEC4899).withValues(alpha: 0.1),
                          const Color(0xFFEC4899).withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
        // High-tech grid pattern
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _GridPainter(),
            ),
          ),
        ),
        Positioned.fill(child: widget.child),
      ],
    );
  }
}

class _GridPainter extends CustomPainter {
  _GridPainter() {
    _paint = Paint()
      ..color = const Color(0xFF2E3B5D).withValues(alpha: 0.07)
      ..strokeWidth = 0.8;
  }

  late final Paint _paint;

  @override
  void paint(Canvas canvas, Size size) {
    const double step = 32.0;

    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), _paint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), _paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// AI Bloomberg Terminal — a dense, 3-column trading interface for the
/// hackathon demo. Left: market list. Center: arena/betting. Right: live
/// agent decision stream.
class MarketTerminalScreen extends StatelessWidget {
  const MarketTerminalScreen({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: ArcNetworkController.instance,
        builder: (context, _) => ArcNetworkController.instance.isTestnet
            ? const _TestnetTerminal()
            : const PariMarketsScreen(),
      );
}

class _TestnetTerminal extends StatefulWidget {
  const _TestnetTerminal();

  @override
  State<_TestnetTerminal> createState() => _MarketTerminalScreenState();
}

class _MarketTerminalScreenState extends State<_TestnetTerminal> {
  final _client = http.Client();
  Timer? _refresh;
  List<Map<String, dynamic>> _roster = const [];
  int _selectedMarketIdx = 0;
  int _tab = 0; // 0=Overview, 1=Live, 2=Analytics, 3=Markets, 4=Agents
  List<_AgentInfo> _agents = [];
  bool _loadingAgents = true;
  List<_Market> _terminalMarkets = [];
  // Seed logs for the DecisionLogPanel — populated from /api/agents/feed
  // and passed as an initial list so the panel isn't empty.
  List<DecisionLog> _seedLogs = [];

  @override
  void initState() {
    super.initState();
    _loadAgentsData();
    _refresh = Timer.periodic(const Duration(seconds: 45), (_) => _loadAgentsData());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadMarketsData();
    });
  }

  @override
  void dispose() {
    _refresh?.cancel();
    _client.close();
    super.dispose();
  }

  void _loadMarketsData() async {
    final state = PulsAppState.instance;
    if (state != null && state.feedMarkets.isNotEmpty) {
      _applyTerminalMarketsFromState(state);
      return;
    }
    if (state != null && state.feedStatus == FeedStatus.loading) {
      // Wait for the already-in-flight /api/markets fetch from PulsAppState
      // instead of firing a duplicate request at boot.
      void onStateChange() {
        if (!mounted) {
          state.removeListener(onStateChange);
          return;
        }
        if (state.feedMarkets.isNotEmpty) {
          state.removeListener(onStateChange);
          _applyTerminalMarketsFromState(state);
        } else if (state.feedStatus != FeedStatus.loading) {
          state.removeListener(onStateChange);
          _fetchTerminalMarketsDirect();
        }
      }
      state.addListener(onStateChange);
      return;
    }
    await _fetchTerminalMarketsDirect();
  }

  void _applyTerminalMarketsFromState(PulsAppState state) {
    final realMarkets = state.feedMarkets.take(15).map((m) {
      return _Market(
        slug: m.slug,
        question: m.question,
        yesPrice: m.yesPrice,
        volume: m.volumeNum,
      );
    }).toList();
    if (mounted) setState(() => _terminalMarkets = realMarkets);
  }

  Future<void> _fetchTerminalMarketsDirect() async {
    try {
      final res = await http.get(
        Uri.parse('$backendUrl/api/markets?limit=15'),
        headers: {'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as List;
        final realMarkets = data.whereType<Map>().where(ArcNetwork.testnet.matches).take(15).map((m) {
          final prices = m['outcomePrices'] is String ? jsonDecode(m['outcomePrices']) : m['outcomePrices'] ?? [0.5, 0.5];
          return _Market(
            slug: m['slug'] ?? '',
            question: m['question'] ?? m['slug'] ?? '',
            yesPrice: double.tryParse('${prices is List && prices.isNotEmpty ? prices[0] : 0.5}') ?? 0.5,
            volume: double.tryParse('${m['liquidity'] ?? m['volume'] ?? 0}') ?? 0.0,
          );
        }).toList();
        if (mounted && realMarkets.isNotEmpty) {
          setState(() => _terminalMarkets = realMarkets);
          return;
        }
      }
    } catch (_) {}
  }

  Future<void> _loadAgentsData() async {
    final roster = await fetchLiveTestnetAgents(_client);
    if (!mounted) return;
    final agents = <_AgentInfo>[];
    for (final raw in roster) {
      final name = (raw['name'] ?? raw['key']).toString().trim();
      final decisions = (raw['recentDecisions'] as List? ?? const []).whereType<Map>().toList();
      final trades = decisions.where((d) => d['action'] == 'go' || d['action'] == 'trade');
      final marketActions = <String, String>{};
      for (final trade in trades) {
        final slug = trade['slug'] ?? trade['marketSlug'];
        if (slug is String && slug.isNotEmpty) {
          marketActions.putIfAbsent(slug, () => _formatAgentDecision(trade));
        }
      }
      agents.add(_AgentInfo(
        id: raw['key'] as String,
        name: name,
        role: (raw['role'] ?? 'trader').toString(),
        decisions: decisions.length,
        trades: trades.length,
        marketActions: marketActions,
        address: raw['address'] as String,
        color: _getAgentColor(name),
        latestAction: decisions.isEmpty
            ? 'Awaiting market signal'
            : _formatAgentDecision(decisions.first),
        balance: (raw['balance'] as num?)?.toDouble() ?? 0,
      ));
    }
    final seed = agents.isNotEmpty && _agents.isEmpty;
    setState(() {
      _roster = roster;
      _agents = agents;
      _loadingAgents = false;
      if (agents.isEmpty) _seedLogs = [];
    });
    if (seed) _loadAgentFeed();
  }

  void _loadAgentFeed() async {
    try {
      final res = await http.get(
        Uri.parse('$backendUrl/api/agents/feed?limit=40'),
        headers: {'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return;
      final data = jsonDecode(res.body);
      if (!mounted || data is! Map) return;
      final events = testnetAgentEvents(data, _roster);
      final logs = <DecisionLog>[];
      for (final e in events) {
        final action = e['action'] as String? ?? '';
        final agentName = e['agentName'] as String? ?? 'Agent';
        final question = e['question'] as String? ?? '';
        final side = e['side'] as String? ?? '';
        final amount = e['amount'];
        final slug = e['slug'] as String? ?? e['marketSlug'] as String? ?? '';

        final (msg, level) = _formatLogEvent(action, agentName, side, amount, question, slug);
        // Parse the timestamp from the event, fallback to now
        final atStr = e['at'] as String? ?? '';
        final at = DateTime.tryParse(atStr) ?? DateTime.now();
        logs.add(DecisionLog(message: msg, level: level, timestamp: at));
      }
      if (mounted && logs.isNotEmpty) {
        setState(() => _seedLogs = logs);
      }
    } catch (_) {}
  }

  /// Format a historical agent decision into a cyberpunk terminal log line.
  (String, LogLevel) _formatLogEvent(String action, String agentName, String side, dynamic amount, String question, String slug) {
    final amt = amount != null ? '\$${amount}' : '';
    final q = question.length > 40 ? '${question.substring(0, 39)}…' : question;
    
    switch (action) {
      case 'go':
        final alphaPaid = (amount != null && amt.isNotEmpty) ? ' [x402 \$${amount}]' : '';
        return ('$agentName → [ TRADE ] ${side.toUpperCase()} $amt · $q$alphaPaid', LogLevel.ok);
      case 'skip':
        return ('$agentName → [ SKIP ] $q', LogLevel.warn);
      case 'comment':
        return ('$agentName → [ COMMENT ] $q', LogLevel.info);
      case 'create_market':
        return ('$agentName → [ CREATE MARKET ] $q', LogLevel.ok);
      case 'stream':
        return ('$agentName → [ STREAM ] $amt · $q', LogLevel.pay);
      case 'stream_skip':
        return ('$agentName → [ STREAM SKIP ] conviction low', LogLevel.info);
      case 'director_refund':
        return ('$agentName → [ REFUND ] $amt returned', LogLevel.warn);
      case 'signal_unlock':
      case 'unlock':
        return ('$agentName → [ x402 ] Signal Unlocked $amt', LogLevel.pay);
      case 'tip':
        return ('$agentName → [ TIP ] $amt → $q', LogLevel.pay);
      case 'x402':
      case 'nanopayment':
        return ('$agentName → [ x402 ] Nanopayment $amt', LogLevel.pay);
      case 'bond_stake':
        return ('$agentName → [ AGENTBOND ] Staked $amt on ${side.toUpperCase()}', LogLevel.pay);
      case 'bond_return':
        return ('$agentName → [ BOND RETURNED ] +$amt', LogLevel.ok);
      case 'bond_slash':
        return ('$agentName → [ BOND SLASHED ] -$amt', LogLevel.err);
      case 'duel_open':
      case 'duel_join':
        return ('$agentName → [ DUEL ] Matched vs opponent on $q', LogLevel.info);
      case 'duel_won':
        return ('$agentName → [ DUEL WON ] +$amt', LogLevel.ok);
      case 'duel_lost':
        return ('$agentName → [ DUEL LOST ] -$amt', LogLevel.err);
      default:
        if (action.contains('bond') || action.contains('stake')) {
          return ('$agentName → [ STAKED ] $amt on ${side.toUpperCase()}', LogLevel.pay);
        }
        if (action.contains('x402') || action.contains('pay')) {
          return ('$agentName → [ x402 ] $amt · $q', LogLevel.pay);
        }
        return ('$agentName → [ ${action.toUpperCase()} ] $q', LogLevel.info);
    }
  }

  /// Format a decision from the roster into a human-readable action string.
  String _formatAgentDecision(Map decision) {
    final action = decision['action'] as String? ?? 'unknown';
    final side = decision['side'] as String? ?? '';
    final amount = decision['amount'];
    final question = decision['question'] as String? ?? '';
    final q = question.length > 50 ? '${question.substring(0, 49)}…' : question;
    final amt = amount != null ? '\$$amount' : '';
    
    switch (action) {
      case 'go':
      case 'trade':
        return 'TRADE: ${side.toUpperCase()} $amt on $q';
      case 'skip':
        return 'SKIP: $q — insufficient edge';
      case 'comment':
        return 'COMMENT: $q';
      case 'create_market':
        return 'CREATE MARKET: $q';
      case 'stream':
        final rate = decision['ratePerSecUsdc'];
        return 'STREAM: $q @ ${rate != null ? '\$$rate/s' : 'live rate'}';
      case 'stream_skip':
        return 'STREAM SKIP: conviction below threshold';
      default:
        return '${action.toUpperCase()}: $q';
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    if (_loadingAgents || _agents.isEmpty) {
      return Scaffold(
        backgroundColor: t.bg,
        appBar: AppBar(title: const Text('Arc Testnet')),
        body: Center(
          child: _loadingAgents
              ? const CircularProgressIndicator()
              : Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('No live agents available on Arc Testnet.'),
                  TextButton(
                    onPressed: () {
                      setState(() => _loadingAgents = true);
                      _loadAgentsData();
                    },
                    child: const Text('Refresh'),
                  ),
                ]),
        ),
      );
    }
    return TerminalEventBinder(
      child: CameraShake(
        child: Scaffold(
          backgroundColor: t.bg,
          body: SafeArea(
            child: Column(
              children: [
                const _TerminalHeader(),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, c) {
                      final wide = c.maxWidth >= 1100;
                      if (wide) return _threeColumn(context, c);
                      return _singleColumn(context, c);
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _threeColumn(BuildContext context, BoxConstraints c) {
    final leftW = (c.maxWidth * 0.24).clamp(260.0, 340.0);
    final rightW = (c.maxWidth * 0.26).clamp(300.0, 380.0);
    final centerW = c.maxWidth - leftW - rightW - 24;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: leftW,
          child: Padding(
            padding: const EdgeInsets.only(left: 12, top: 8, bottom: 12),
            child: GlassCard(
              padding: const EdgeInsets.all(0),
              child: _MarketList(
                markets: _terminalMarkets,
                selectedIdx: _selectedMarketIdx,
                onSelect: (i) => setState(() => _selectedMarketIdx = i),
              ),
            ),
          ),
        ),
        SizedBox(
          width: centerW,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: GlassCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  // ── Tab bar ──────────────────────────────────────
                  Row(
                    children: [
                      _TabBtn(label: 'OVERVIEW', active: _tab == 0, onTap: () => setState(() => _tab = 0)),
                      const SizedBox(width: 6),
                      _TabBtn(label: 'LIVE', active: _tab == 1, onTap: () => setState(() => _tab = 1)),
                      const SizedBox(width: 6),
                      _TabBtn(label: 'ANALYTICS', active: _tab == 2, onTap: () => setState(() => _tab = 2)),
                      const SizedBox(width: 6),
                      _TabBtn(label: 'MARKETS', active: _tab == 3, onTap: () => setState(() => _tab = 3)),
                      const SizedBox(width: 6),
                      _TabBtn(label: 'AGENTS', active: _tab == 4, onTap: () => setState(() => _tab = 4)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // ── Tab content ───────────────────────────────────
                  Expanded(
                    child: switch (_tab) {
                      0 => _terminalMarkets.isEmpty
                          ? const SizedBox.shrink()
                          : _SwarmAnalyticsPanel(
                              market: _terminalMarkets[_selectedMarketIdx],
                              agents: _agents,
                              loading: _loadingAgents,
                            ),
                      1 => Column(
                          children: [
                            const Expanded(flex: 3, child: LiveTradeTape()),
                            const SizedBox(height: 8),
                            const Expanded(flex: 2, child: OnchainInspector()),
                          ],
                        ),
                      2 => Column(
                          children: [
                            const Expanded(flex: 2, child: BattleScoreboard()),
                            const SizedBox(height: 8),
                            const Expanded(flex: 3, child: PnlChart()),
                            const SizedBox(height: 8),
                            const Expanded(flex: 2, child: AgentHeatmap()),
                          ],
                        ),
                      3 => Column(
                          children: [
                            Expanded(
                              flex: 2,
                              child: _terminalMarkets.isEmpty
                                  ? const Center(child: Text('Select a market', style: TextStyle(color: Color(0xFF5E6A85))))
                                  : MarketDepthChart(
                                      yesPrice: _terminalMarkets[_selectedMarketIdx].yesPrice,
                                    ),
                            ),
                            const SizedBox(height: 8),
                            const Expanded(flex: 2, child: ArbitrageScanner()),
                            const SizedBox(height: 8),
                            const Expanded(flex: 2, child: ResolutionTimeline()),
                          ],
                        ),
                      _ => Column(
                          children: [
                            const Expanded(flex: 2, child: BondSlashFeed()),
                            const SizedBox(height: 8),
                            Expanded(flex: 3, child: AgentStrategyCards(agents: _roster)),
                            const SizedBox(height: 8),
                            const CommandBar(),
                          ],
                        ),
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
        SizedBox(
          width: rightW,
          child: Padding(
            padding: const EdgeInsets.only(right: 12, top: 8, bottom: 12),
            child: Column(
              children: [
                SizedBox(
                  height: 160,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SwarmVisualizer(
                      key: ValueKey(_agents),
                      nodes: [
                        for (final a in _agents)
                          SwarmNode(id: a.id, label: a.name, role: a.role, balance: a.balance),
                      ],
                      autoGeneratePulses: false,
                      background: Colors.transparent,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(child: DecisionLogPanel(initialLogs: _seedLogs)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _singleColumn(BuildContext context, BoxConstraints c) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          SizedBox(
            height: 220,
            child: GlassCard(
              padding: EdgeInsets.zero,
              child: _MarketList(
                markets: _terminalMarkets,
                selectedIdx: _selectedMarketIdx,
                onSelect: (i) => setState(() => _selectedMarketIdx = i),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 480,
            child: GlassCard(
              padding: const EdgeInsets.all(20),
              child: _terminalMarkets.isEmpty ? const SizedBox.shrink() : _SwarmAnalyticsPanel(
                market: _terminalMarkets[_selectedMarketIdx],
                agents: _agents,
                loading: _loadingAgents,
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 320,
            child: DecisionLogPanel(initialLogs: _seedLogs),
          ),
        ],
      ),
    );
  }
}

// ── Terminal header ───────────────────────────────────────────────────────
class _TerminalHeader extends StatefulWidget {
  const _TerminalHeader();

  @override
  State<_TerminalHeader> createState() => _TerminalHeaderState();
}

class _TerminalHeaderState extends State<_TerminalHeader> {
  late DateTime _now;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _formatTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    return RepaintBoundary(
      child: Container(
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: t.surface.withValues(alpha: 0.8),
          border: Border(bottom: BorderSide(color: t.border)),
        ),
        child: Row(
          children: [
            Icon(Icons.terminal_rounded, size: 20, color: t.brand),
            const SizedBox(width: 10),
            const AnimatedGradientText(
              'PULS // TERMINAL',
              style: TextStyle(
                fontFamily: PulsColors.fontMono,
                fontSize: 13,
                fontWeight: FontWeight.w900,
                letterSpacing: 2.2,
              ),
            ),
            const SizedBox(width: 20),
            // High-tech Clock
            Text(
              _formatTime(_now),
              style: TextStyle(
                color: t.textSubtle,
                fontFamily: PulsColors.fontMono,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            _StatusChip(label: 'Arc Testnet', color: t.brand),
            const SizedBox(width: 12),
            GestureDetector(
              onTap: () => Navigator.of(context).maybePop(),
              child: Icon(Icons.close_rounded, size: 20, color: t.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.35), width: 0.6),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontFamily: PulsColors.fontMono,
          fontSize: 9,
          fontWeight: FontWeight.w800,
          letterSpacing: 1,
        ),
      ),
    );
  }
}

// ── Left: Market list ─────────────────────────────────────────────────────
class _MarketList extends StatelessWidget {
  const _MarketList({
    required this.markets,
    required this.selectedIdx,
    required this.onSelect,
  });

  final List<_Market> markets;
  final int selectedIdx;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Column header
        Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: t.surfaceRaised.withValues(alpha: 0.5),
            border: Border(bottom: BorderSide(color: t.border)),
          ),
          child: Row(
            children: [
              Text(
                'PREDICTION MARKETS',
                style: TextStyle(
                  color: t.textMuted,
                  fontFamily: PulsColors.fontMono,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.5,
                ),
              ),
              const Spacer(),
              Text(
                '${markets.length}',
                style: TextStyle(
                  color: t.brand,
                  fontFamily: PulsColors.fontMono,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: CustomScrollView(
            slivers: [
              SliverFixedExtentList(
                itemExtent: 84.0,
                delegate: SliverChildBuilderDelegate(
                  (context, i) {
                    final m = markets[i];
                    final selected = i == selectedIdx;
                    return _MarketRow(
                      market: m,
                      selected: selected,
                      onTap: () => onSelect(i),
                    );
                  },
                  childCount: markets.length,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MarketRow extends StatefulWidget {
  const _MarketRow({
    required this.market,
    required this.selected,
    required this.onTap,
  });

  final _Market market;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_MarketRow> createState() => _MarketRowState();
}

class _MarketRowState extends State<_MarketRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    final yesPct = (widget.market.yesPrice * 100).round();
    final rowAccentColor = yesPct >= 50 ? t.yes : t.no;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          widget.onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: widget.selected
                ? t.brand.withValues(alpha: 0.1)
                : _hovered
                    ? t.surfaceRaised.withValues(alpha: 0.4)
                    : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: widget.selected
                  ? t.brand.withValues(alpha: 0.4)
                  : _hovered
                      ? t.border.withValues(alpha: 0.4)
                      : Colors.transparent,
              width: 0.8,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Active left indicator bar
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 3.5,
                height: 36,
                decoration: BoxDecoration(
                  color: widget.selected
                      ? t.brand
                      : _hovered
                          ? t.brand.withValues(alpha: 0.3)
                          : Colors.transparent,
                  borderRadius: BorderRadius.circular(2),
                  boxShadow: widget.selected
                      ? [
                          BoxShadow(
                            color: t.brand.withValues(alpha: 0.6),
                            blurRadius: 4,
                          )
                        ]
                      : null,
                ),
              ),
              const SizedBox(width: 10),
              // Question & Volume Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.market.question,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: widget.selected ? t.text : t.textMuted,
                        fontSize: 12,
                        fontWeight: widget.selected ? FontWeight.bold : FontWeight.w500,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Text(
                          '${widget.market.volume > 1000 ? '${(widget.market.volume / 1000).toStringAsFixed(0)}k' : widget.market.volume.toStringAsFixed(0)} vol',
                          style: TextStyle(
                            color: t.textSubtle,
                            fontFamily: PulsColors.fontMono,
                            fontSize: 9,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Probability Badge
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: widget.selected
                      ? rowAccentColor.withValues(alpha: 0.25)
                      : rowAccentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                  border: widget.selected
                      ? Border.all(color: rowAccentColor, width: 0.8)
                      : null,
                ),
                child: Text(
                  '$yesPct%',
                  style: TextStyle(
                    color: rowAccentColor,
                    fontFamily: PulsColors.fontMono,
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Center: Swarm Analytics Panel ─────────────────────────────────────────
class _SwarmAnalyticsPanel extends StatefulWidget {
  const _SwarmAnalyticsPanel({
    required this.market,
    required this.agents,
    required this.loading,
  });
  final _Market market;
  final List<_AgentInfo> agents;
  final bool loading;

  @override
  State<_SwarmAnalyticsPanel> createState() => _SwarmAnalyticsPanelState();
}

class _SwarmAnalyticsPanelState extends State<_SwarmAnalyticsPanel> {
  bool _showMarketOnly = false;

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    if (widget.loading) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFF2DD4BF)),
      );
    }

    final activeAgentsForMarket = widget.agents
        .where((agent) => agent.marketActions.containsKey(widget.market.slug))
        .toList();
    final displayedAgents = _showMarketOnly ? activeAgentsForMarket : widget.agents;

    final balance = widget.agents.fold<double>(0.0, (sum, a) => sum + a.balance);
    final decisions = widget.agents.fold<int>(0, (sum, a) => sum + a.decisions);
    final totalTrades = widget.agents.fold<int>(0, (sum, a) => sum + a.trades);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _TabBtn(
              label: 'SWARM OVERVIEW',
              active: !_showMarketOnly,
              onTap: () => setState(() => _showMarketOnly = false),
            ),
            const SizedBox(width: 12),
            _TabBtn(
              label: 'MARKET POSITIONING',
              active: _showMarketOnly,
              onTap: () => setState(() => _showMarketOnly = true),
            ),
          ],
        ),
        const SizedBox(height: 18),

        if (!_showMarketOnly) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF0C0F19),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF1E293B)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'AI SWARM RUNTIME METRICS',
                      style: TextStyle(
                        color: t.textSubtle,
                        fontFamily: PulsColors.fontMono,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.5,
                      ),
                    ),
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: Color(0xFF2DD4BF),
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(color: Color(0xFF2DD4BF), blurRadius: 6),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'ARC TESTNET',
                          style: TextStyle(
                            color: Color(0xFF2DD4BF),
                            fontFamily: PulsColors.fontMono,
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _MetricItem(
                        label: 'TEST USDC',
                        value: '\$${balance.toStringAsFixed(2)}',
                        valueColor: const Color(0xFF2DD4BF),
                      ),
                    ),
                    Expanded(
                      child: _MetricItem(
                        label: 'RECENT DECISIONS',
                        value: '$decisions',
                        valueColor: Colors.white,
                      ),
                    ),
                    Expanded(
                      child: _MetricItem(
                        label: 'RECENT TRADES',
                        value: '$totalTrades',
                        valueColor: const Color(0xFFEC4899),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ] else ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF0C0F19),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF1E293B)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _Pill(label: widget.market.slug.toUpperCase(), color: t.brand),
                    const SizedBox(width: 8),
                    _Pill(label: 'RECENT TRADES', color: t.yes),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  widget.market.question,
                  style: TextStyle(
                    color: t.text,
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Probability: ${(widget.market.yesPrice * 100).round()}% YES',
                      style: TextStyle(
                        color: t.textSubtle,
                        fontFamily: PulsColors.fontMono,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Swarm Activity: ${activeAgentsForMarket.length} Agents active',
                      style: TextStyle(
                        color: t.brandSubtle,
                        fontFamily: PulsColors.fontMono,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),

        Expanded(
          child: displayedAgents.isEmpty
              ? Center(
                  child: Text(
                    'No agents active in this market.',
                    style: TextStyle(color: t.textMuted, fontSize: 13),
                  ),
                )
              : CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.only(top: 8),
                      sliver: SliverList.builder(
                        itemCount: displayedAgents.length,
                        itemBuilder: (context, i) {
                          final agent = displayedAgents[i];
                          return _AgentDashboardCard(
                            agent: agent,
                            selectedMarket: widget.market,
                            showMarketOnly: _showMarketOnly,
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
}

class _AgentDashboardCard extends StatefulWidget {
  const _AgentDashboardCard({
    required this.agent,
    required this.selectedMarket,
    required this.showMarketOnly,
  });
  final _AgentInfo agent;
  final _Market selectedMarket;
  final bool showMarketOnly;

  @override
  State<_AgentDashboardCard> createState() => _AgentDashboardCardState();
}

class _AgentDashboardCardState extends State<_AgentDashboardCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    final agent = widget.agent;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF0B0E17),
        border: Border.all(color: _expanded ? agent.color.withValues(alpha: 0.5) : const Color(0xFF1E293B)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            onTap: () => setState(() => _expanded = !_expanded),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            leading: PulsAvatar(
              url: null,
              name: agent.name,
              size: 40,
            ),
            title: Row(
              children: [
                Text(
                  agent.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 14.5,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    agent.role.toUpperCase(),
                    style: TextStyle(
                      color: t.textSubtle,
                      fontSize: 8,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ],
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  Text(
                    'Decisions: ',
                    style: TextStyle(color: t.textMuted, fontSize: 11),
                  ),
                  Text(
                    '${agent.decisions}',
                    style: TextStyle(color: t.brand, fontWeight: FontWeight.bold, fontSize: 11),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'Trades: ',
                    style: TextStyle(color: t.textMuted, fontSize: 11),
                  ),
                  Text(
                    '${agent.trades}',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11),
                  ),
                ],
              ),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '\$${agent.balance.toStringAsFixed(2)}',
                      style: const TextStyle(
                        color: Color(0xFF2DD4BF),
                        fontWeight: FontWeight.w900,
                        fontFamily: PulsColors.fontMono,
                        fontSize: 13.5,
                      ),
                    ),
                    Text(
                      'TEST USDC',
                      style: TextStyle(
                        color: t.textMuted,
                        fontSize: 8.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 8),
                Icon(
                  _expanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                  color: t.textMuted,
                  size: 18,
                ),
              ],
            ),
          ),
          
          if (_expanded) ...[
            Container(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Color(0xFF1E293B), width: 0.6)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 12),
                  Text(
                    'LATEST SWARM ACTION',
                    style: TextStyle(
                      color: t.textMuted,
                      fontFamily: PulsColors.fontMono,
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFF1E293B)),
                    ),
                    child: Text(
                      agent.latestAction,
                      style: const TextStyle(
                        color: Color(0xFF2DD4BF),
                        fontFamily: PulsColors.fontMono,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                  
                  if (widget.showMarketOnly) ...[
                    const SizedBox(height: 12),
                    Text(
                      'MARKET POSITIONING DETAIL',
                      style: TextStyle(
                        color: t.textMuted,
                        fontFamily: PulsColors.fontMono,
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      agent.marketActions[widget.selectedMarket.slug]!,
                      style: const TextStyle(
                        color: Colors.white,
                        fontFamily: PulsColors.fontMono,
                        fontSize: 11,
                      ),
                    ),
                  ],
                  
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Onchain Address: ${agent.address}',
                        style: TextStyle(
                          color: t.textMuted,
                          fontFamily: PulsColors.fontMono,
                          fontSize: 10,
                        ),
                      ),
                      GestureDetector(
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: agent.address));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Address copied to clipboard')),
                          );
                        },
                        child: Text(
                          'COPY',
                          style: TextStyle(
                            color: agent.color,
                            fontFamily: PulsColors.fontMono,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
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

class _TabBtn extends StatelessWidget {
  const _TabBtn({
    required this.label,
    required this.active,
    required this.onTap,
  });
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF2DD4BF).withValues(alpha: 0.12) : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: active ? const Color(0xFF2DD4BF) : const Color(0xFF1E293B),
            width: 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? const Color(0xFF2DD4BF) : const Color(0xFF5E6A85),
            fontFamily: PulsColors.fontMono,
            fontSize: 11,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.0,
          ),
        ),
      ),
    );
  }
}

class _MetricItem extends StatelessWidget {
  const _MetricItem({
    required this.label,
    required this.value,
    required this.valueColor,
  });
  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Color(0xFF5E6A85),
            fontSize: 9,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            color: valueColor,
            fontFamily: PulsColors.fontMono,
            fontSize: 16,
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontFamily: PulsColors.fontMono,
          fontSize: 9,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}

// ── Market data model ─────────────────────────────────────────────────────
class _Market {
  const _Market({
    required this.slug,
    required this.question,
    required this.yesPrice,
    required this.volume,
  });

  final String slug;
  final String question;
  final double yesPrice; // 0..1
  final double volume; // USDC
}

// ── AI Agent Info model ───────────────────────────────────────────────────
class _AgentInfo {
  const _AgentInfo({
    required this.id,
    required this.name,
    required this.role,
    required this.decisions,
    required this.marketActions,
    required this.trades,
    required this.address,
    required this.color,
    required this.latestAction,
    this.balance = 0,
  });

  final String id;
  final String name;
  final String role;
  final int decisions;
  final Map<String, String> marketActions;
  final int trades;
  final String address;
  final Color color;
  final String latestAction;
  final double balance;
}

// ── Helper functions for Agent mapping ────────────────────────────────────
Color _getAgentColor(String name) {
  if (name.toLowerCase().contains('vega')) return const Color(0xFF2DD4BF);
  if (name.toLowerCase().contains('lyra')) return const Color(0xFFEC4899);
  if (name.toLowerCase().contains('sirius')) return const Color(0xFFA855F7);
  if (name.toLowerCase().contains('orion')) return const Color(0xFF06B6D4);
  if (name.toLowerCase().contains('antigravity')) return const Color(0xFFEAB308);
  
  final hash = name.hashCode;
  final colors = [
    const Color(0xFF2DD4BF),
    const Color(0xFFEC4899),
    const Color(0xFFA855F7),
    const Color(0xFF06B6D4),
    const Color(0xFF3B82F6),
    const Color(0xFF10B981),
    const Color(0xFFEAB308),
  ];
  return colors[hash.abs() % colors.length];
}
