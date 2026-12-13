import 'pari/pari_markets_screen.dart';
import 'package:fl_chart/fl_chart.dart' hide CandlestickChart;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/puls_app_state.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/web_url.dart';
import '../../core/motion.dart';
import '../../core/widgets/puls_loader.dart';
import '../../core/widgets/state_views.dart';
import '../../core/widgets/puls_emoji_text.dart';
import '../../core/widgets/market_cover_image.dart';
import '../../core/widgets/market_hero.dart';
import '../../core/widgets/animated_count.dart';
import '../../core/widgets/tactile.dart';
import '../../core/widgets/side_button.dart';
import '../../core/widgets/gradient_text.dart';
import '../../core/widgets/walrus_proof_badge.dart';
import '../../core/utils/trade_math.dart';
import '../../data/models/market.dart';
import '../../data/polymarket/price_history_service.dart';
import '../shell/web_layout.dart';
import 'trade_preview_sheet.dart';
import 'ai_copilot_sheet.dart';
import 'share_market_sheet.dart';
import 'advanced_charts.dart' deferred as charts;
import 'ai_insight_card.dart';
import 'resolution_panel.dart';
import 'market_detail_tabs.dart';
import 'ai_oracle_panel.dart';
import 'widgets/pnl_calculator_card.dart';
import 'widgets/social_share_modal.dart';

class MarketDetailScreen extends StatelessWidget {
  const MarketDetailScreen({required this.marketId, super.key});
  final String marketId;

  @override
  Widget build(BuildContext context) {
    final state = PulsStateScope.of(context);
    final isLegacyMarket = state.marketById(marketId) != null ||
        state.markets.any((market) => market.slug == marketId);
    if (isLegacyMarket || !RegExp(r'^(0|[1-9][0-9]*)$').hasMatch(marketId)) {
      return LegacyMarketDetailScreen(marketId: marketId);
    }
    return PariMarketsScreen(initialMarketId: marketId);
  }
}

class LegacyMarketDetailScreen extends StatefulWidget {
  const LegacyMarketDetailScreen({required this.marketId, super.key});
  final String marketId;

  @override
  State<LegacyMarketDetailScreen> createState() =>
      _LegacyMarketDetailScreenState();
}

class _LegacyMarketDetailScreenState extends State<LegacyMarketDetailScreen> {
  List<double> _history = [];
  bool _historyLoading = true;
  bool _marketLoading = false;
  bool _marketNotFound = false;
  bool _chartsLoaded = false;
  // Tracks whether the browser URL + OG tags have been synced for the current
  // market. We only push history.replaceState once per market load — without
  // this guard, every rebuild would re-push the URL and spam the back stack.
  bool _metaSynced = false;
  // Price history + market lookup run exactly once per market (didChangeDependencies
  // fires on every dependency change — theme, MediaQuery, etc.). Without this
  // guard each of those would re-fetch the full price history.
  bool _historyRequested = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_chartsLoaded) {
      _chartsLoaded = true;
      charts.loadLibrary().then((_) {
        if (mounted) setState(() {});
      });
    }
    if (_historyRequested) return;
    _historyRequested = true;
    final appState = PulsStateScope.of(context);
    final market = appState.marketById(widget.marketId);
    if (market != null) {
      _syncShareMetadata(market);
      PriceHistoryService.fetchForMarket(market).then((h) {
        if (mounted)
          setState(() {
            _history = h;
            _historyLoading = false;
          });
      });
    } else if (!_marketLoading && !_marketNotFound) {
      _marketLoading = true;
      appState.ensureMarketBySlug(widget.marketId).then((m) {
        if (!mounted) return;
        if (m != null) {
          _syncShareMetadata(m);
          PriceHistoryService.fetchForMarket(m).then((h) {
            if (mounted)
              setState(() {
                _history = h;
                _historyLoading = false;
              });
          });
          setState(() => _marketLoading = false);
        } else {
          setState(() {
            _marketLoading = false;
            _marketNotFound = true;
          });
        }
      });
    }
  }

  /// Update the browser tab title + OG/Twitter meta tags so a shared link to
  /// this market shows the market's question + odds as the preview card, not
  /// the generic Puls logo. Also replaces the URL with the canonical
  /// `/m/<slug>` form so refresh + share land back on this market.
  void _syncShareMetadata(Market market) {
    if (_metaSynced || !kIsWeb) return;
    _metaSynced = true;
    final routeName = '/m/${market.slug}';
    final yesCents = (market.yesPrice * 100).round();
    final odds =
        yesCents == 0 ? 'new' : '$yesCents% YES / ${100 - yesCents}% NO';
    final description =
        '${market.context.isEmpty ? market.question : market.context} '
        '— $odds · ${market.volume} volume on Puls.';
    setShareMetadata(ShareMetadata(
      title: '${market.question} — Puls',
      ogTitle: '${market.question} — Puls',
      ogDescription: description,
      ogImage:
          market.displayImageUrl.isNotEmpty ? market.displayImageUrl : null,
      ogUrl: 'https://pulsmarket.tech$routeName',
    ));
    // Replace (not push) so a refresh keeps the user on this market rather
    // than stacking a duplicate history entry on top of the inbound URL.
    replaceUrl(routeName);
  }

  @override
  void dispose() {
    // When leaving the market detail screen, reset the document title + OG
    // tags to the site defaults so a subsequent share of the home/feed URL
    // shows the generic Puls card, not the stale per-market one.
    if (kIsWeb) resetShareMetadata();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appState = PulsStateScope.of(context);
    final market = appState.marketById(widget.marketId);
    final t = context.puls;

    if (market == null) {
      return Scaffold(
        backgroundColor: t.bg,
        appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            leading: BackButton(color: t.text)),
        body: Center(
            child: _marketNotFound
                ? const PulsEmptyState(
                    title: 'Market not found',
                    message:
                        'This market may have been removed or does not exist.',
                    icon: Icons.search_off_rounded,
                  )
                : const PulsLoader()),
      );
    }

    final trendPositive = market.trendIsPositive;
    final trendColor = trendPositive ? t.yes : t.no;

    final body = ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, kIsWeb ? 40 : 110),
      children: [
        // ── Hero image ──────────────────────────────────────────────────
        MarketImageHero(
          marketId: market.id,
          radius: 16,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: MarketCoverImage(
              url: market.displayImageUrl,
              question: market.question,
              category: market.category,
              width: double.infinity,
              height: 180,
            ),
          ),
        ),
        const SizedBox(height: 16),

        // ── Category chip ────────────────────────────────────────────────
        Wrap(
          spacing: 6,
          children: [
            _Chip(label: market.category, t: t),
            if (market.isFeatured)
              _Chip(label: '⭐ Featured', t: t, highlight: true),
            if (market.createdByAgent)
              _Chip(label: '🤖 Created by agent', t: t, highlight: true),
          ],
        ),
        const SizedBox(height: 12),

        // ── Question ─────────────────────────────────────────────────────
        Text(market.question,
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                  letterSpacing: -0.5,
                )),
        if (market.context.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(market.context,
              style: Theme.of(context)
                  .textTheme
                  .bodyLarge
                  ?.copyWith(color: t.textMuted),
              maxLines: 4,
              overflow: TextOverflow.ellipsis),
        ],
        const SizedBox(height: 20),

        // ── Probability panel ────────────────────────────────────────────
        _ProbabilityPanel(market: market, t: t),
        const SizedBox(height: 14),

        // ── Price chart ──────────────────────────────────────────────────
        _ChartSection(
          market: market,
          history: _history,
          loading: _historyLoading,
          trendColor: trendColor,
          trendPositive: trendPositive,
          trend: market.trend,
          t: t,
        ),
        const SizedBox(height: 14),

        // ── AI Analyst brief ─────────────────────────────────────────────
        AiInsightCard(market: market),
        const SizedBox(height: 14),

        // ── Interactive P&L Calculator ───────────────────────────────────
        PnlCalculatorCard(
          marketQuestion: market.question,
          yesProbability: market.yesPrice,
        ),
        const SizedBox(height: 14),

        // ── Stats grid ───────────────────────────────────────────────────
        _StatsGrid(market: market, t: t),
        const SizedBox(height: 14),

        // ── Bid / Ask ────────────────────────────────────────────────────
        if (market.bestBid > 0 || market.bestAsk > 0) ...[
          _BidAskPanel(market: market, t: t),
          const SizedBox(height: 14),
        ],

        // ── How this market resolves ─────────────────────────────────────
        ResolutionPanel(market: market),
        const SizedBox(height: 14),

        // ── Arc + Walrus Proof ───────────────────────────────────────────
        ArcWalrusProofSection(
          marketId: market.id,
          marketSlug: market.slug,
          contractAddress: market.contractAddress ?? '',
        ),
        const SizedBox(height: 14),

        // ── Resolution date ──────────────────────────────────────────────
        _InfoRow(
          icon: Icons.calendar_today_rounded,
          label: 'Resolves',
          value: _fmtDate(market.deadline),
          t: t,
        ),

        // ── AI Oracle Panel (opt-in via Settings; off by default) ──────────
        if (appState.aiOracleEnabled)
          AiOraclePanel(
              slug: market.slug.isNotEmpty ? market.slug : market.id,
              question: market.question),

        // ── Discussion / comments / activity ────────────────────────────
        const SizedBox(height: 24),
        MarketDetailTabs(
          marketId: market.id,
          slug: market.slug,
          contractAddress: market.contractAddress,
          question: market.question,
        ),
      ],
    );

    return Scaffold(
      backgroundColor: t.bg,
      appBar: AppBar(
        backgroundColor: t.bg,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, size: 20, color: t.text),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const AnimatedGradientText('Market',
            style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: -0.3)),
        actions: [
          IconButton(
            icon: Icon(Icons.ios_share_rounded, size: 20, color: t.text),
            tooltip: 'Share market',
            onPressed: () => ShareMarketSheet.show(context, market),
          ),
          IconButton(
            icon: Icon(Icons.style_rounded, size: 20, color: t.brand),
            tooltip: 'Generate Social Share Card',
            onPressed: () => SocialShareModal.show(
              context,
              marketQuestion: market.question,
              side: 'YES',
              amountUsdc: 10,
              marketSlug: market.slug.isNotEmpty ? market.slug : market.id,
            ),
          ),
          IconButton(
            icon: Icon(Icons.auto_awesome_rounded, size: 20, color: t.brand),
            onPressed: () => AiCopilotSheet.show(context, market),
          ),
          IconButton(
            icon: Icon(Icons.bookmark_rounded,
                size: 20,
                color: appState.isWatchlisted(market.id)
                    ? PulsColors.amber
                    : t.textSubtle),
            onPressed: () => appState.toggleWatchlist(market.id),
          ),
        ],
      ),
      body: kIsWeb
          ? _KeyboardTradeShortcuts(
              onYes: () => showTradePreviewSheet(
                  context: context, market: market, side: MarketSide.yes),
              onNo: () => showTradePreviewSheet(
                  context: context, market: market, side: MarketSide.no),
              onBack: () => Navigator.of(context).maybePop(),
              child: WebLayout(maxWidth: 720, child: body),
            )
          : body,
      bottomNavigationBar: kIsWeb
          ? null
          : SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
                decoration: BoxDecoration(
                  color: t.bg,
                  border: Border(top: BorderSide(color: t.border)),
                ),
                child: Row(
                  children: [
                    Expanded(
                        child: _TradeBtn(
                      label: 'Buy YES',
                      price: TradeMath.formatPrice(market.yesPrice),
                      bg: t.yesBg,
                      fg: t.yes,
                      onPressed: () => showTradePreviewSheet(
                          context: context,
                          market: market,
                          side: MarketSide.yes),
                    )),
                    const SizedBox(width: 12),
                    Expanded(
                        child: _TradeBtn(
                      label: 'Buy NO',
                      price: TradeMath.formatPrice(market.noPrice),
                      bg: t.noBg,
                      fg: t.no,
                      onPressed: () => showTradePreviewSheet(
                          context: context,
                          market: market,
                          side: MarketSide.no),
                    )),
                  ],
                ),
              ),
            ),
    );
  }
}

// ── Probability panel ─────────────────────────────────────────────────────────
class _ProbabilityPanel extends StatelessWidget {
  const _ProbabilityPanel({required this.market, required this.t});
  final Market market;
  final PulsThemeColors t;

  @override
  Widget build(BuildContext context) {
    final yesPct = (market.yesPrice * 100).round();
    final noPct = 100 - yesPct;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: t.border),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: t.brandSubtle,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.public_rounded, size: 11, color: t.brand),
                    const SizedBox(width: 4),
                    Text('Real-world odds',
                        style: TextStyle(
                            color: t.brand,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2)),
                  ],
                ),
              ),
              const Spacer(),
              Flexible(
                child: Text('Live · tracks consensus',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: TextStyle(color: t.textSubtle, fontSize: 10.5)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('YES',
                        style: TextStyle(
                            color: t.textSubtle,
                            fontSize: 11,
                            fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Semantics(
                      label: 'Yes odds $yesPct percent',
                      child: AnimatedCount(
                        value: yesPct.toDouble(),
                        formatter: (v) => '${v.round()}%',
                        style: TextStyle(
                            color: t.yes,
                            fontSize: 32,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -1,
                            fontFeatures: PulsColors.tabularFigures),
                      ),
                    ),
                    Text(TradeMath.formatPrice(market.yesPrice),
                        style: TextStyle(color: t.textMuted, fontSize: 12)),
                  ],
                ),
              ),
              Container(width: 1, height: 56, color: t.border),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('NO',
                          style: TextStyle(
                              color: t.textSubtle,
                              fontSize: 11,
                              fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Semantics(
                        label: 'No odds $noPct percent',
                        child: AnimatedCount(
                          value: noPct.toDouble(),
                          formatter: (v) => '${v.round()}%',
                          style: TextStyle(
                              color: t.no,
                              fontSize: 32,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -1,
                              fontFeatures: PulsColors.tabularFigures),
                        ),
                      ),
                      Text(TradeMath.formatPrice(market.noPrice),
                          style: TextStyle(color: t.textMuted, fontSize: 12)),
                    ],
                  ),
                ),
              ),
              if (!kIsWeb) ...[
                const SizedBox(width: 12),
                Column(
                  children: [
                    _TradeBtn(
                      label: 'YES',
                      price: TradeMath.formatPrice(market.yesPrice),
                      bg: t.yesBg,
                      fg: t.yes,
                      onPressed: () => showTradePreviewSheet(
                          context: context,
                          market: market,
                          side: MarketSide.yes),
                    ),
                    const SizedBox(height: 6),
                    _TradeBtn(
                      label: 'NO',
                      price: TradeMath.formatPrice(market.noPrice),
                      bg: t.noBg,
                      fg: t.no,
                      onPressed: () => showTradePreviewSheet(
                          context: context,
                          market: market,
                          side: MarketSide.no),
                    ),
                  ],
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          // Split bar — a little taller and with a soft glow so the YES/NO
          // split reads as the market's pulse rather than a flat progress bar.
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: SizedBox(
              height: 10,
              child: Row(
                children: [
                  Expanded(
                    flex: yesPct.clamp(1, 999),
                    child: ColoredBox(color: t.yes),
                  ),
                  Container(width: 2, color: t.bg.withValues(alpha: 0.6)),
                  Expanded(
                    flex: noPct.clamp(1, 999),
                    child: ColoredBox(color: t.no),
                  ),
                ],
              ),
            ),
          ),
          if (kIsWeb) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                    child: _TradeBtn(
                  label: 'Buy YES',
                  price: TradeMath.formatPrice(market.yesPrice),
                  bg: t.yesBg,
                  fg: t.yes,
                  onPressed: () => showTradePreviewSheet(
                      context: context, market: market, side: MarketSide.yes),
                )),
                const SizedBox(width: 10),
                Expanded(
                    child: _TradeBtn(
                  label: 'Buy NO',
                  price: TradeMath.formatPrice(market.noPrice),
                  bg: t.noBg,
                  fg: t.no,
                  onPressed: () => showTradePreviewSheet(
                      context: context, market: market, side: MarketSide.no),
                )),
              ],
            ),
            const SizedBox(height: 8),
            Center(
              child: Wrap(
                spacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _KbHint(keyLabel: 'Y', action: 'Yes', t: t),
                  _KbHint(keyLabel: 'N', action: 'No', t: t),
                  _KbHint(keyLabel: 'Esc', action: 'Back', t: t),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A tiny "[Y] Yes" keycap hint shown on web to surface keyboard shortcuts.
class _KbHint extends StatelessWidget {
  const _KbHint(
      {required this.keyLabel, required this.action, required this.t});
  final String keyLabel;
  final String action;
  final PulsThemeColors t;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          decoration: BoxDecoration(
            color: t.surfaceRaised,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: t.border),
          ),
          child: Text(keyLabel,
              style: TextStyle(
                  color: t.textMuted,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  fontFeatures: PulsColors.tabularFigures)),
        ),
        const SizedBox(width: 3),
        Text(action, style: TextStyle(color: t.textSubtle, fontSize: 10)),
      ],
    );
  }
}

// ── Chart section ─────────────────────────────────────────────────────────────
class _ChartSection extends StatefulWidget {
  const _ChartSection({
    required this.market,
    required this.history,
    required this.loading,
    required this.trendColor,
    required this.trendPositive,
    required this.trend,
    required this.t,
  });
  final Market market;
  final List<double> history;
  final bool loading;
  final Color trendColor;
  final bool trendPositive;
  final double trend;
  final PulsThemeColors t;

  @override
  State<_ChartSection> createState() => _ChartSectionState();
}

class _ChartSectionState extends State<_ChartSection> {
  String _activeTab = 'line'; // 'line', 'candle', 'depth'

  @override
  Widget build(BuildContext context) {
    final t = widget.t;

    Widget chartWidget;
    if (widget.loading) {
      chartWidget = Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.show_chart_rounded, color: t.textSubtle, size: 18),
              const SizedBox(width: 8),
              Text('Loading price history',
                  style: TextStyle(color: t.textMuted, fontSize: 13)),
            ]),
            const SizedBox(height: 8),
            Text(
              'Current YES price ${formatCents(widget.market.yesPrice)} · '
              '${widget.trendPositive ? '+' : ''}${TradeMath.formatPercent(widget.trend)} today',
              style: TextStyle(color: widget.trendColor, fontSize: 12),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    } else if (widget.history.isEmpty) {
      chartWidget = Center(
          child: Text('Chart data unavailable for this market.',
              style: TextStyle(color: t.textSubtle, fontSize: 13)));
    } else {
      switch (_activeTab) {
        case 'candle':
          chartWidget = charts.CandlestickChart(
            prices: widget.history,
            upColor: t.yes,
            downColor: t.no,
          );
          break;
        case 'depth':
          chartWidget = charts.DepthChart(
            currentPrice: widget.market.yesPrice,
            t: t,
          );
          break;
        case 'line':
        default:
          chartWidget =
              _FullChart(prices: widget.history, color: widget.trendColor);
      }
    }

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
              Text('Price Analytics',
                  style: Theme.of(context).textTheme.titleMedium),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: widget.trendPositive ? t.yesBg : t.noBg,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${widget.trendPositive ? '+' : ''}${TradeMath.formatPercent(widget.trend)} 24h',
                  style: TextStyle(
                      color: widget.trendColor,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                      fontFeatures: PulsColors.tabularFigures),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Chart Type Selector Toggles
          Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: t.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _tabBtn('line', 'Line', t),
                _tabBtn('candle', 'Candlestick', t),
                _tabBtn('depth', 'Depth', t),
              ],
            ),
          ),
          const SizedBox(height: 16),

          SizedBox(
            height: widget.loading ? 108 : (kIsWeb ? 260 : 160),
            child: chartWidget,
          ),

          if (_activeTab == 'line' && widget.history.length >= 2) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('${formatCents(widget.history.first)} open',
                    style: TextStyle(
                        color: t.textSubtle,
                        fontSize: 11,
                        fontFeatures: PulsColors.tabularFigures)),
                Text('${formatCents(widget.history.last)} now',
                    style: TextStyle(
                        color: widget.trendColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        fontFeatures: PulsColors.tabularFigures)),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _tabBtn(String key, String label, PulsThemeColors t) {
    final active = _activeTab == key;
    return GestureDetector(
      onTap: () => setState(() => _activeTab = key),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: active ? t.brand : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? Colors.white : t.textSubtle,
            fontSize: 10.5,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}

class _FullChart extends StatelessWidget {
  const _FullChart({required this.prices, required this.color});
  final List<double> prices;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    final spots = prices
        .asMap()
        .entries
        .map((e) => FlSpot(e.key.toDouble(), e.value))
        .toList();
    final minY = prices.reduce((a, b) => a < b ? a : b);
    final maxY = prices.reduce((a, b) => a > b ? a : b);
    final pad = (maxY - minY) < 0.01 ? 0.05 : (maxY - minY) * 0.15;

    return LineChart(
      LineChartData(
        minY: (minY - pad).clamp(0, 1),
        maxY: (maxY + pad).clamp(0, 1),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: 0.25,
          getDrawingHorizontalLine: (_) => FlLine(
            color: t.border,
            strokeWidth: 1,
          ),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 32,
              interval: 0.25,
              getTitlesWidget: (v, _) => Text(
                formatCents(v),
                style: TextStyle(color: t.textSubtle, fontSize: 9),
              ),
            ),
          ),
          rightTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        ),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => t.surfaceRaised,
            getTooltipItems: (spots) => spots
                .map((s) => LineTooltipItem(
                      formatCents(s.y),
                      TextStyle(
                          color: color,
                          fontWeight: FontWeight.w700,
                          fontSize: 12),
                    ))
                .toList(),
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            curveSmoothness: 0.25,
            color: color,
            barWidth: 2.5,
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  color.withValues(alpha: 0.2),
                  color.withValues(alpha: 0.0)
                ],
              ),
            ),
          ),
        ],
      ),
      duration: context.reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 1000),
      curve: Curves.easeOutCubic,
    );
  }
}

// ── Stats grid ────────────────────────────────────────────────────────────────
class _StatsGrid extends StatelessWidget {
  const _StatsGrid({required this.market, required this.t});
  final Market market;
  final PulsThemeColors t;

  @override
  Widget build(BuildContext context) {
    final items = [
      ('Volume', market.volume),
      ('24h Volume', compactUsd(market.volume24hr, dashForZero: true)),
      ('Liquidity', market.liquidity),
      ('Category', market.category),
    ];
    return GridView.count(
      crossAxisCount: MediaQuery.sizeOf(context).width >= 600 ? 4 : 2,
      childAspectRatio: 2.4,
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children:
          items.map((e) => _StatTile(label: e.$1, value: e.$2, t: t)).toList(),
    );
  }
}

// ── Bid/Ask panel ─────────────────────────────────────────────────────────────
class _BidAskPanel extends StatelessWidget {
  const _BidAskPanel({required this.market, required this.t});
  final Market market;
  final PulsThemeColors t;

  @override
  Widget build(BuildContext context) {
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
          Text('Order Book', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                  child: _OrderCell(
                      label: 'Best Bid',
                      value: formatCents(market.bestBid),
                      color: t.yes,
                      t: t)),
              const SizedBox(width: 8),
              Expanded(
                  child: _OrderCell(
                      label: 'Best Ask',
                      value: formatCents(market.bestAsk),
                      color: t.no,
                      t: t)),
              const SizedBox(width: 8),
              Expanded(
                  child: _OrderCell(
                      label: 'Spread',
                      value: formatCents(market.spread),
                      color: t.textMuted,
                      t: t)),
            ],
          ),
          if (market.competitive > 0) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Text('Market depth',
                    style: TextStyle(color: t.textSubtle, fontSize: 11)),
                const SizedBox(width: 8),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: SizedBox(
                      height: 4,
                      child: LinearProgressIndicator(
                        value: market.competitive.clamp(0.0, 1.0),
                        backgroundColor: t.border,
                        valueColor: AlwaysStoppedAnimation(t.brand),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text('${(market.competitive * 100).toStringAsFixed(0)}%',
                    style: TextStyle(
                        color: t.brand,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        fontFeatures: PulsColors.tabularFigures)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _OrderCell extends StatelessWidget {
  const _OrderCell(
      {required this.label,
      required this.value,
      required this.color,
      required this.t});
  final String label;
  final String value;
  final Color color;
  final PulsThemeColors t;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
          color: t.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: t.border)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(
                  color: t.textSubtle,
                  fontSize: 10,
                  fontWeight: FontWeight.w500)),
          const SizedBox(height: 2),
          Text(value,
              style: TextStyle(
                  color: color,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  fontFeatures: PulsColors.tabularFigures)),
        ],
      ),
    );
  }
}

// ── Info row ──────────────────────────────────────────────────────────────────
class _InfoRow extends StatelessWidget {
  const _InfoRow(
      {required this.icon,
      required this.label,
      required this.value,
      required this.t});
  final IconData icon;
  final String label;
  final String value;
  final PulsThemeColors t;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: t.surfaceRaised,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: t.border),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: t.textSubtle),
          const SizedBox(width: 10),
          Text(label, style: TextStyle(color: t.textMuted, fontSize: 13)),
          const Spacer(),
          Text(value,
              style: TextStyle(
                  color: t.text, fontSize: 13, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

// ── Shared widgets ────────────────────────────────────────────────────────────
class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.t, this.highlight = false});
  final String label;
  final PulsThemeColors t;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: highlight ? t.brandSubtle : t.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: highlight ? t.brand : t.border),
      ),
      child: PulsEmojiText(label,
          style: TextStyle(
              color: highlight ? t.brand : t.textMuted,
              fontSize: 11,
              fontWeight: FontWeight.w600)),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.label, required this.value, required this.t});
  final String label;
  final String value;
  final PulsThemeColors t;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: t.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(label.toUpperCase(),
              style: TextStyle(
                  color: t.textSubtle,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.6)),
          const SizedBox(height: 4),
          Text(value,
              style: TextStyle(
                  color: t.text,
                  fontWeight: FontWeight.w700,
                  fontSize: 13.5,
                  fontFeatures: PulsColors.tabularFigures)),
        ],
      ),
    );
  }
}

class _TradeBtn extends StatelessWidget {
  const _TradeBtn(
      {required this.label,
      required this.price,
      required this.bg,
      required this.fg,
      required this.onPressed});
  final String label;
  final String price;
  final Color bg;
  final Color fg;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 50,
      child: Tactile(
        onTap: onPressed,
        pressedScale: 0.97,
        child: Container(
          alignment: Alignment.center,
          decoration: sideButtonDecoration(
            bg: bg,
            fg: fg,
            isDark: Theme.of(context).brightness == Brightness.dark,
          ),
          child: Text('$label $price',
              style: TextStyle(
                  color: fg,
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                  letterSpacing: 0.2,
                  fontFeatures: PulsColors.tabularFigures)),
        ),
      ),
    );
  }
}

String _fmtDate(DateTime v) {
  const m = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec'
  ];
  return '${m[v.month - 1]} ${v.day}, ${v.year}';
}

/// Desktop/web keyboard accelerators for the Market Detail screen:
///   • Y or →  → open the Buy YES sheet
///   • N or ←  → open the Buy NO sheet
///   • Esc      → go back
/// The detail screen has no text inputs, so these never fight the keyboard.
class _KeyboardTradeShortcuts extends StatelessWidget {
  const _KeyboardTradeShortcuts({
    required this.child,
    required this.onYes,
    required this.onNo,
    required this.onBack,
  });

  final Widget child;
  final VoidCallback onYes;
  final VoidCallback onNo;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyY): onYes,
        const SingleActivator(LogicalKeyboardKey.arrowRight): onYes,
        const SingleActivator(LogicalKeyboardKey.keyN): onNo,
        const SingleActivator(LogicalKeyboardKey.arrowLeft): onNo,
        const SingleActivator(LogicalKeyboardKey.escape): onBack,
      },
      child: Focus(autofocus: true, child: child),
    );
  }
}
