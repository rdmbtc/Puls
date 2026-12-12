import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import '../../core/config.dart';
import '../models/market.dart';

/// Fetches YES price history for a market.
///
/// On Web, Polymarket's CLOB endpoint blocks cross-origin browser requests with
/// CORS errors, so we route CLOB history through our CORS-enabled, cached Puls
/// backend (`/api/market/price-history?clobTokenId=...`). On native mobile we
/// can call CLOB directly with backend fallback.
class PriceHistoryService {
  static const _clob = 'https://clob.polymarket.com';

  // Simple in-memory caches
  static final _cache = <String, List<double>>{};
  static final _backendCache = <String, List<double>>{};

  // In-flight requests, keyed like the caches.
  static final _inFlight = <String, Future<List<double>>>{};

  /// Synchronous cache peek, so a card can paint a known series on its first
  /// frame instead of fetching and animating in a second time.
  static List<double>? cachedFor(Market market) {
    final clob = _cache[market.clobTokenId];
    if (clob != null && clob.isNotEmpty) return clob;
    return _backendCache[market.slug];
  }

  /// Preferred entry point: picks the best available source for [market].
  static Future<List<double>> fetchForMarket(Market market) async {
    if (market.clobTokenId.isNotEmpty) {
      final clobHistory = await fetch(market.clobTokenId, slug: market.slug);
      if (clobHistory.isNotEmpty) return clobHistory;
    }
    return fetchFromBackend(market.slug);
  }

  static Future<List<double>> fetch(String clobTokenId, {String slug = ''}) {
    if (clobTokenId.isEmpty) return Future.value(const []);
    final hit = _cache[clobTokenId];
    if (hit != null) return Future.value(hit);

    final key = 'clob:$clobTokenId';
    return _inFlight[key] ??=
        _fetchClob(clobTokenId, slug: slug).whenComplete(() => _inFlight.remove(key));
  }

  static Future<List<double>> _fetchClob(String clobTokenId, {String slug = ''}) async {
    // On Web, always use our cached backend proxy to eliminate browser CORS errors.
    if (kIsWeb) {
      try {
        final uri = Uri.parse(
          '$backendUrl/api/market/price-history?clobTokenId=${Uri.encodeComponent(clobTokenId)}&slug=${Uri.encodeComponent(slug)}',
        );
        final res = await http.get(uri).timeout(const Duration(seconds: 6));
        if (res.statusCode != 200) return [];
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final history = (data['points'] as List? ?? [])
            .map((e) => ((e as Map<String, dynamic>)['yesPrice'] as num).toDouble())
            .toList();
        if (history.isNotEmpty) _cache[clobTokenId] = history;
        return history;
      } catch (_) {
        return [];
      }
    }

    try {
      final uri = Uri.parse(
        '$_clob/prices-history?market=$clobTokenId&interval=1d&fidelity=60',
      );
      final res = await http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return [];
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final history = (data['history'] as List? ?? [])
          .map((e) => (e['p'] as num).toDouble())
          .toList();
      _cache[clobTokenId] = history;
      return history;
    } catch (_) {
      return [];
    }
  }

  /// YES-price series derived from on-chain trades recorded by the backend.
  static Future<List<double>> fetchFromBackend(String slug) {
    if (slug.isEmpty) return Future.value(const []);
    final hit = _backendCache[slug];
    if (hit != null) return Future.value(hit);

    final key = 'backend:$slug';
    return _inFlight[key] ??=
        _fetchBackend(slug).whenComplete(() => _inFlight.remove(key));
  }

  static Future<List<double>> _fetchBackend(String slug) async {
    try {
      final uri = Uri.parse(
        '$backendUrl/api/market/price-history?slug=${Uri.encodeComponent(slug)}&hours=720',
      );
      final res = await http.get(uri).timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return [];
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final history = (data['points'] as List? ?? [])
          .map((e) => ((e as Map<String, dynamic>)['yesPrice'] as num).toDouble())
          .toList();
      if (history.isNotEmpty) _backendCache[slug] = history;
      return history;
    } catch (_) {
      return [];
    }
  }
}
