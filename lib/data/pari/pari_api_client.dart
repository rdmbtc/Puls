import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../core/config.dart' show backendUrl;
import '../../core/network/arc_network.dart';
import 'pari_config.dart';
import 'pari_models.dart';
import 'pari_rpc_reader.dart';
export 'pari_config.dart';
export 'pari_models.dart';

class PariApiClient {
  PariApiClient(
      {http.Client? client, String? baseUrl, this.config = const PariConfig()})
      : _client = client ?? http.Client(),
        _baseUrl = baseUrl ?? backendUrl;
  final http.Client _client;
  final String _baseUrl;
  final PariConfig config;
  bool _useRpc = false;
  bool _deploymentVerified = false;

  bool _deploymentMismatch(Map<String, dynamic> reply) {
    final network = config.isTestnet ? ArcNetwork.testnet : ArcNetwork.mainnet;
    return !network.matches(reply) ||
        ['factory', 'factoryAddress'].any((key) =>
            reply[key] != null &&
            reply[key].toString().toLowerCase() != config.trustedFactory);
  }

  Future<Map<String, dynamic>> _rpcFallback(
      String path, Map<String, String>? query) async {
    final reply = await PariRpcReader(_client, config).get(path, query ?? {});
    _useRpc = true;
    return reply;
  }

  Future<Map<String, dynamic>> _get(String path,
      [Map<String, String>? query]) async {
    if (_useRpc ||
        (!config.isTestnet &&
            !_deploymentVerified &&
            path != 'status' &&
            path != 'factory')) {
      return PariRpcReader(_client, config).get(path, query ?? {});
    }
    final uri = Uri.parse('$_baseUrl/api/pari/$path').replace(queryParameters: {
      ...?query,
      'chainId': '${config.chainId}',
      'factory': config.trustedFactory,
    });
    late http.Response response;
    try {
      response = await _client.get(uri, headers: {
        'Accept': 'application/json'
      }).timeout(const Duration(seconds: 20));
    } catch (_) {
      return _rpcFallback(path, query);
    }
    if (response.statusCode != 200) {
      return _rpcFallback(path, query);
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> || decoded['ok'] != true) {
      throw const FormatException('Invalid pari API response.');
    }
    final nested = decoded['market'];
    final items = decoded['items'];
    if (_deploymentMismatch(decoded) ||
        (nested is Map<String, dynamic> && _deploymentMismatch(nested)) ||
        (items is List &&
            items.whereType<Map<String, dynamic>>().any(_deploymentMismatch))) {
      return _rpcFallback(path, query);
    }
    return decoded;
  }

  Future<PariSession> session() async {
    // A fresh session retries the API, but must verify deployment again.
    _useRpc = false;
    _deploymentVerified = false;
    final replies = await Future.wait([_get('status'), _get('factory')]);
    if (replies.any((reply) =>
        reply['factory']?.toString().toLowerCase() != config.trustedFactory ||
        (reply['chainId'] != null &&
            '${reply['chainId']}' != '${config.chainId}'))) {
      _useRpc = true;
      final factory = await PariRpcReader(_client, config).factory();
      return PariSession.fromApi(factory, factory, config);
    }
    final session = PariSession.fromApi(replies[0], replies[1], config);
    // Both identity replies must carry the chain before trusting unlabelled
    // Mainnet catalog responses. Older Testnet APIs may omit that field.
    _deploymentVerified = replies.every((r) => r['chainId'] != null);
    return session;
  }

  Future<PariMarketPage> listMarkets({int limit = 20, int offset = 0}) async {
    if (limit < 1 || limit > 100 || offset < 0) {
      throw ArgumentError('Invalid pari pagination.');
    }
    final page = PariMarketPage.fromJson(
        await _get('markets', {'limit': '$limit', 'offset': '$offset'}));
    return PariMarketPage(
      // Keep the API's total for its offset pagination. Excluding an internal
      // entry must not skip the next public entry on a subsequent page.
      total: page.total,
      items: page.items.where((market) =>
          !market.question.toUpperCase().contains('INTERNAL SMOKE TEST ONLY') &&
          !(market.id == '0' &&
              config.chainId == 5042 &&
              config.trustedFactory == PariConfig.mainnetFactory)),
    );
  }

  Future<PariMarket> market(String marketId) async {
    final id = pariMarketId(marketId);
    final reply = await _get('markets/$id');
    final market =
        PariMarket.fromJson(Map<String, dynamic>.from(reply['market'] as Map));
    if (market.id != id) {
      throw const FormatException('Pari API returned another market.');
    }
    return market;
  }

  Future<PariPreview> preview(String marketId, {required String user}) async {
    final id = pariMarketId(marketId);
    if (!PariConfig.isEvmAddress(user) ||
        user.toLowerCase() == PariConfig.zeroAddress) {
      throw const FormatException('Invalid wallet address.');
    }
    final result =
        PariPreview.fromJson(await _get('preview/$id', {'user': user}));
    if (result.marketId != id ||
        result.user.toLowerCase() != user.toLowerCase()) {
      throw const FormatException('Pari preview identity mismatch.');
    }
    return result;
  }

  void dispose() => _client.close();
}
