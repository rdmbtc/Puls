import 'dart:convert';

import 'package:http/http.dart' as http;

import 'pari_config.dart';

/// Read the selected deployment when the API serves a different Arc chain.
/// Values are contract quotes and integer token units, never reconstructed odds.
class PariRpcReader {
  PariRpcReader(this.client, this.config);
  final http.Client client;
  final PariConfig config;

  Future<String> _rpc(String method, List<Object> params) async {
    final response = await client
        .post(Uri.parse(config.rpcUrl),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'jsonrpc': '2.0',
              'id': 1,
              'method': method,
              'params': params,
            }))
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw StateError('${config.networkLabel} is temporarily unavailable.');
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (data['error'] != null || data['result'] is! String) {
      throw StateError('${config.networkLabel} could not read this market.');
    }
    return data['result'] as String;
  }

  Future<String> _call(String selector, [List<String> args = const []]) =>
      _rpc('eth_call', [
        {'to': config.trustedFactory, 'data': '$selector${args.join()}'},
        'latest',
      ]);

  static String _word(BigInt value) => value.toRadixString(16).padLeft(64, '0');
  static BigInt _uint(String hex, [int word = 0]) {
    if (!RegExp(r'^0x[0-9a-fA-F]+$').hasMatch(hex)) {
      throw const FormatException('Invalid contract response.');
    }
    final clean = hex.substring(2);
    if (clean.length % 64 != 0 || clean.length < (word + 1) * 64) {
      throw const FormatException('Incomplete contract response.');
    }
    return BigInt.parse(clean.substring(word * 64, (word + 1) * 64), radix: 16);
  }

  static String _address(String hex) {
    final value = _uint(hex);
    if (value >= (BigInt.one << 160)) {
      throw const FormatException('Invalid contract address.');
    }
    return '0x${value.toRadixString(16).padLeft(40, '0')}';
  }

  static bool _bool(BigInt value) {
    if (value != BigInt.zero && value != BigInt.one) {
      throw const FormatException('Invalid contract boolean.');
    }
    return value == BigInt.one;
  }

  static String _usdc(BigInt value) {
    final text = value.toString().padLeft(7, '0');
    return '${text.substring(0, text.length - 6)}.${text.substring(text.length - 6)}';
  }

  Future<void> _verify() async {
    final chain = await _rpc('eth_chainId', []);
    if (int.parse(chain.substring(2), radix: 16) != config.chainId) {
      throw const FormatException(
          'Arc RPC chain does not match selected network.');
    }
    final token = _address(await _call('0x3e413bee'));
    if (token.toLowerCase() != PariConfig.usdc) {
      throw const FormatException('Selected factory does not use Arc USDC.');
    }
  }

  Future<Map<String, dynamic>> factory() async {
    await _verify();
    final values = await Future.wait([
      _call('0xec979082'),
      _call('0x61d027b3'),
      _call('0x04f3bcec'),
      _call('0x24a9d853'),
      _call('0xbc063e1a'),
    ]);
    return {
      'ok': true,
      'enabled': true,
      'mode': 'pari-mutuel',
      'factory': config.trustedFactory,
      'chainId': config.chainId,
      'usdc': PariConfig.usdc,
      'marketCount': _uint(values[0]).toInt(),
      'treasury': _address(values[1]),
      'resolver': _address(values[2]),
      'feeBps': _uint(values[3]).toInt(),
      'maxFeeBps': _uint(values[4]).toInt(),
    };
  }

  Future<Map<String, dynamic>> market(String id) async {
    await _verify();
    return _readMarket(id);
  }

  Future<Map<String, dynamic>> _readMarket(String id) async {
    final arg = _word(BigInt.parse(id));
    final raw = await _call('0xeb44fdd3', [arg]);
    // getMarket returns one dynamic tuple: offset, then its 13-field head.
    final offset = _uint(raw);
    if (offset != BigInt.from(32)) {
      throw const FormatException('Invalid market tuple offset.');
    }
    const base = 1;
    BigInt field(int index) => _uint(raw, base + index);
    final relativeQuestionOffset = field(0);
    if (relativeQuestionOffset < BigInt.from(13 * 32) ||
        relativeQuestionOffset % BigInt.from(32) != BigInt.zero ||
        relativeQuestionOffset > BigInt.from(raw.length ~/ 2)) {
      throw const FormatException('Invalid market question offset.');
    }
    final questionOffset = relativeQuestionOffset.toInt() ~/ 32 + base;
    final length = _uint(raw, questionOffset).toInt();
    final clean = raw.substring(2);
    final start = (questionOffset + 1) * 64;
    if (length > 16384 || start + length * 2 > clean.length) {
      throw const FormatException('Invalid market question response.');
    }
    final question = utf8.decode(List.generate(
        length,
        (i) => int.parse(clean.substring(start + i * 2, start + i * 2 + 2),
            radix: 16)));
    final quotes = await Future.wait([
      _call('0xfd106b12', [arg, _word(BigInt.one)]),
      _call('0xfd106b12', [arg, _word(BigInt.zero)]),
    ]);
    final yes = field(6), no = field(7);
    return {
      'id': id,
      'question': question,
      'deadline': field(1).toInt(),
      'feeBps': field(2).toInt(),
      'resolved': _bool(field(3)),
      'outcome': _bool(field(4)),
      'claimsClosed': _bool(field(5)),
      'poolYes': _usdc(yes),
      'poolNo': _usdc(no),
      'poolTotal': _usdc(yes + no),
      'totalClaimed': _usdc(field(8)),
      'eligibleClaims': field(9).toString(),
      'processedClaims': field(10).toString(),
      'feeAmount': _usdc(field(11)),
      'oneSided': yes == BigInt.zero || no == BigInt.zero,
      'multiplierYesBps': _uint(quotes[0]).toString(),
      'multiplierNoBps': _uint(quotes[1]).toString(),
      'multiplierSource': 'chain',
    };
  }

  Future<Map<String, dynamic>> get(
      String path, Map<String, String> query) async {
    if (path == 'status' || path == 'factory') return factory();
    await _verify();
    if (path == 'markets') {
      final total = _uint(await _call('0xec979082')).toInt();
      final offset = int.parse(query['offset'] ?? '0');
      final limit = int.parse(query['limit'] ?? '20');
      final items = <Map<String, dynamic>>[];
      for (var start = offset;
          start < total && start < offset + limit;
          start += 6) {
        final end =
            [start + 6, total, offset + limit].reduce((a, b) => a < b ? a : b);
        items.addAll(await Future.wait([
          for (var i = start; i < end; i++) _readMarket('$i'),
        ]));
      }
      return {'ok': true, 'total': total, 'items': items};
    }
    if (path.startsWith('markets/')) {
      return {'ok': true, 'market': await _readMarket(path.substring(8))};
    }
    if (path.startsWith('preview/')) {
      final id = path.substring(8), user = query['user']!;
      final args = [
        _word(BigInt.parse(id)),
        user.substring(2).padLeft(64, '0')
      ];
      final values = await Future.wait([
        _call('0xb8ae007d', args),
        _call('0x120aa877', args),
        _call('0xa97ad1bc', args),
        _call('0x8a2ac255', args),
      ]);
      final amount = _uint(values[0]);
      final claimed = _bool(_uint(values[1]));
      return {
        'ok': true,
        'marketId': id,
        'user': user,
        'onChain': _usdc(amount),
        'previewClaimMicro': amount.toString(),
        'claimed': claimed,
        'canClaim': !claimed && amount > BigInt.zero,
        'stakesYesMicro': _uint(values[2]).toString(),
        'stakesNoMicro': _uint(values[3]).toString(),
      };
    }
    throw ArgumentError('Unsupported pari read.');
  }
}
