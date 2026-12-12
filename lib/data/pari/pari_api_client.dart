import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../core/config.dart' show backendUrl;
import 'pari_config.dart';
import 'pari_models.dart';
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

  Future<Map<String, dynamic>> _get(String path,
      [Map<String, String>? query]) async {
    final uri =
        Uri.parse('$_baseUrl/api/pari/$path').replace(queryParameters: query);
    final response = await _client.get(uri, headers: {
      'Accept': 'application/json'
    }).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw Exception('Pari API unavailable (${response.statusCode}).');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> || decoded['ok'] != true) {
      throw const FormatException('Invalid pari API response.');
    }
    return decoded;
  }

  Future<PariSession> session() async {
    final replies = await Future.wait([_get('status'), _get('factory')]);
    return PariSession.fromApi(replies[0], replies[1], config);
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
