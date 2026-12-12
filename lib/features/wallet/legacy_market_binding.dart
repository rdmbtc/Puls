import 'dart:convert';

import 'package:http/http.dart' as http;

/// The existing address-based wallet API belongs exclusively to this testnet
/// factory. Mainnet pari-mutuel markets use (chain, factory, uint256 marketId)
/// and cannot be passed to buyYes/sellYes/claim() through the legacy bridge.
const legacyMarketChainId = 5042002;
const legacyMarketFactory = '0x92c2fd35c0f1a501993be8e0fdae7caa34a8b80b';
const legacyMarketRpc = 'https://rpc.testnet.arc.io';

/// Reject API-supplied spenders unless the trusted factory actually created
/// them. This check runs before the bridge can request a USDC approval or a
/// transaction. The JS signer separately checks the wallet's active chain.
Future<void> verifyLegacyMarketAddress(
  String contractAddress, {
  http.Client? client,
}) async {
  final address = contractAddress.toLowerCase();
  if (!RegExp(r'^0x[0-9a-f]{40}$').hasMatch(address) ||
      address == '0x0000000000000000000000000000000000000000') {
    throw const FormatException('Invalid testnet market address.');
  }

  final rpc = client ?? http.Client();
  try {
    final chain = await _call(rpc, 'eth_chainId', const [], 1);
    if (chain is! String ||
        BigInt.tryParse(chain) != BigInt.from(legacyMarketChainId)) {
      throw StateError('Market verification RPC is on the wrong chain.');
    }
    final encoded = await _call(
        rpc,
        'eth_call',
        [
          {
            'to': legacyMarketFactory,
            'data': '0x375a7cba', // allMarkets()
          },
          'latest',
        ],
        2);
    if (encoded is! String || !_containsMarket(encoded, address)) {
      throw StateError('Market does not belong to the PULS testnet factory.');
    }
  } finally {
    if (client == null) rpc.close();
  }
}

Future<Object?> _call(
    http.Client client, String method, List<Object> params, int id) async {
  final response = await client
      .post(
        Uri.parse(legacyMarketRpc),
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode(
            {'jsonrpc': '2.0', 'id': id, 'method': method, 'params': params}),
      )
      .timeout(const Duration(seconds: 15));
  if (response.statusCode != 200) {
    throw StateError('Cannot verify market ownership. Try again later.');
  }
  final body = jsonDecode(response.body);
  if (body is! Map<String, dynamic> ||
      body['id'] != id ||
      body.containsKey('error') ||
      !body.containsKey('result')) {
    throw StateError('Cannot verify market ownership. Try again later.');
  }
  return body['result'];
}

bool _containsMarket(String encoded, String address) {
  if (!RegExp(r'^0x[0-9a-fA-F]+$').hasMatch(encoded)) return false;
  final data = encoded.substring(2).toLowerCase();
  // ABI address[] = offset (32), length, then one padded word per address.
  if (data.length < 128 || data.length % 64 != 0) return false;
  if (BigInt.parse(data.substring(0, 64), radix: 16) != BigInt.from(32)) {
    return false;
  }
  final length = BigInt.parse(data.substring(64, 128), radix: 16);
  if (length != BigInt.from((data.length - 128) ~/ 64)) return false;
  final target = address.substring(2).padLeft(64, '0');
  var found = false;
  for (var offset = 128; offset < data.length; offset += 64) {
    final word = data.substring(offset, offset + 64);
    if (!word.startsWith('000000000000000000000000')) return false;
    if (word == target) found = true;
  }
  return found;
}
