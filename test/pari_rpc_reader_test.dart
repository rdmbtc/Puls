import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:puls/data/pari/pari_api_client.dart';
import 'package:puls/data/pari/pari_rpc_reader.dart';

import 'pari_api_test.dart' as fixtures;

const mainnet =
    PariConfig(chainId: 5042, factoryAddress: PariConfig.mainnetFactory);
const user = '0x2222222222222222222222222222222222222222';
String word(Object value) =>
    BigInt.parse(value.toString()).toRadixString(16).padLeft(64, '0');
String uint(Object value) => '0x${word(value)}';

// Encoded independently with ethers AbiCoder against PulsMarket.Market's ABI.
final fixture =
    jsonDecode(File('test/fixtures/pari_rpc_market.json').readAsStringSync())
        as Map<String, dynamic>;

class RpcHarness {
  RpcHarness(
      {this.chain = 5042,
      this.marketRaw,
      this.token = PariConfig.usdc,
      this.apiReply,
      this.apiUnavailable = false});
  final int chain;
  final String? marketRaw;
  final String token;
  final bool apiUnavailable;
  final Map<String, dynamic> Function(http.Request request)? apiReply;
  final requests = <http.Request>[];
  late final client = MockClient((request) async {
    requests.add(request);
    if (request.method == 'GET') {
      if (apiUnavailable) return http.Response('unavailable', 503);
      final reply = apiReply?.call(request) ??
          switch (request.url.path) {
            '/api/pari/status' => fixtures.status(),
            '/api/pari/factory' => fixtures.factory(),
            _ => throw StateError('Unexpected API read'),
          };
      return http.Response(jsonEncode(reply), 200);
    }
    final rpc = jsonDecode(request.body) as Map;
    if (rpc['method'] == 'eth_chainId') {
      return http.Response(
          jsonEncode({'result': '0x${chain.toRadixString(16)}'}), 200);
    }
    expect(rpc['method'], 'eth_call');
    final call = (rpc['params'] as List).first as Map;
    expect(call['to'], PariConfig.mainnetFactory);
    final data = call['data'] as String;
    final result = switch (data.substring(0, 10)) {
      '0x3e413bee' => '0x${token.substring(2).padLeft(64, '0')}',
      '0xec979082' => uint(1),
      '0x61d027b3' || '0x04f3bcec' => '0x${user.substring(2).padLeft(64, '0')}',
      '0x24a9d853' => uint(200),
      '0xbc063e1a' => uint(500),
      '0xeb44fdd3' => marketRaw ?? fixture['market'] as String,
      '0xfd106b12' => uint(data.endsWith(word(1)) ? 29600 : 14900),
      '0xb8ae007d' => uint(2960001),
      '0x120aa877' => uint(0),
      '0xa97ad1bc' => uint('9007199254740993000001'),
      '0x8a2ac255' => uint(0),
      _ => throw StateError('Unexpected selector $data'),
    };
    return http.Response(jsonEncode({'result': result}), 200);
  });
}

void main() {
  test(
      'API deployment mismatch switches session and following reads to selected RPC',
      () async {
    final h = RpcHarness();
    final api = PariApiClient(client: h.client, config: mainnet);
    final session = await api.session();
    expect(session.chainId, 5042);
    expect(session.factoryAddress, PariConfig.mainnetFactory);
    final page = await api.listMarkets();
    expect(page.total, 1);
    expect(page.items, isEmpty); // Mainnet #0 is the internal smoke record.
    final rpcRequests = h.requests.where((r) => r.method == 'POST');
    expect(rpcRequests, isNotEmpty);
    expect(
        rpcRequests.every((r) => r.url.toString() == mainnet.rpcUrl), isTrue);
    expect(
        h.requests.where((r) => r.method == 'GET').every((r) =>
            r.url.queryParameters['chainId'] == '5042' &&
            r.url.queryParameters['factory'] == PariConfig.mainnetFactory),
        isTrue);
    api.dispose();
  });

  test(
      'unavailable API falls back to a verified factory without changing chain',
      () async {
    final h = RpcHarness(apiUnavailable: true);
    final api = PariApiClient(client: h.client, config: mainnet);
    expect((await api.session()).chainId, 5042);
    api.dispose();
  });

  test(
      'market response explicitly belonging to another chain is never displayed',
      () async {
    final h = RpcHarness(
        apiReply: (request) => switch (request.url.path) {
              '/api/pari/status' => fixtures.status()
                ..['chainId'] = 5042
                ..['factory'] = PariConfig.mainnetFactory,
              '/api/pari/factory' => fixtures.factory()
                ..['chainId'] = 5042
                ..['factory'] = PariConfig.mainnetFactory,
              _ => {
                  'ok': true,
                  'chainId': 5042002,
                  'market': fixtures.market()
                },
            });
    final api = PariApiClient(client: h.client, config: mainnet);
    await api.session();
    final market = await api.market('7');
    expect(market.id, '7');
    expect(market.question, fixture['question']);
    expect(market.question, isNot(fixtures.market()['question']));
    api.dispose();
  });

  test('RPC rejects a different chain before sending contract calls', () async {
    final h = RpcHarness(chain: 5042002);
    await expectLater(PariRpcReader(h.client, mainnet).get('markets', {}),
        throwsFormatException);
    expect(h.requests, hasLength(1));
    h.client.close();
  });

  test(
      'failed session cannot leak unlabelled Testnet catalog into Mainnet reads',
      () async {
    final h = RpcHarness(
        apiReply: (request) => switch (request.url.path) {
              '/api/pari/status' => fixtures.status()
                ..['mode'] = 'unavailable'
                ..['chainId'] = 5042
                ..['factory'] = PariConfig.mainnetFactory,
              '/api/pari/factory' => fixtures.factory()
                ..['chainId'] = 5042
                ..['factory'] = PariConfig.mainnetFactory,
              _ => {
                  'ok': true,
                  'total': 1,
                  'items': [fixtures.market()]
                },
            });
    final api = PariApiClient(client: h.client, config: mainnet);
    await expectLater(api.session(), throwsFormatException);
    final page = await api.listMarkets();
    expect(page.total, 1);
    expect(page.items, isEmpty);
    expect((await api.market('7')).question, fixture['question']);
    expect((await api.preview('7', user: user)).stakeYes,
        '9007199254740993.000001');
    expect(
        h.requests.where((r) => r.method == 'GET').every((r) =>
            r.url.path.endsWith('/status') || r.url.path.endsWith('/factory')),
        isTrue);
    api.dispose();
  });

  test('RPC rejects unexpected collateral before listing markets', () async {
    final h = RpcHarness(token: user);
    await expectLater(PariRpcReader(h.client, mainnet).get('markets', {}),
        throwsFormatException);
    expect(h.requests, hasLength(2));
    h.client.close();
  });

  test('ABI decoder preserves UTF-8, exact micro USDC, and contract quotes',
      () async {
    final h = RpcHarness();
    final response =
        await PariRpcReader(h.client, mainnet).get('markets/7', {});
    final market =
        PariMarket.fromJson(response['market'] as Map<String, dynamic>);
    expect(market.id, '7');
    expect(market.question, fixture['question']);
    expect(market.poolYes, '123456789012345678.901234');
    expect(market.poolNo, '2.000001');
    expect(market.poolTotal, '123456789012345680.901235');
    expect((response['market'] as Map)['totalClaimed'], '0.000013');
    expect(market.multiplierYes, '2.96');
    expect(market.multiplierNo, '1.49');
    expect(market.claimsClosed, isFalse);
    expect(market.outcome, isTrue);
    h.client.close();
  });

  test(
      'preview binds the uint256 market ID and wallet to exact integer balances',
      () async {
    final h = RpcHarness();
    final response = await PariRpcReader(h.client, mainnet)
        .get('preview/9007199254740993', {'user': user});
    final preview = PariPreview.fromJson(response);
    expect(preview.marketId, '9007199254740993');
    expect(preview.user, user);
    expect(preview.onChain, '2.960001');
    expect(preview.stakeYes, '9007199254740993.000001');
    expect(preview.canClaim, isTrue);
    for (final request in h.requests.skip(2)) {
      final body = jsonDecode(request.body) as Map;
      final data = (body['params'] as List).first['data'] as String;
      expect(data.substring(10, 74), word('9007199254740993'));
      expect(data.substring(74), user.substring(2).padLeft(64, '0'));
    }
    h.client.close();
  });

  test('invalid tuple offsets, booleans, and truncated ABI words fail closed',
      () async {
    final raw = fixture['market'] as String;
    String replaceWord(int index, Object value) =>
        raw.replaceRange(2 + index * 64, 2 + (index + 1) * 64, word(value));
    for (final invalid in [
      replaceWord(0, 33),
      replaceWord(1, 417),
      replaceWord(4, 2),
      raw.substring(0, raw.length - 2),
      '0x',
    ]) {
      final h = RpcHarness(marketRaw: invalid);
      await expectLater(PariRpcReader(h.client, mainnet).get('markets/7', {}),
          throwsFormatException);
      h.client.close();
    }
  });
}
