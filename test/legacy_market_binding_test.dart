import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:puls/features/wallet/legacy_market_binding.dart';

const ownedMarket = '0x1111111111111111111111111111111111111111';
const injectedMarket = '0x2222222222222222222222222222222222222222';

String word(BigInt value) => value.toRadixString(16).padLeft(64, '0');
String addressArray(List<String> addresses) =>
    '0x${word(BigInt.from(32))}${word(BigInt.from(addresses.length))}'
    '${addresses.map((address) => address.substring(2).padLeft(64, '0')).join()}';

MockClient rpcClient({
  String chain = '0x4cef52',
  String? markets,
  List<Map<String, dynamic>>? calls,
}) =>
    MockClient((request) async {
      final call = jsonDecode(request.body) as Map<String, dynamic>;
      calls?.add(call);
      expect(request.url.toString(), legacyMarketRpc);
      return http.Response(
        jsonEncode({
          'jsonrpc': '2.0',
          'id': call['id'],
          'result': call['method'] == 'eth_chainId'
              ? chain
              : markets ?? addressArray([ownedMarket]),
        }),
        200,
      );
    });

void main() {
  test('accepts a factory member and queries the pinned factory and chain',
      () async {
    final calls = <Map<String, dynamic>>[];
    await verifyLegacyMarketAddress(ownedMarket,
        client: rpcClient(calls: calls));
    expect(calls.map((call) => call['method']), ['eth_chainId', 'eth_call']);
    expect((calls.last['params'] as List).first, {
      'to': legacyMarketFactory,
      'data': '0x375a7cba',
    });
    expect(
        calls.any((call) => call['method'].toString().startsWith('eth_send')),
        isFalse);
  });

  test('rejects an API-injected spender even when it is a valid EVM address',
      () async {
    await expectLater(
      verifyLegacyMarketAddress(injectedMarket, client: rpcClient()),
      throwsStateError,
    );
  });

  test('rejects mainnet and stops before querying any market', () async {
    final calls = <Map<String, dynamic>>[];
    await expectLater(
      verifyLegacyMarketAddress(ownedMarket,
          client: rpcClient(chain: '0x13b2', calls: calls)),
      throwsStateError,
    );
    expect(calls, hasLength(1));
  });

  test('rejects numeric pari-mutuel IDs and zero address without RPC requests',
      () async {
    final calls = <Map<String, dynamic>>[];
    for (final candidate in [
      '0',
      '37',
      '',
      '0x0000000000000000000000000000000000000000'
    ]) {
      await expectLater(
        verifyLegacyMarketAddress(candidate, client: rpcClient(calls: calls)),
        throwsFormatException,
      );
    }
    expect(calls, isEmpty);
  });

  test(
      'fails closed on malformed ABI, empty factory, RPC failures, and stale IDs',
      () async {
    for (final result in [
      '0x',
      '0xdeadbeef',
      addressArray([]),
      '0x${word(BigInt.from(64))}${word(BigInt.one)}${ownedMarket.substring(2).padLeft(64, '0')}'
    ]) {
      await expectLater(
        verifyLegacyMarketAddress(ownedMarket,
            client: rpcClient(markets: result)),
        throwsStateError,
      );
    }
    for (final body in [
      {
        'jsonrpc': '2.0',
        'id': 1,
        'error': {'code': -32000}
      },
      {'jsonrpc': '2.0', 'id': 99, 'result': '0x4cef52'},
    ]) {
      await expectLater(
        verifyLegacyMarketAddress(
          ownedMarket,
          client: MockClient((_) async => http.Response(jsonEncode(body), 200)),
        ),
        throwsStateError,
      );
    }
  });
}
