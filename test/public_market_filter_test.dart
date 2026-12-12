import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:puls/data/polymarket/polymarket_repository.dart';

void main() {
  test('public market feed excludes internal smoke records without hiding public zero',
      () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/api/markets');
      return http.Response(jsonEncode([
        {'id': '0', 'question': 'Public market zero'},
        {'id': '1', 'question': 'INTERNAL SMOKE TEST ONLY: operator funds'},
        {'id': '2', 'question': 'internal smoke test only'},
        {'id': '3', 'question': 'Another public market'},
      ]), 200);
    });
    try {
      final markets = await http.runWithClient(
        () => PolymarketRepository().fetchMarkets(limit: 20),
        () => client,
      );
      expect(markets.map((market) => market.id).toSet(), {'0', '3'});
    } finally {
      client.close();
    }
  });
}
