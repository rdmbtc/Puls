import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/config.dart' show appUrl;
import '../core/utils/kv_store.dart';
import '../core/utils/trade_math.dart';
import '../data/mock/mock_market_repository.dart';
import '../data/models/market.dart';
import '../data/models/position.dart';
import '../data/polymarket/polymarket_repository.dart';

enum FeedStatus { loading, loaded, error }

class PulsAppState extends ChangeNotifier {
  static PulsAppState? instance;

  PulsAppState({required this.mockRepo}) {
    instance = this;
    _positions = List<Position>.from(mockRepo.initialPositions);
    _watchlistIds = mockRepo.initialWatchlistIds.toSet();
    // Restore the saved theme so a dark/light choice survives a reload.
    final savedTheme = kvGet(_kThemeKey);
    if (savedTheme == 'dark') {
      themeMode = ThemeMode.dark;
    } else if (savedTheme == 'light') {
      themeMode = ThemeMode.light;
    }
    // AI Oracle Panel is opt-in (off by default) — restore the saved choice.
    aiOracleEnabled = kvGet(_kOracleKey) == 'on';
    // Reduce-motion: null = follow the OS setting; 'on'/'off' = explicit override.
    final savedReduceMotion = kvGet(_kReduceMotionKey);
    if (savedReduceMotion == 'on') {
      reduceMotionOverride = true;
    } else if (savedReduceMotion == 'off') {
      reduceMotionOverride = false;
    }
    if (kIsWeb) {
      final q = Uri.base.queryParameters['terminal'];
      if (q != null && (q == 'true' || q == '1')) {
        pendingTerminal = true;
        onboardingComplete = true;
      }
      if (Uri.base.pathSegments.contains('terminal')) {
        pendingTerminal = true;
        onboardingComplete = true;
      }
    }
    _hydrateCachedMarkets();
    _loadMarkets(silent: _markets.isNotEmpty);
  }

  static const String _kThemeKey = 'puls_theme_mode';
  static const String _kOracleKey = 'puls_ai_oracle';
  static const String _kReduceMotionKey = 'puls_reduce_motion';
  static const String _kMarketsCacheKey = 'puls_markets_cache_v2';
  static const int _kMarketsCacheMaxAgeMs = 15 * 60 * 1000;

  final MockMarketRepository mockRepo;
  final _polymarket = PolymarketRepository();

  List<Market> _markets = [];
  List<Position> _positions = [];
  Set<String> _watchlistIds = {};
  List<Market>? _cachedFeed; // invalidated whenever _markets/_positions change

  FeedStatus feedStatus = FeedStatus.loading;
  String? feedError;

  bool onboardingComplete = false;
  bool pendingTerminal = false;
  ThemeMode themeMode = ThemeMode.dark;
  bool fastBuyEnabled = false;
  double fastBuyAmount = 1.0;
  // AI Oracle Panel on market detail — opt-in, off by default.
  bool aiOracleEnabled = false;

  /// Reduce-motion override: null = follow the OS setting, true/false = explicit.
  bool? reduceMotionOverride;

  List<Market> get markets => List.unmodifiable(_markets);
  List<Position> get positions => List.unmodifiable(_positions);
  List<String> get watchlistIds => List.unmodifiable(_watchlistIds);

  List<String> get categories {
    final cats = _markets
        .where((m) => !m.createdByAgent)
        .map((m) => m.category)
        .toSet()
        .toList();
    cats.sort();
    // Agent-created markets get their own category instead of polluting the feed.
    if (_markets.any((m) => m.createdByAgent)) cats.add('AI Agents');
    return cats;
  }

  // Rank by real Pulse engagement first (holders/trades/comments); fall back to
  // external Polymarket volume only to order the zero-Pulse-activity tail.
  static int _byHotness(Market a, Market b) {
    final p = b.pulsScore.compareTo(a.pulsScore);
    return p != 0 ? p : b.volumeNum.compareTo(a.volumeNum);
  }

  /// The main feed: untraded, NON-agent markets, hottest (most trading
  /// activity) first. Agent-created markets are surfaced separately via
  /// [agentMarkets] / the "AI Agents" category.
  ///
  /// Cached: `feedMarkets` is read on every feed build (including every
  /// live-update rebuild), and the old getter re-filtered + re-sorted the
  /// whole market list each time. The cache is invalidated only when
  /// `_markets`/`_positions` actually change.
  List<Market> get feedMarkets {
    final cached = _cachedFeed;
    if (cached != null) return cached;
    final tradedIds = _positions.map((p) => p.marketId).toSet();
    final fresh = _markets
        .where((m) => !tradedIds.contains(m.id) && !m.createdByAgent)
        .toList()
      ..sort(_byHotness);
    _cachedFeed = fresh.isNotEmpty ? fresh : List.of(_markets);
    return _cachedFeed!;
  }

  void _invalidateFeedCache() => _cachedFeed = null;

  /// Agent-created markets ("AI Agents" category), hottest first.
  List<Market> get agentMarkets {
    final tradedIds = _positions.map((p) => p.marketId).toSet();
    return _markets
        .where((m) => m.createdByAgent && !tradedIds.contains(m.id))
        .toList()
      ..sort(_byHotness);
  }

  List<Market> get watchlistMarkets =>
      _markets.where((m) => _watchlistIds.contains(m.id)).toList();

  Market? marketById(String id) {
    for (final m in _markets) {
      if (m.id == id || m.slug == id) return m;
    }
    return null;
  }

  /// Resolves a market by slug for share deep links (/m/<slug>). Checks the
  /// loaded feed first; otherwise fetches the single market and adds it to the
  /// feed so detail screens can look it up by id.
  Future<Market?> ensureMarketBySlug(String slug) async {
    final clean = Uri.decodeComponent(slug).trim().toLowerCase();
    for (final m in _markets) {
      if (m.slug.toLowerCase() == clean || m.id.toLowerCase() == clean)
        return m;
    }
    final fetched = await _polymarket.fetchMarketBySlug(clean);
    if (fetched == null) return null;
    _markets = [fetched, ..._markets];
    _invalidateFeedCache();
    notifyListeners();
    return fetched;
  }

  bool isWatchlisted(String marketId) => _watchlistIds.contains(marketId);

  void _hydrateCachedMarkets() {
    try {
      final raw = kvGet(_kMarketsCacheKey);
      if (raw == null || raw.isEmpty) return;
      final envelope = jsonDecode(raw) as Map<String, dynamic>?;
      if (envelope == null) return;
      final savedAt = (envelope['ts'] as num?)?.toInt() ?? 0;
      final now = DateTime.now().millisecondsSinceEpoch;
      if (now - savedAt > _kMarketsCacheMaxAgeMs) return;
      final body = envelope['body'] as String?;
      if (body == null || body.isEmpty) return;
      final hydrated = _polymarket.parseRawMarketsJson(body);
      if (hydrated.isNotEmpty) {
        _markets = hydrated;
        _invalidateFeedCache();
        feedStatus = FeedStatus.loaded;
      }
    } catch (_) {}
  }

  void _saveCachedMarkets(String? rawJson) {
    if (rawJson == null || rawJson.isEmpty || rawJson.length > 350000) return;
    try {
      kvSet(
        _kMarketsCacheKey,
        jsonEncode({
          'ts': DateTime.now().millisecondsSinceEpoch,
          'body': rawJson,
        }),
      );
    } catch (_) {}
  }

  bool _wcMerged = false;

  Future<void> _mergeWorldCupMarketsInBackground() async {
    if (_wcMerged) return;
    _wcMerged = true;
    try {
      final wc = await _polymarket.fetchWorldCupMarkets();
      if (wc.isEmpty) return;
      final seen = <String>{
        for (final m in _markets) m.id.isNotEmpty ? m.id : m.slug,
      };
      final extra = <Market>[];
      for (final m in wc) {
        final key = m.id.isNotEmpty ? m.id : m.slug;
        if (key.isNotEmpty && seen.add(key)) extra.add(m);
      }
      if (extra.isNotEmpty) {
        _markets = [..._markets, ...extra];
        _invalidateFeedCache();
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> _loadMarkets({bool silent = false}) async {
    if (!silent) {
      feedStatus = FeedStatus.loading;
      notifyListeners();
    }
    try {
      debugPrint('[Puls] Fetching Polymarket markets…');
      final fetched = await _polymarket.fetchMarkets(limit: 100);
      if (fetched.isNotEmpty) {
        _markets = fetched;
        _invalidateFeedCache();
        _saveCachedMarkets(_polymarket.lastRawMarketsJson);
        debugPrint('[Puls] Loaded ${_markets.length} markets');
        feedStatus = FeedStatus.loaded;
        feedError = null;
        // Populate World Cup category asynchronously without delaying first paint.
        _mergeWorldCupMarketsInBackground();
      } else if (_markets.isEmpty) {
        feedStatus = FeedStatus.loaded;
      }
    } catch (e, st) {
      debugPrint('[Puls] Fetch error: $e\n$st');
      if (_markets.isEmpty) {
        feedError = e.toString();
        feedStatus = FeedStatus.error;
      }
    }
    notifyListeners();
  }

  Future<void> refresh() => _loadMarkets(silent: _markets.isNotEmpty);

  void completeOnboarding() {
    onboardingComplete = true;
    notifyListeners();
  }

  bool webLandingDismissed = false;
  void dismissWebLanding({bool terminal = false}) {
    // On the marketing landing host (pulsmarket.tech) the product lives on the
    // app subdomain — send the visitor there so pulsmarket.tech stays the
    // landing and app.pulsmarket.tech is the app. Elsewhere (the app subdomain
    // itself, or local dev) just dismiss the landing to reveal onboarding slides.
    if (kIsWeb) {
      final host = Uri.base.host;
      if (host == 'pulsmarket.tech' || host == 'www.pulsmarket.tech') {
        final dest = terminal ? '$appUrl/?terminal=true' : appUrl;
        launchUrl(Uri.parse(dest), webOnlyWindowName: '_self');
        return;
      }
    }
    if (terminal) {
      pendingTerminal = true;
      onboardingComplete = true;
    }
    webLandingDismissed = true;
    notifyListeners();
  }

  void toggleThemeMode() {
    themeMode = themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    // Persist so the choice is kept across reloads/sessions.
    kvSet(_kThemeKey, themeMode == ThemeMode.dark ? 'dark' : 'light');
    notifyListeners();
  }

  void toggleFastBuy() {
    fastBuyEnabled = !fastBuyEnabled;
    notifyListeners();
  }

  void toggleAiOracle() {
    aiOracleEnabled = !aiOracleEnabled;
    kvSet(_kOracleKey, aiOracleEnabled ? 'on' : 'off');
    notifyListeners();
  }

  /// Set the reduce-motion override (true = reduce, false = full motion).
  /// Overrides the OS "reduce motion" setting app-wide.
  void setReduceMotion(bool value) {
    reduceMotionOverride = value;
    kvSet(_kReduceMotionKey, value ? 'on' : 'off');
    notifyListeners();
  }

  void setFastBuyAmount(double amount) {
    fastBuyAmount = amount;
    notifyListeners();
  }

  void toggleWatchlist(String marketId) {
    if (_watchlistIds.contains(marketId)) {
      _watchlistIds.remove(marketId);
    } else {
      _watchlistIds.add(marketId);
    }
    notifyListeners();
  }

  Position addDemoPosition({
    required Market market,
    required MarketSide side,
    required double amount,
  }) {
    final price = side == MarketSide.yes ? market.yesPrice : market.noPrice;
    final shares = TradeMath.estimatedShares(amount: amount, price: price);
    final position = Position(
      id: 'pos-${DateTime.now().microsecondsSinceEpoch}',
      marketId: market.id,
      question: market.question,
      side: side,
      amount: amount,
      entryPrice: price,
      currentPrice: price,
      shares: shares,
      openedAt: DateTime.now(),
    );
    _positions.insert(0, position);
    _invalidateFeedCache();
    notifyListeners();
    return position;
  }
}

class PulsStateScope extends InheritedNotifier<PulsAppState> {
  const PulsStateScope({
    required PulsAppState super.notifier,
    required super.child,
    super.key,
  });

  static PulsAppState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<PulsStateScope>();
    assert(scope != null, 'PulsStateScope not found');
    return scope!.notifier!;
  }

  static PulsAppState? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PulsStateScope>()?.notifier;
}
