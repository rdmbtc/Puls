import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:puls/data/pari/pari_api_client.dart';

Map<String, dynamic> status() => {
      'ok': true,
      'mode': 'pari-mutuel',
      'enabled': true,
      'factory': PariConfig.testnetFactory,
    };
Map<String, dynamic> factory() => {
      'ok': true,
      'mode': 'pari-mutuel',
      'factory': PariConfig.testnetFactory,
      'usdc': PariConfig.usdc,
      'treasury': '0xD138925168aD03fEe0Cca73cD949F1077C82c093',
      'resolver': '0xD138925168aD03fEe0Cca73cD949F1077C82c093',
      'marketCount': 1,
      'feeBps': 200,
      'maxFeeBps': 500,
    };
Map<String, dynamic> market() => {
      'id': 0,
      'question': 'E2E: will PULS settle on mainnet?',
      'deadline': 1797094480,
      'resolved': true,
      'outcome': true,
      'claimsClosed': true,
      'poolYes': 1.0,
      'poolNo': 2.0,
      'poolTotal': 3.0,
      'multiplierYes': 2.96,
      'multiplierNo': 1.49,
      'multiplierSource': 'chain',
      'feeBps': 200,
      'feeAmount': 0.04,
      'eligibleClaims': 1,
      'processedClaims': 1,
      'oneSided': false,
    };

void main() {
  test('pins new testnet factory and rejects arbitrary approval spender', () {
    final session =
        PariSession.fromApi(status(), factory(), const PariConfig());
    expect(session.chainId, 5042002);
    expect(session.factoryAddress, PariConfig.testnetFactory);
    expect(
        session.factoryAddress, '0xa7d3cdf467d1593206458a3cec725a3368312bee');
    final evil = factory()
      ..['factory'] = '0x1111111111111111111111111111111111111111';
    expect(() => PariSession.fromApi(status(), evil, const PariConfig()),
        throwsFormatException);
    expect(
        () => PariSession.fromApi(
            status(), factory()..['chainId'] = 5042, const PariConfig()),
        throwsFormatException);
    expect(() => const PariConfig(chainId: 5042).trustedFactory,
        throwsFormatException);
  });

  test('uses backend multiplier as supplied without reconstructing a price',
      () {
    final parsed = PariMarket.fromJson(market());
    expect(parsed.multiplierYes, '2.96');
    expect(parsed.multiplierNo, '1.49');
    expect(parsed.multiplierSource, 'chain');
    expect(parsed.poolTotal, '3.0');
    expect(parsed.deadlineUnix, 1797094480);
    expect(parsed.canBetAt(DateTime.utc(2026)), isFalse);
  });

  test('unresolved API null outcome is valid and deadline is exclusive', () {
    final parsed = PariMarket.fromJson(market()
      ..['resolved'] = false
      ..['outcome'] = null);
    expect(parsed.resolved, isFalse);
    expect(
        parsed.canBetAt(parsed.deadline.subtract(const Duration(seconds: 1))),
        isTrue);
    expect(parsed.canBetAt(parsed.deadline), isFalse);
    expect(() => PariMarket.fromJson(market()..['outcome'] = null),
        throwsFormatException);
  });

  test(
      'amount and market ID preserve uint256 precision and reject unsafe inputs',
      () {
    expect(pariUsdcUnits('123456789012345678901234.123456'),
        '123456789012345678901234123456');
    expect(pariUsdcUnits('0.000001'), '1');
    for (final amount in ['0', '-1', '1e6', '1.0000001', '01', ' 1']) {
      expect(() => pariUsdcUnits(amount), throwsFormatException);
    }
    expect(pariMarketId('9007199254740993'), '9007199254740993');
    expect(() => pariMarketId((BigInt.one << 256).toString()),
        throwsFormatException);
  });

  test('zero preview does not invent claim or position state', () {
    final parsed = PariPreview.fromJson({
      'marketId': 0,
      'user': factory()['treasury'],
      'onChain': 0.0,
    });
    expect(parsed.onChain, '0.0');
    expect(parsed.claimed, isNull);
    expect(parsed.canClaim, isFalse);
    expect(parsed.stakeYes, isNull);
    final enriched = PariPreview.fromJson({
      'marketId': 0,
      'user': factory()['treasury'],
      'onChain': '2.96',
      'claimed': false,
      'canClaim': true,
      'stakeYes': '1',
      'stakeNo': '0',
    });
    expect(enriched.claimed, isFalse);
    expect(enriched.canClaim, isTrue);
    expect(enriched.stakeYes, '1');
    final exact = PariPreview.fromJson({
      'marketId': 0,
      'user': factory()['treasury'],
      'previewClaimMicro': '2960000',
      'stakesYesMicro': '1000000',
      'stakesNoMicro': '0',
    });
    expect(exact.onChain, '2.960000');
    expect(exact.stakeYes, '1.000000');
    expect(exact.stakeNo, '0.000000');
  });

  test('one-sided absent multipliers stay unavailable and bps remain exact',
      () {
    final oneSided = market()
      ..['oneSided'] = true
      ..['multiplierYes'] = null
      ..['multiplierNo'] = null;
    expect(PariMarket.fromJson(oneSided).multiplierYes, '0');
    final bps = market()
      ..['multiplierYesBps'] = '29600'
      ..['multiplierNoBps'] = 14900;
    expect(PariMarket.fromJson(bps).multiplierYes, '2.96');
    expect(PariMarket.fromJson(bps).multiplierNo, '1.49');
    expect(() => PariMarket.fromJson(market()..['multiplierNo'] = null),
        throwsFormatException);
  });

  test('client reads only pari endpoints and binds detail/preview identities',
      () async {
    final requested = <String>[];
    final client = PariApiClient(client: MockClient((request) async {
      requested.add(request.url.path);
      final data = switch (request.url.path) {
        '/api/pari/status' => status(),
        '/api/pari/factory' => factory(),
        '/api/pari/markets' => {
            'ok': true,
            'total': 1,
            'count': 1,
            'items': [market()]
          },
        '/api/pari/markets/0' => {'ok': true, 'market': market()},
        '/api/pari/preview/0' => {
            'ok': true,
            'marketId': 0,
            'user': request.url.queryParameters['user'],
            'onChain': 0.0
          },
        _ => throw StateError('Unexpected endpoint'),
      };
      return http.Response(jsonEncode(data), 200);
    }));
    expect((await client.session()).isTestnet, isTrue);
    expect((await client.listMarkets()).items.single.id, '0');
    expect((await client.market('0')).question, startsWith('E2E:'));
    expect(
        (await client.preview('0', user: factory()['treasury'] as String))
            .claimed,
        isNull);
    expect(requested.every((path) => path.startsWith('/api/pari/')), isTrue);
    client.dispose();
  });

  test('public list excludes smoke records with deployment-bound ID zero',
      () async {
    Future<List<String>> ids(PariConfig config) async {
      final mock = MockClient((request) async => http.Response(
          jsonEncode(request.url.path.endsWith('/status')
              ? (status()
                ..['chainId'] = config.chainId
                ..['factory'] = config.trustedFactory)
              : request.url.path.endsWith('/factory')
                  ? (factory()
                    ..['chainId'] = config.chainId
                    ..['factory'] = config.trustedFactory)
                  : {
                      'ok': true,
                      'total': 3,
                      'items': [
                        market(),
                        market()..['id'] = 1,
                        market()
                          ..['id'] = 2
                          ..['question'] = 'internal smoke test only',
                      ],
                    }),
          200));
      final client = PariApiClient(client: mock, config: config);
      await client.session();
      final page = await client.listMarkets();
      expect(page.total, 3); // API offsets still include internal entries.
      client.dispose();
      return page.items.map((market) => market.id).toList();
    }

    expect(await ids(const PariConfig()), ['0', '1']);
    expect(
        await ids(const PariConfig(
            chainId: 5042, factoryAddress: PariConfig.mainnetFactory)),
        ['1']);
    expect(
        await ids(const PariConfig(
            chainId: 5042,
            factoryAddress: '0x1111111111111111111111111111111111111111')),
        ['0', '1']);
  });
}
