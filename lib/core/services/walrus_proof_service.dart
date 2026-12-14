import 'dart:convert';
import 'package:http/http.dart' as http;

import '../config.dart';
import '../network/arc_network.dart';
import '../../data/pari/pari_config.dart';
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
    this.arcChainId,
    this.registryAddress,
    this.question,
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
  final int? arcChainId;
  final String? registryAddress;
  final String? question;
  final int? timestamp;

  bool get hasArcAnchor => anchorTxHash?.trim().isNotEmpty == true;

  String get arcNetworkLabel => switch (arcChainId) {
        5042 => 'Arc Mainnet',
        5042002 => 'Arc Testnet',
        _ => 'Arc · network unspecified',
      };

  String get proofTypeLabel =>
      proofType == 2 ? 'MARKET_RESOLUTION' : 'AI_TRADE_RECEIPT';

  String? get arcscanTxUrl {
    final tx = anchorTxHash ?? betTxHash;
    if (tx == null || tx.isEmpty) return null;
    final base = switch (arcChainId) {
      5042 => 'https://explorer.arc.io',
      5042002 => 'https://testnet.arcscan.app',
      _ => null,
    };
    return base == null ? null : '$base/tx/$tx';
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
      '${hasArcAnchor ? arcNetworkLabel : "Arc anchor pending"} · $suiNetworkLabel + $walrusNetworkLabel';

  String get walrusAggregatorUrl {
    final view = walrusViewUrl;
    if (view != null && view.isNotEmpty) return view;
    final network = storageNetwork;
    if (network == null) {
      return '/api/walrus/blob/${Uri.encodeComponent(walrusBlobId)}';
    }
    return 'https://aggregator.walrus-$network.walrus.space/v1/blobs/$walrusBlobId';
  }

  WalrusProofRecord _withSuiNetwork(String network) => WalrusProofRecord(
        marketId: marketId,
        sha256Hash: sha256Hash,
        morseEntryId: morseEntryId,
        walrusBlobId: walrusBlobId,
        proofType: proofType,
        anchorTxHash: anchorTxHash,
        betTxHash: betTxHash,
        suiTxDigest: suiTxDigest,
        agentId: agentId,
        side: side,
        amountUsdc: amountUsdc,
        walrusViewUrl: walrusViewUrl,
        suiNetwork: network,
        suiExplorerUrl: suiExplorerUrl,
        walrusNetwork: walrusNetwork,
        arcChainId: arcChainId,
        registryAddress: registryAddress,
        question: question,
        timestamp: timestamp,
      );

  factory WalrusProofRecord.fromJson(Map<String, dynamic> json,
      {String marketId = '', int? defaultArcChainId}) {
    final rawTimestamp = json['timestamp']?.toString() ?? '';
    final stamp = DateTime.tryParse(rawTimestamp);
    final chainValue = json['arcChainId'] ??
        json['arc_chain_id'] ??
        json['chainId'] ??
        json['chain_id'];
    final network =
        _network(json['arcNetwork'] ?? json['arc_network'] ?? json['network']);
    return WalrusProofRecord(
      marketId: (json['marketId'] ?? json['market_id'] ?? marketId).toString(),
      sha256Hash: (json['sha256Hash'] ?? json['sha256_hash'] ?? '').toString(),
      morseEntryId: (json['morseEntryId'] ??
              json['morse_entry_id'] ??
              json['entryId'] ??
              '')
          .toString(),
      walrusBlobId: (json['walrusBlobId'] ??
              json['walrus_blob_id'] ??
              json['blobId'] ??
              '')
          .toString(),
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
      arcChainId: chainValue != null
          ? int.tryParse(chainValue.toString())
          : switch (network) {
              'mainnet' => 5042,
              'testnet' => 5042002,
              _ => defaultArcChainId,
            },
      question: json['question']?.toString(),
      registryAddress: json['registryAddress']?.toString(),
      timestamp: int.tryParse(rawTimestamp) ??
          (stamp == null ? null : stamp.millisecondsSinceEpoch ~/ 1000),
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
  static final Map<String, String> _suiNetworks = {};

  /// Older API rows omit Sui metadata. Establish the publication chain from
  /// the recorded transaction on Sui itself, never from a Walrus URL.
  static Future<List<WalrusProofRecord>> _resolveSuiNetworks(
    List<WalrusProofRecord> proofs,
    http.Client client,
  ) async {
    final digests = proofs
        .where((p) => p.suiscanTxUrl == null && p.suiNetwork == null)
        .map((p) => p.suiTxDigest)
        .whereType<String>()
        .where((d) => RegExp(r'^[1-9A-HJ-NP-Za-km-z]{32,60}$').hasMatch(d))
        .where((d) => !_suiNetworks.containsKey(d))
        .toSet()
        .take(40)
        .toList();
    if (digests.isNotEmpty) {
      final query =
          '{ ${List.generate(digests.length, (i) => 't$i: transaction(digest: "${digests[i]}") { digest }').join(' ')} }';
      final results =
          await Future.wait(['mainnet', 'testnet'].map((network) async {
        try {
          final response = await client
              .post(
                Uri.parse('https://graphql.$network.sui.io/graphql'),
                headers: {'Content-Type': 'application/json'},
                body: jsonEncode({'query': query}),
              )
              .timeout(const Duration(seconds: 4));
          if (response.statusCode != 200) return <String, String>{};
          final body = jsonDecode(response.body);
          final data = body is Map ? body['data'] : null;
          if (data is! Map) return <String, String>{};
          return <String, String>{
            for (var i = 0; i < digests.length; i++)
              if (data['t$i'] is Map && data['t$i']['digest'] == digests[i])
                digests[i]: network,
          };
        } catch (_) {
          return <String, String>{};
        }
      }));
      // A conflicting answer is left unspecified instead of guessing a chain.
      for (final digest in digests) {
        final networks =
            results.map((r) => r[digest]).whereType<String>().toSet();
        if (networks.length == 1) _suiNetworks[digest] = networks.single;
      }
    }
    return proofs.map((proof) {
      final network = _suiNetworks[proof.suiTxDigest];
      return proof.suiNetwork == null &&
              proof.suiscanTxUrl == null &&
              network != null
          ? proof._withSuiNetwork(network)
          : proof;
    }).toList();
  }

  /// A registry URL identifies the Arc chain independently of Walrus storage.
  static int? _registryChainId(Map body) {
    final explicit =
        int.tryParse((body['arcChainId'] ?? body['chainId'] ?? '').toString());
    if (explicit != null) return explicit;
    final explorer = Uri.tryParse((body['explorerUrl'] ?? '').toString());
    if (explorer?.scheme != 'https') return null;
    return switch (explorer?.host) {
      'testnet.arcscan.app' => 5042002,
      'arcscan.app' || 'explorer.arc.io' => 5042,
      _ => null,
    };
  }

  /// Fetch anchored Walrus proofs for a market from `/api/proofs/:marketId`.
  static Future<List<WalrusProofRecord>> fetchMarketProofs(
    String marketId, {
    bool forceRefresh = false,
  }) async {
    if (!ArcNetworkController.instance.isTestnet) {
      final recent = await fetchRecentProofs();
      final records = recent['proofs'] as List<WalrusProofRecord>? ?? const [];
      return records.where((p) => p.marketId == marketId).toList();
    }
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
        if (body is! Map ||
            !ArcNetwork.testnet.matches(body) ||
            _registryChainId(body) != ArcNetwork.testnet.chainId) {
          return <WalrusProofRecord>[];
        }
        final list = body['proofs'] as List? ?? const [];
        final parsed = list
            .whereType<Map>()
            .where(ArcNetwork.testnet.matches)
            .map((m) => WalrusProofRecord.fromJson(
                  Map<String, dynamic>.from(m),
                  marketId: marketId,
                  defaultArcChainId: ArcNetwork.testnet.chainId,
                ))
            .where((p) => p.walrusBlobId.isNotEmpty && p.arcChainId == 5042002)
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

  static bool _mainnetReceipt(Map row) {
    final blob = row['walrusBlobId'] ?? row['blobId'];
    final hash = RegExp(r'^0x[0-9a-fA-F]{64}$');
    final view = row['walrusViewUrl'];
    final factory = row['factoryAddress']?.toString().toLowerCase();
    return ArcNetwork.mainnet.matches(row) &&
        _registryChainId(row) == ArcNetwork.mainnet.chainId &&
        (factory == null || factory == PariConfig.mainnetFactory) &&
        row['walrusNetwork'] == 'mainnet' &&
        (row['suiNetwork'] == null || row['suiNetwork'] == 'mainnet') &&
        (row['blobId'] == null || row['blobId'] == blob) &&
        RegExp(r'^[\w-]{43}$').hasMatch('$blob') &&
        (view == null ||
            view ==
                'https://aggregator.walrus-mainnet.walrus.space/v1/blobs/$blob') &&
        hash.hasMatch('${row['sha256Hash']}') &&
        hash.hasMatch('${row['anchorTxHash']}') &&
        PariConfig.isEvmAddress('${row['registryAddress']}') &&
        row['registryAddress'] != PariConfig.zeroAddress;
  }

  /// Keep receipts, counts and registry data scoped to one Arc network.
  static Future<Map<String, dynamic>> fetchRecentProofs(
      {http.Client? client}) async {
    final selection = ArcNetworkController.instance;
    final network = selection.network;
    final chainId = selection.chainId;
    final requestClient = client ?? http.Client();
    final run = network == ArcNetwork.mainnet
        ? _fetchMainnetRunProofs(requestClient)
        : Future.value(const <WalrusProofRecord>[]);
    Map body = const {};
    var proofs = <WalrusProofRecord>[];
    try {
      final uri =
          Uri.parse('$backendUrl/api/proofs/recent?network=${network.name}');
      final res =
          await requestClient.get(uri).timeout(const Duration(seconds: 6));
      final decoded = res.statusCode == 200 ? jsonDecode(res.body) : null;
      if (decoded is Map &&
          decoded['ok'] != false &&
          network.matches(decoded) &&
          _registryChainId(decoded) == chainId &&
          decoded['proofs'] is List) {
        body = decoded;
        final parsed = (body['proofs'] as List)
            .whereType<Map>()
            .where(network == ArcNetwork.mainnet
                ? _mainnetReceipt
                : network.matches)
            .map((m) => WalrusProofRecord.fromJson(
                  Map<String, dynamic>.from(m),
                  defaultArcChainId: chainId,
                ))
            .where((p) => p.walrusBlobId.isNotEmpty && p.arcChainId == chainId)
            .toList();
        proofs = await _resolveSuiNetworks(parsed, requestClient);
        if (network == ArcNetwork.mainnet) {
          proofs =
              proofs.where((proof) => proof.suiNetwork != 'testnet').toList();
        }
      }
    } catch (_) {
      body = const {};
    }
    final pinned = await run;
    if (client == null) requestClient.close();
    final seen = <String>{};
    final records =
        [...pinned, ...proofs].where((p) => seen.add(p.walrusBlobId)).toList();
    final registry = pinned.isNotEmpty
        ? pinned.first.registryAddress
        : body['registryAddress']?.toString();
    final base = network == ArcNetwork.mainnet
        ? 'https://explorer.arc.io'
        : 'https://testnet.arcscan.app';
    final total = int.tryParse('${body['totalProofs']}') ?? 0;
    final complete = (body['proofs'] as List?)?.length == proofs.length;
    return {
      'totalProofs':
          complete && total > records.length ? total : records.length,
      'registryAddress': registry,
      'explorerUrl': registry == null ? null : '$base/address/$registry',
      'arcChainId': chainId,
      'proofs': records,
      'unavailable': body.isEmpty && pinned.isEmpty,
    };
  }

  /// The completed A -> B run is public on the real landing site. Keep its
  /// explicit chain provenance rather than inheriting the legacy feed registry.
  static Future<List<WalrusProofRecord>> _fetchMainnetRunProofs(
      http.Client client) async {
    try {
      final response = await client
          .get(
              Uri.parse('https://pulsmarket.tech/data/mainnet-memory-run.json'))
          .timeout(const Duration(seconds: 4));
      if (response.statusCode != 200) return const [];
      final run = jsonDecode(utf8.decode(response.bodyBytes));
      if (run is! Map ||
          run['status'] != 'COMPLETE' ||
          !ArcNetwork.mainnet.matches(run) ||
          run['chainId'] != 5042 ||
          run['factoryAddress']?.toString().toLowerCase() !=
              PariConfig.mainnetFactory ||
          !PariConfig.isEvmAddress('${run['registryAddress']}') ||
          '${run['marketId']}' != '1' ||
          run['proofs'] is! List ||
          (run['proofs'] as List).length != 2) {
        return const [];
      }
      final rows = (run['proofs'] as List).whereType<Map>().toList();
      if (rows.length != 2 ||
          rows.any((proof) =>
              !_mainnetReceipt(proof) ||
              proof['arcChainId'] != 5042 ||
              proof['arcNetwork'] != 'mainnet' ||
              proof['suiNetwork'] != 'mainnet' ||
              '${proof['marketId']}' != '1' ||
              proof['payload'] is! Map ||
              !ArcNetwork.mainnet.matches(proof['payload']) ||
              proof['payload']['arcChainId'] != 5042 ||
              proof['payload']['chainId'] != 5042 ||
              proof['payload']['walrusNetwork'] != 'mainnet' ||
              proof['payload']['suiNetwork'] != 'mainnet' ||
              proof['payload']['factoryAddress'] != proof['factoryAddress'] ||
              proof['payload']['registryAddress'] != proof['registryAddress'] ||
              proof['payload']['marketId'] != proof['marketId'] ||
              proof['walrusBlobId'] != proof['blobId'] ||
              proof['registryAddress'] != run['registryAddress'] ||
              proof['factoryAddress']?.toString().toLowerCase() !=
                  PariConfig.mainnetFactory ||
              !RegExp(r'^0x[0-9a-fA-F]{64}$')
                  .hasMatch('${proof['betTxHash']}'))) {
        return const [];
      }
      final loop = run['loop'];
      if (loop is! Map ||
          rows[0]['blobId'] != loop['aBlobId'] ||
          rows[1]['blobId'] != loop['bBlobId'] ||
          rows[0]['blobId'] == rows[1]['blobId']) {
        return const [];
      }
      final a = rows[0];
      final bPayload = rows[1]['payload'];
      if (bPayload is! Map ||
          bPayload['chainId'] != 5042 ||
          !'${bPayload['reasoning']}'.contains('${a['blobId']}')) {
        return const [];
      }
      final parents = bPayload['parentMemoryBlobs'];
      final trace = bPayload['memoryEval'];
      if (parents is! List ||
          trace is! Map ||
          trace['usedBlobIds'] is! List ||
          !(trace['usedBlobIds'] as List).contains(a['blobId']) ||
          !parents.whereType<Map>().any((parent) =>
              parent['blobId'] == a['blobId'] &&
              parent['sha256Hash'] == a['sha256Hash'] &&
              parent['arcChainId'] == 5042 &&
              parent['walrusNetwork'] == 'mainnet' &&
              parent['suiNetwork'] == 'mainnet' &&
              parent['registryAddress'] == run['registryAddress'] &&
              parent['sha256Verified'] == true &&
              parent['arcAnchored'] == true &&
              parent['used'] == true)) {
        return const [];
      }
      return rows.map((row) {
        return WalrusProofRecord.fromJson({
          ...Map<String, dynamic>.from(row),
          'agentId': row['agentKey'],
          'proofType': 1,
        });
      }).toList();
    } catch (_) {
      return const [];
    }
  }

  /// Seed local cache after a 1-click demo bet so badges update immediately.
  static void cacheProof(WalrusProofRecord record) {
    if (record.arcChainId != 5042002) return;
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
