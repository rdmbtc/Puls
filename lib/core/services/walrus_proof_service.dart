import 'dart:convert';
import 'package:http/http.dart' as http;

import '../config.dart';
import 'walrus_sha256_stub.dart'
    if (dart.library.js_interop) 'walrus_sha256_web.dart';

class WalrusProofRecord {
  const WalrusProofRecord({
    required this.marketId,
    required this.sha256Hash,
    required this.morseEntryId,
    required this.walrusBlobId,
    required this.proofType,
    this.anchorTxHash,
    this.betTxHash,
    this.suiTxDigest,
    this.agentId,
    this.side,
    this.amountUsdc,
    this.walrusViewUrl,
    this.suiNetwork,
    this.suiExplorerUrl,
    this.walrusNetwork,
    this.timestamp,
  });

  final String marketId;
  final String sha256Hash;
  final String morseEntryId;
  final String walrusBlobId;
  final int proofType; // 1 = AI_TRADE_RECEIPT, 2 = MARKET_RESOLUTION
  final String? anchorTxHash;
  final String? betTxHash;
  final String? suiTxDigest;
  final String? agentId;
  final String? side;
  final String? amountUsdc;
  final String? walrusViewUrl;
  final String? suiNetwork;
  final String? suiExplorerUrl;
  final String? walrusNetwork;
  final int? timestamp;

  String get proofTypeLabel =>
      proofType == 2 ? 'MARKET_RESOLUTION' : 'AI_TRADE_RECEIPT';

  String? get arcscanTxUrl {
    final tx = anchorTxHash ?? betTxHash;
    if (tx == null || tx.isEmpty) return null;
    return 'https://testnet.arcscan.app/tx/$tx';
  }

  String? get suiscanTxUrl {
    final tx = suiTxDigest;
    if (tx == null || tx.isEmpty) return null;
    final explicit = Uri.tryParse(suiExplorerUrl ?? '');
    if (explicit != null &&
        explicit.scheme == 'https' &&
        explicit.host == 'suiscan.xyz' &&
        explicit.pathSegments.length == 3 &&
        _network(explicit.pathSegments[0]) != null &&
        explicit.pathSegments[1] == 'tx' &&
        explicit.pathSegments[2] == tx &&
        (_network(suiNetwork) == null ||
            explicit.pathSegments[0] == _network(suiNetwork)) &&
        explicit.userInfo.isEmpty &&
        !explicit.hasPort &&
        !explicit.hasQuery &&
        !explicit.hasFragment) {
      return explicit.toString();
    }
    // Sui and Walrus are independent networks. A Walrus URL cannot establish
    // which Sui chain holds this publication, including historical entries.
    final network = _network(suiNetwork);
    return network == null ? null : 'https://suiscan.xyz/$network/tx/$tx';
  }

  static String? _network(Object? value) =>
      value == 'mainnet' || value == 'testnet' ? value as String : null;

  String? get storageNetwork {
    final uri = Uri.tryParse(walrusViewUrl ?? '');
    if (uri?.scheme == 'https') {
      final knownHost = switch (uri?.host) {
        'aggregator.walrus-mainnet.walrus.space' => 'mainnet',
        'aggregator.walrus-testnet.walrus.space' => 'testnet',
        _ => null,
      };
      if (knownHost != null) return knownHost;
    }
    return _network(walrusNetwork);
  }

  String get suiNetworkLabel {
    final explorer = suiscanTxUrl;
    final network = _network(suiNetwork) ??
        (explorer == null ? null : Uri.parse(explorer).pathSegments.first);
    return switch (network) {
      'mainnet' => 'Sui Mainnet',
      'testnet' => 'Sui Testnet',
      _ => 'Sui · network unspecified',
    };
  }

  String get walrusNetworkLabel => switch (storageNetwork) {
        'mainnet' => 'Walrus Mainnet',
        'testnet' => 'Walrus Testnet',
        _ => 'Walrus · network unspecified',
      };

  String get networkLabel =>
      'Arc Testnet · $suiNetworkLabel + $walrusNetworkLabel';

  String get walrusAggregatorUrl {
    final view = walrusViewUrl;
    if (view != null && view.isNotEmpty) return view;
    final network = storageNetwork ?? 'testnet';
    return 'https://aggregator.walrus-$network.walrus.space/v1/blobs/$walrusBlobId';
  }

  factory WalrusProofRecord.fromJson(Map<String, dynamic> json,
      {String marketId = ''}) {
    return WalrusProofRecord(
      marketId: (json['marketId'] ?? json['market_id'] ?? marketId).toString(),
      sha256Hash: (json['sha256Hash'] ?? json['sha256_hash'] ?? '').toString(),
      morseEntryId: (json['morseEntryId'] ??
              json['morse_entry_id'] ??
              json['entryId'] ??
              '')
          .toString(),
      walrusBlobId:
          (json['walrusBlobId'] ?? json['walrus_blob_id'] ?? '').toString(),
      proofType: int.tryParse(
              (json['proofType'] ?? json['proof_type'] ?? '1').toString()) ??
          1,
      anchorTxHash:
          (json['anchorTxHash'] ?? json['anchor_tx_hash'])?.toString(),
      betTxHash: (json['betTxHash'] ?? json['tx_hash'])?.toString(),
      suiTxDigest: (json['suiTxDigest'] ?? json['sui_tx_digest'])?.toString(),
      agentId: (json['agentId'] ?? json['agent_id'])?.toString(),
      side: json['side']?.toString(),
      amountUsdc: (json['amountUsdc'] ?? json['amount_usdc'])?.toString(),
      walrusViewUrl:
          (json['walrusViewUrl'] ?? json['walrus_view_url'])?.toString(),
      suiNetwork: _network(json['suiNetwork'] ?? json['sui_network']),
      suiExplorerUrl:
          (json['suiscanTxUrl'] ?? json['suiExplorerUrl'])?.toString(),
      walrusNetwork: _network(json['walrusNetwork'] ?? json['walrus_network']),
      timestamp: int.tryParse((json['timestamp'] ?? '').toString()),
    );
  }
}

class WalrusVerifyResult {
  const WalrusVerifyResult({
    required this.matched,
    required this.computedSha256,
    required this.expectedSha256,
    required this.sourceUrl,
    required this.usedProxyFallback,
    required this.rawText,
    this.error,
  });

  final bool matched;
  final String computedSha256;
  final String expectedSha256;
  final String sourceUrl;
  final bool usedProxyFallback;
  final String rawText;
  final String? error;

  String get prettyJson {
    try {
      final decoded = jsonDecode(rawText);
      return const JsonEncoder.withIndent('  ').convert(decoded);
    } catch (_) {
      return rawText;
    }
  }
}

class WalrusProofService {
  static final Map<String, List<WalrusProofRecord>> _cache = {};
  static final Map<String, Future<List<WalrusProofRecord>>> _inflight = {};

  /// Fetch anchored Walrus proofs for a market from `/api/proofs/:marketId`.
  static Future<List<WalrusProofRecord>> fetchMarketProofs(
    String marketId, {
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _cache.containsKey(marketId)) {
      return _cache[marketId]!;
    }
    if (_inflight.containsKey(marketId)) {
      return _inflight[marketId]!;
    }

    final future = () async {
      try {
        final uri = Uri.parse('$backendUrl/api/proofs/$marketId');
        final res = await http.get(uri).timeout(const Duration(seconds: 6));
        if (res.statusCode != 200) return <WalrusProofRecord>[];
        final body = jsonDecode(res.body);
        final list = (body is Map ? body['proofs'] : null) as List? ?? const [];
        final parsed = list
            .whereType<Map>()
            .map((m) => WalrusProofRecord.fromJson(
                  Map<String, dynamic>.from(m),
                  marketId: marketId,
                ))
            .where((p) => p.walrusBlobId.isNotEmpty)
            .toList();
        _cache[marketId] = parsed;
        return parsed;
      } catch (_) {
        return <WalrusProofRecord>[];
      } finally {
        _inflight.remove(marketId);
      }
    }();

    _inflight[marketId] = future;
    return future;
  }

  /// Fetch recent anchored Walrus proofs across all markets from `/api/proofs/recent`.
  static Future<Map<String, dynamic>> fetchRecentProofs() async {
    try {
      final uri = Uri.parse('$backendUrl/api/proofs/recent');
      final res = await http.get(uri).timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return const {};
      final body = jsonDecode(res.body);
      if (body is! Map) return const {};
      final rawList = (body['proofs'] as List?) ?? const [];
      final proofs = rawList
          .whereType<Map>()
          .map((m) => WalrusProofRecord.fromJson(Map<String, dynamic>.from(m)))
          .where((p) => p.walrusBlobId.isNotEmpty)
          .toList();
      return {
        'totalProofs': int.tryParse((body['totalProofs'] ?? '0').toString()) ??
            proofs.length,
        'registryAddress': body['registryAddress']?.toString(),
        'explorerUrl': body['explorerUrl']?.toString(),
        'proofs': proofs,
      };
    } catch (_) {
      return const {};
    }
  }

  /// Seed local cache after a 1-click demo bet so badges update immediately.
  static void cacheProof(WalrusProofRecord record) {
    final existing = _cache[record.marketId] ?? [];
    _cache[record.marketId] = [record, ...existing];
  }

  /// Download raw bytes from Walrus (with `/api/walrus/blob/:blobId` fallback)
  /// and compute SHA-256 via `crypto.subtle.digest` in the browser.
  static Future<WalrusVerifyResult> verifyProof({
    required String blobId,
    required String expectedSha256,
    String? walrusViewUrl,
  }) async {
    final result = await verifyWalrusProofInBrowser(
      blobId: blobId,
      expectedSha256: expectedSha256,
      backendUrl: backendUrl,
      walrusViewUrl: walrusViewUrl,
    );

    if (result['error'] != null) {
      return WalrusVerifyResult(
        matched: false,
        computedSha256: '',
        expectedSha256: expectedSha256,
        sourceUrl: (result['sourceUrl'] ?? '').toString(),
        usedProxyFallback: result['usedProxyFallback'] == true,
        rawText: '',
        error: result['error'].toString(),
      );
    }

    return WalrusVerifyResult(
      matched: result['matched'] == true,
      computedSha256: (result['computedSha256'] ?? '').toString(),
      expectedSha256: (result['expectedSha256'] ?? expectedSha256).toString(),
      sourceUrl: (result['sourceUrl'] ?? '').toString(),
      usedProxyFallback: result['usedProxyFallback'] == true,
      rawText: (result['rawText'] ?? '').toString(),
    );
  }

  /// Trigger 1-click autonomous AI agent bet + Walrus proof + Arc anchor.
  static Future<Map<String, dynamic>> runDemoAgentBet({
    String? marketId,
    String? marketAddress,
    String side = 'YES',
    String amountUsdc = '1.00',
  }) async {
    final uri = Uri.parse('$backendUrl/api/demo/run-agent-bet');
    final res = await http
        .post(
          uri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            if (marketId != null) 'marketId': marketId,
            if (marketAddress != null) 'marketAddress': marketAddress,
            'side': side,
            'amountUsdc': amountUsdc,
          }),
        )
        .timeout(const Duration(seconds: 90));

    final decoded = jsonDecode(res.body);
    if (res.statusCode != 200) {
      final err = (decoded is Map ? decoded['error'] : null) ??
          'Demo agent bet failed (HTTP ${res.statusCode})';
      throw Exception(err.toString());
    }
    return Map<String, dynamic>.from(decoded as Map);
  }

  /// Buy an AI agent's live insight/alpha proof via Arc + Walrus (Morse CLI).
  static Future<Map<String, dynamic>> buyAgentInsightViaWalrus(
    String agentKey, {
    String amountUsdc = '0.05',
  }) async {
    final uri = Uri.parse('$backendUrl/api/agents/$agentKey/walrus-buy');
    final res = await http
        .post(
          uri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'amountUsdc': amountUsdc}),
        )
        .timeout(const Duration(seconds: 90));

    final decoded = jsonDecode(res.body);
    if (res.statusCode != 200) {
      final err = (decoded is Map ? decoded['error'] : null) ??
          'Walrus insight purchase failed (HTTP ${res.statusCode})';
      throw Exception(err.toString());
    }
    return Map<String, dynamic>.from(decoded as Map);
  }
}
