import 'package:puls/core/config.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;

import '../../core/network/arc_network.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/market_image.dart';
import '../../core/utils/prefetch_stub.dart'
    if (dart.library.js_interop) '../../core/utils/prefetch_web.dart';
import '../models/market.dart';

class PolymarketRepository {
  int _offset = 0;
  String? lastRawMarketsJson;

  /// Parses a cached raw JSON array from `/api/markets` synchronously for
  /// instant Frame-1 SWR hydration.
  List<Market> parseRawMarketsJson(String rawJson) {
    try {
      final list = json.decode(rawJson) as List<dynamic>;
      final parsed = list
          .whereType<Map<String, dynamic>>()
          .where(_isTradeable)
          .map(_parse)
          .whereType<Market>()
          .toList();
      _sortPinnedFirst(parsed);
      return parsed;
    } catch (_) {
      return const [];
    }
  }

  static void _sortPinnedFirst(List<Market> markets) {
    markets.sort((a, b) {
      final aDep = a.contractAddress != null ? 1 : 0;
      final bDep = b.contractAddress != null ? 1 : 0;
      return bDep - aDep;
    });
  }

  static List<dynamic>? _array(Object? value) {
    final decoded = value is String ? json.decode(value) : value;
    return decoded is List ? decoded : null;
  }

  static num? _finiteNumber(Object? value) {
    final number = value is num
        ? value
        : value is String
            ? num.tryParse(value)
            : null;
    return number != null && number.isFinite ? number : null;
  }

  static DateTime? _endDate(Map<String, dynamic> json) {
    for (final value in [json['endDate'], json['endDateIso']]) {
      if (value is! String) continue;
      final parsed = DateTime.tryParse(value);
      if (parsed != null) return parsed;
    }
    return null;
  }

  Future<List<Market>> fetchMarkets({int limit = 100}) async {
    final off = _offset;
    _offset = (_offset + limit) % 500; // cycle through top 500 on pull-to-refresh

    // On initial web boot, consume the early /api/markets?limit=100&offset=0 fetch
    // already launched in web/index.html while Flutter WASM was loading (0ms wait!).
    if (off == 0 && limit == 100) {
      final prefetched = await consumePrefetchedMarketsJson();
      if (prefetched != null && prefetched.isNotEmpty) {
        final parsed = parseRawMarketsJson(prefetched);
        if (parsed.isNotEmpty) {
          lastRawMarketsJson = prefetched;
          return parsed;
        }
      }
    }

    // Single slim request to the backend's pre-serialized master cache (instead
    // of 2 parallel 300KB requests + blocking on external gamma-api.polymarket.com).
    final markets = await _fetch(limit, off);
    _sortPinnedFirst(markets);
    return markets;
  }

  /// Pulls live World Cup 2026 markets straight from Polymarket asynchronously
  /// so the dedicated "World Cup" feed category stays populated WITHOUT blocking
  /// initial feed paint.
  Future<List<Market>> fetchWorldCupMarkets() async {
    const slugs = ['world-cup-winner'];
    final out = <Market>[];
    for (final slug in slugs) {
      try {
        final uri = Uri.parse('https://gamma-api.polymarket.com/events?slug=$slug');
        final res = await http
            .get(uri, headers: {'Accept': 'application/json'})
            .timeout(const Duration(seconds: 10));
        if (res.statusCode != 200) continue;
        final events = json.decode(res.body) as List<dynamic>;
        if (events.isEmpty) continue;
        final ev = events.first as Map<String, dynamic>;
        final mkts = (ev['markets'] as List<dynamic>?) ?? const [];
        for (final raw in mkts) {
          final j = raw as Map<String, dynamic>;
          if (!_isTradeable(j)) continue;
          final m = _parse(j);
          if (m == null) continue;
          out.add(m);
        }
      } catch (_) {
        // best-effort — never break the feed because of the WC fetch
      }
    }
    return out;
  }

  /// Fetches a single market by slug — used for share deep links (/m/<slug>)
  /// when the market isn't in the currently loaded feed page.
  Future<Market?> fetchMarketBySlug(String slug) async {
    // 1) Polymarket gamma API (open CORS) — covers real Polymarket markets.
    try {
      final uri = Uri.parse(
        'https://gamma-api.polymarket.com/markets?slug=${Uri.encodeQueryComponent(slug)}',
      );
      final res = await http
          .get(uri, headers: {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final list = json.decode(res.body) as List<dynamic>;
        if (list.isNotEmpty) {
          final market = _parse(list.first as Map<String, dynamic>);
          if (market != null) return market;
        }
      }
    } catch (_) {
      // fall through to backend
    }
    // 2) Puls backend — covers custom user-created markets.
    try {
      final uri = Uri.parse(
        '$backendUrl/api/market/info?slug=${Uri.encodeQueryComponent(slug)}',
      );
      final res = await http
          .get(uri, headers: {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final j = json.decode(res.body) as Map<String, dynamic>;
        if (!ArcNetwork.testnet.matches(j)) return null;
        return _parse({
          'id': slug,
          'slug': slug,
          'question': j['question'] ?? slug,
          'image': marketImageUrl(j),
          'contractAddress': j['contractAddress'],
          'yesPrice': j['yesPrice'],
          'noPrice': j['noPrice'],
          'outcomePrices': '["${j['yesPrice'] ?? 0.5}","${j['noPrice'] ?? 0.5}"]',
          'volumeNum': j['totalVolume'],
          'endDate': j['deadline'] != null
              ? DateTime.fromMillisecondsSinceEpoch(((j['deadline'] is num ? j['deadline'] : num.tryParse('${j['deadline']}') ?? 0) as num).toInt() * 1000)
                  .toIso8601String()
              : null,
        });
      }
    } catch (_) {
      // not found anywhere
    }
    return null;
  }

  Future<List<Market>> _fetch(int limit, int offset) async {
    final uri = Uri.parse(
      '$backendUrl/api/markets?limit=$limit&offset=$offset',
    );
    final res = await http
        .get(uri, headers: {'Accept': 'application/json'})
        .timeout(const Duration(seconds: 12));
    if (res.statusCode != 200) return [];
    if (offset == 0 && res.body.isNotEmpty) {
      lastRawMarketsJson = res.body;
    }
    final list = json.decode(res.body) as List<dynamic>;
    return list
        .whereType<Map<String, dynamic>>()
        .where(_isTradeable)
        .map(_parse)
        .whereType<Market>()
        .toList();
  }

  /// Whether a raw market JSON is still open for trading.
  ///
  /// The feed used to list anything the backend returned. A finished event —
  /// deadline in the past, `closed`, or `acceptingOrders: false` — looked
  /// exactly like a live one, right up until the buy sheet came back with
  /// "This market has closed" from `/api/trade/buy`, which rejects any trade
  /// whose deadline has passed. The backend filters these out now; this is the
  /// second line of defence, because `/api/markets` is served from a 30s cache
  /// (and a last-known-good fallback that can be considerably older).
  static bool _isTradeable(Map<String, dynamic> j) {
    if ((j['question'] ?? '')
        .toString()
        .toUpperCase()
        .contains('INTERNAL SMOKE TEST ONLY')) return false;
    if (j['closed'] == true) return false;
    if (j['active'] == false) return false;
    if (j['ended'] == true) return false;
    if (j['resolved'] == true) return false;
    if (j['acceptingOrders'] == false) return false;

    final end = _endDate(j);
    if (end != null && end.isBefore(DateTime.now())) return false;

    return true;
  }

  Market? _parse(Map<String, dynamic> j) {
    // This feed supplies the legacy Arc Testnet market views, including
    // cached and prefetched pages. Mainnet uses its own Pari repository.
    if (!ArcNetwork.testnet.matches(j)) return null;
    try {
      final rawPrices = _array(j['outcomePrices'] ?? const [0.5, 0.5]);
      if (rawPrices == null) return null;
      final prices = rawPrices
          .map((p) => _finiteNumber(p)?.toDouble() ?? 0.5)
          .toList();
      if (prices.length < 2) return null;

      String category = _inferCategory(j);

      final volNum = _finiteNumber(j['volumeNum'])?.toDouble() ??
          _finiteNumber(j['volume'])?.toDouble() ?? 0;
      final liqNum = _finiteNumber(j['liquidityNum'])?.toDouble() ??
          _finiteNumber(j['liquidity'])?.toDouble() ?? 0;
      final trend = _finiteNumber(j['oneDayPriceChange'])?.toDouble() ?? 0.0;
      final deadline =
          _endDate(j) ?? DateTime.now().add(const Duration(days: 30));

      // Freshly deployed on-chain LMSR pools sit at exactly 50/50 until the
      // first trade — that's "no price discovery yet", not a real signal.
      // Prefer Polymarket's live odds in that case so the feed shows real
      // market prices instead of a wall of 50¢ placeholders.
      final onchainYes = _finiteNumber(j['yesPrice'])?.toDouble();
      final onchainNo = _finiteNumber(j['noPrice'])?.toDouble();
      final hasPriceDiscovery =
          onchainYes != null && (onchainYes - 0.5).abs() > 0.001;
      final yesPrice = hasPriceDiscovery ? onchainYes : prices[0];
      final noPrice =
          hasPriceDiscovery ? (onchainNo ?? (1 - yesPrice)) : prices[1];

      return Market(
        id: j['id']?.toString() ?? j['slug']?.toString() ?? '',
        slug: j['slug'] as String? ?? '',
        contractAddress: j['contractAddress'] as String?,
        question: j['question'] as String? ?? '',
        category: category,
        context: j['description'] as String? ?? '',
        yesPrice: yesPrice.clamp(0.01, 0.99),
        noPrice: noPrice.clamp(0.01, 0.99),
        volume: compactUsd(volNum),
        liquidity: compactUsd(liqNum),
        deadline: deadline,
        trend: trend,
        isFeatured: j['featured'] == true || j['new'] == true,
        tags: [category],
        history: const [],
        comments: const [],
        news: const [],
        imageUrl: marketImageUrl(j),
        volume24hr: _finiteNumber(j['volume24hr'])?.toDouble() ?? 0,
        lastTradePrice: _finiteNumber(j['lastTradePrice'])?.toDouble() ?? prices[0],
        bestBid: _finiteNumber(j['bestBid'])?.toDouble() ?? 0,
        bestAsk: _finiteNumber(j['bestAsk'])?.toDouble() ?? 0,
        spread: _finiteNumber(j['spread'])?.toDouble() ?? 0,
        clobTokenId: _firstClobToken(j['clobTokenIds']),
        liquidityNum: liqNum,
        volumeNum: volNum,
        competitive: _finiteNumber(j['competitive'])?.toDouble() ?? 0,
        createdByAgent: j['createdByAgent'] == true,
        pulsTrades: _finiteNumber(j['pulsTrades'])?.toInt() ?? 0,
        pulsHolders: _finiteNumber(j['pulsHolders'])?.toInt() ?? 0,
        pulsVolume: _finiteNumber(j['pulsVolume'])?.toDouble() ?? 0,
        commentsCount: _finiteNumber(j['commentsCount'])?.toInt() ?? 0,
      );
    } catch (_) {
      return null;
    }
  }

  String _inferCategory(Map<String, dynamic> j) {
    // 1. Try tags inside events (sometimes present)
    final events = j['events'] as List<dynamic>?;
    if (events != null && events.isNotEmpty) {
      final ev = events.first as Map<String, dynamic>;
      final tags = ev['tags'] as List<dynamic>?;
      if (tags != null && tags.isNotEmpty) {
        final label = (tags.first as Map)['label'] as String?;
        if (label != null && label.isNotEmpty) return label;
      }
      // 2. Use seriesSlug to infer category
      final series = ev['series'];
      String? slug;
      if (series is List && series.isNotEmpty) {
        slug = (series.first as Map)['slug'] as String?;
      } else if (series is Map) {
        slug = series['slug'] as String?;
      }
      if (slug != null) {
        if (slug.contains('nba') || slug.contains('nfl') || slug.contains('nhl') ||
            slug.contains('mlb') || slug.contains('soccer') || slug.contains('football') ||
            slug.contains('basketball') || slug.contains('tennis') || slug.contains('golf') ||
            slug.contains('ufc') || slug.contains('boxing') || slug.contains('cricket') ||
            slug.contains('counter-strike') || slug.contains('esport') || slug.contains('dota') ||
            slug.contains('league-of-legends') || slug.contains('valorant')) {
          return _slugToCategory(slug);
        }
      }
      // 3. Use event title keywords
      final title = (ev['title'] as String? ?? '').toLowerCase();
      return _titleToCategory(title);
    }
    // 4. Fall back to market question keywords
    final q = (j['question'] as String? ?? '').toLowerCase();
    return _titleToCategory(q);
  }

  String _slugToCategory(String slug) {
    if (slug.contains('counter-strike') || slug.contains('esport') ||
        slug.contains('dota') || slug.contains('valorant') || slug.contains('league-of-legends')) { return 'Esports'; }
    if (slug.contains('nba') || slug.contains('basketball')) { return 'Basketball'; }
    if (slug.contains('nfl') || slug.contains('football')) { return 'Football'; }
    if (slug.contains('nhl') || slug.contains('hockey')) { return 'Hockey'; }
    if (slug.contains('mlb') || slug.contains('baseball')) { return 'Baseball'; }
    if (slug.contains('soccer')) { return 'Soccer'; }
    if (slug.contains('tennis')) { return 'Tennis'; }
    if (slug.contains('golf')) { return 'Golf'; }
    if (slug.contains('ufc') || slug.contains('boxing') || slug.contains('mma')) { return 'Combat Sports'; }
    if (slug.contains('cricket')) { return 'Cricket'; }
    return 'Sports';
  }

  String _titleToCategory(String text) {
    // World Cup gets its own first-class category (real Polymarket markets).
    if (text.contains('world cup') || text.contains('fifa')) { return 'World Cup'; }
    if (text.contains('bitcoin') || text.contains('crypto') || text.contains('eth') ||
        text.contains('btc') || text.contains('solana') || text.contains('token') ||
        text.contains('defi') || text.contains('nft')) { return 'Crypto'; }
    if (text.contains('election') || text.contains('president') || text.contains('senate') ||
        text.contains('congress') || text.contains('vote') || text.contains('trump') ||
        text.contains('democrat') || text.contains('republican') || text.contains('poll')) { return 'Politics'; }
    if (text.contains('stock') || text.contains('ipo') || text.contains('market cap') ||
        text.contains('nasdaq') || text.contains('s&p') || text.contains('fed') ||
        text.contains('interest rate') || text.contains('gdp') || text.contains('inflation')) { return 'Finance'; }
    if (text.contains('ai') || text.contains('openai') || text.contains('gpt') ||
        text.contains('spacex') || text.contains('tesla') || text.contains('apple') ||
        text.contains('google') || text.contains('microsoft') || text.contains('tech')) { return 'Tech'; }
    if (text.contains('oil') || text.contains('gold') || text.contains('silver') ||
        text.contains('commodity') || text.contains('crude') || text.contains('gas')) { return 'Commodities'; }
    if (text.contains('nba') || text.contains('nfl') || text.contains('soccer') ||
        text.contains('tennis') || text.contains('golf') || text.contains('ufc') ||
        text.contains('cricket') || text.contains('counter-strike') || text.contains('esport')) { return 'Sports'; }
    if (text.contains('oscar') || text.contains('grammy') || text.contains('movie') ||
        text.contains('show') || text.contains('celebrity') || text.contains('music')) { return 'Entertainment'; }
    if (text.contains('climate') || text.contains('weather') || text.contains('hurricane') ||
        text.contains('earthquake') || text.contains('science')) { return 'Science'; }
    return 'General';
  }

  String _firstClobToken(dynamic raw) {
    if (raw == null) return '';
    try {
      final list = _array(raw);
      return list != null && list.isNotEmpty ? list.first?.toString() ?? '' : '';
    } catch (_) {
      return '';
    }
  }
}
