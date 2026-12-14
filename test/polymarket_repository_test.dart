import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:puls/data/polymarket/polymarket_repository.dart';

void main() {
  group('market response parsing', () {
    test('the testnet cache excludes mainnet and conflicting labels', () {
      final markets = PolymarketRepository().parseRawMarketsJson(jsonEncode([
        {'id': 'legacy'},
        {'id': 'test', 'arcChainId': 5042002, 'network': 'testnet'},
        {'id': 'main', 'network': 'mainnet'},
        {'id': 'mixed', 'chainId': 5042, 'network': 'testnet'},
      ]));
      expect(markets.map((m) => m.id).toSet(), {'legacy', 'test'});
    });

    for (final encoded in [false, true]) {
      test('accepts ${encoded ? 'encoded' : 'native'} arrays', () {
        final prices = ['0.7', 0.3];
        final tokens = ['yes-token', 'no-token'];
        final markets = PolymarketRepository().parseRawMarketsJson(jsonEncode([
          {
            'id': 'array-market',
            'outcomePrices': encoded ? jsonEncode(prices) : prices,
            'clobTokenIds': encoded ? jsonEncode(tokens) : tokens,
          },
        ]));

        expect(markets, hasLength(1));
        expect(markets.single.yesPrice, 0.7);
        expect(markets.single.noPrice, 0.3);
        expect(markets.single.clobTokenId, 'yes-token');
      });
    }

    test('accepts finite numeric strings without dropping the market', () {
      final markets = PolymarketRepository().parseRawMarketsJson(jsonEncode([
        {
          'id': 'numeric-market',
          'volumeNum': '1200.5',
          'liquidityNum': '250',
          'oneDayPriceChange': '-0.03',
          'yesPrice': '0.72',
          'noPrice': '0.28',
          'volume24hr': '125',
          'lastTradePrice': '0.71',
          'bestBid': '0.7',
          'bestAsk': '0.73',
          'spread': '0.03',
          'competitive': '0.9',
          'pulsTrades': '4',
          'pulsHolders': '3',
          'pulsVolume': '20.5',
          'commentsCount': '2',
        },
      ]));

      expect(markets, hasLength(1));
      final market = markets.single;
      expect(market.volumeNum, 1200.5);
      expect(market.liquidityNum, 250);
      expect(market.trend, -0.03);
      expect(market.yesPrice, 0.72);
      expect(market.noPrice, 0.28);
      expect(market.volume24hr, 125);
      expect(market.lastTradePrice, 0.71);
      expect(market.bestBid, 0.7);
      expect(market.bestAsk, 0.73);
      expect(market.spread, 0.03);
      expect(market.competitive, 0.9);
      expect(market.pulsTrades, 4);
      expect(market.pulsHolders, 3);
      expect(market.pulsVolume, 20.5);
      expect(market.commentsCount, 2);
    });

    test('uses finite defaults for non-finite numeric strings', () {
      final markets = PolymarketRepository().parseRawMarketsJson(jsonEncode([
        {
          'id': 'non-finite-market',
          'outcomePrices': '["NaN", "Infinity"]',
          'yesPrice': 'NaN',
          'volumeNum': 'Infinity',
          'volume': '100',
          'liquidityNum': '-Infinity',
          'oneDayPriceChange': 'NaN',
          'bestBid': 'Infinity',
          'pulsTrades': 'Infinity',
        },
      ]));

      expect(markets, hasLength(1));
      final market = markets.single;
      expect(market.yesPrice, 0.5);
      expect(market.noPrice, 0.5);
      expect(market.volumeNum, 100);
      expect(market.liquidityNum, 0);
      expect(market.trend, 0);
      expect(market.bestBid, 0);
      expect(market.pulsTrades, 0);
    });

    test('malformed optional dates do not discard the cached feed', () {
      final markets = PolymarketRepository().parseRawMarketsJson(jsonEncode([
        {'id': 'valid'},
        {'id': 'malformed', 'endDate': 123, 'endDateIso': false},
        {'id': 'closed', 'closed': true},
      ]));

      expect(
          markets.map((market) => market.id).toSet(), {'valid', 'malformed'});
    });

    test('falls back to an ISO deadline and excludes expired markets', () {
      final markets = PolymarketRepository().parseRawMarketsJson(jsonEncode([
        {
          'id': 'expired',
          'endDate': 123,
          'endDateIso': '2000-01-01T00:00:00Z',
        },
        {
          'id': 'future',
          'endDate': 123,
          'endDateIso': '2100-01-01T00:00:00Z',
        },
      ]));

      expect(markets.map((market) => market.id), ['future']);
      expect(markets.single.deadline, DateTime.utc(2100));
    });

    test('malformed optional dates do not break a live feed request', () async {
      final client = MockClient((request) async => http.Response(
          jsonEncode([
            {'id': 'valid'},
            {'id': 'malformed', 'endDate': 123},
            {'id': 'closed', 'acceptingOrders': false},
          ]),
          200));
      try {
        final markets = await http.runWithClient(
          () => PolymarketRepository().fetchMarkets(limit: 20),
          () => client,
        );

        expect(
          markets.map((market) => market.id).toSet(),
          {'valid', 'malformed'},
        );
      } finally {
        client.close();
      }
    });
  });
}
