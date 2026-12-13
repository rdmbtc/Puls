import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:puls/data/polymarket/price_history_service.dart';

void main() {
  test('simultaneous history callers share a request and both complete',
      () async {
    var requests = 0;
    final response = Completer<http.Response>();
    final client = MockClient((request) {
      requests++;
      return response.future;
    });
    try {
      await http.runWithClient(() async {
        final first = PriceHistoryService.fetch('shared-history');
        final second = PriceHistoryService.fetch('shared-history');
        response.complete(http.Response(
          jsonEncode({
            'history': [
              {'p': 0.6},
            ],
          }),
          200,
        ));
        expect(await first, [0.6]);
        expect(await second, [0.6]);
        expect(requests, 1);
      }, () => client);
    } finally {
      client.close();
    }
  });

  test('empty CLOB history can be retried when prices become available',
      () async {
    var requests = 0;
    final client = MockClient((request) async {
      requests++;
      return http.Response(
        jsonEncode({
          'history': requests == 1
              ? []
              : [
                  {'p': 0.4},
                  {'p': 0.6},
                ],
        }),
        200,
      );
    });
    try {
      await http.runWithClient(() async {
        expect(await PriceHistoryService.fetch('retry-empty-history'), isEmpty);
        expect(
            await PriceHistoryService.fetch('retry-empty-history'), [0.4, 0.6]);
        expect(requests, 2);
        expect(
            await PriceHistoryService.fetch('retry-empty-history'), [0.4, 0.6]);
        expect(requests, 2);
      }, () => client);
    } finally {
      client.close();
    }
  });

  test('CLOB history preserves valid points alongside malformed entries',
      () async {
    final client = MockClient((request) async => http.Response(
          jsonEncode({
            'history': [
              {'p': 0},
              null,
              {'p': '0.25'},
              {'p': 'NaN'},
              {'p': 'Infinity'},
              {'p': -0.1},
              {'p': 1.1},
              {'p': 'invalid'},
              {},
              {'p': 1},
            ],
          }),
          200,
        ));
    try {
      final prices = await http.runWithClient(
        () => PriceHistoryService.fetch('mixed-clob-history'),
        () => client,
      );
      expect(prices, [0, 0.25, 1]);
    } finally {
      client.close();
    }
  });

  test('backend history preserves valid points alongside malformed entries',
      () async {
    final client = MockClient((request) async => http.Response(
          jsonEncode({
            'points': [
              {'yesPrice': 0.3},
              'invalid',
              {'yesPrice': '0.7'},
              {'yesPrice': null},
              {'yesPrice': 'NaN'},
              {'yesPrice': 2},
            ],
          }),
          200,
        ));
    try {
      final prices = await http.runWithClient(
        () => PriceHistoryService.fetchFromBackend('mixed-backend-history'),
        () => client,
      );
      expect(prices, [0.3, 0.7]);
    } finally {
      client.close();
    }
  });
}
