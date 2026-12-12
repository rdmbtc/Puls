import '../../core/services/walrus_proof_service.dart';

/// Cryptographic pre-reveal seal stored publicly on Walrus (`AES-256-GCM`).
class WalrusSignalSeal {
  const WalrusSignalSeal({
    this.sealed = true,
    this.alg = 'AES-256-GCM',
    this.plaintextSha256,
    this.ciphertextPreview,
    this.marketId,
    this.sha256Hash,
    this.morseEntryId,
    this.walrusBlobId,
    this.walrusViewUrl,
    this.suiTxDigest,
    this.anchorTxHash,
    this.suiNetwork,
    this.suiExplorerUrl,
    this.walrusNetwork,
  });

  final bool sealed;
  final String alg;
  final String? plaintextSha256;
  final String? ciphertextPreview;
  final String? marketId;
  final String? sha256Hash;
  final String? morseEntryId;
  final String? walrusBlobId;
  final String? walrusViewUrl;
  final String? suiTxDigest;
  final String? anchorTxHash;
  final String? suiNetwork;
  final String? suiExplorerUrl;
  final String? walrusNetwork;

  bool get isAnchoredOnWalrus =>
      walrusBlobId != null && walrusBlobId!.isNotEmpty;

  String? get resolvedBlobUrl {
    if (walrusViewUrl != null && walrusViewUrl!.isNotEmpty) {
      return walrusViewUrl;
    }
    if (isAnchoredOnWalrus) {
      return WalrusProofRecord(
        marketId: marketId ?? '',
        sha256Hash: sha256Hash ?? '',
        morseEntryId: morseEntryId ?? '',
        walrusBlobId: walrusBlobId!,
        proofType: 1,
        walrusNetwork: walrusNetwork,
      ).walrusAggregatorUrl;
    }
    return null;
  }

  WalrusProofRecord? toProofRecord() {
    final hash = (sha256Hash != null && sha256Hash!.isNotEmpty)
        ? sha256Hash
        : plaintextSha256;
    if (!isAnchoredOnWalrus || hash == null || hash.isEmpty) {
      return null;
    }
    return WalrusProofRecord(
      marketId: marketId ?? '1',
      sha256Hash: hash,
      morseEntryId: morseEntryId ?? '',
      walrusBlobId: walrusBlobId!,
      proofType: 1,
      anchorTxHash: anchorTxHash,
      suiTxDigest: suiTxDigest,
      walrusViewUrl: resolvedBlobUrl,
      suiNetwork: suiNetwork,
      suiExplorerUrl: suiExplorerUrl,
      walrusNetwork: walrusNetwork,
    );
  }

  factory WalrusSignalSeal.fromJson(Map<String, dynamic> j) => WalrusSignalSeal(
        sealed: j['sealed'] != false,
        alg: j['alg']?.toString() ?? 'AES-256-GCM',
        plaintextSha256: j['plaintextSha256']?.toString(),
        ciphertextPreview: j['ciphertextPreview']?.toString(),
        marketId: j['marketId']?.toString(),
        sha256Hash: j['sha256Hash']?.toString(),
        morseEntryId: j['morseEntryId']?.toString(),
        walrusBlobId: j['walrusBlobId']?.toString(),
        walrusViewUrl: j['walrusViewUrl']?.toString(),
        suiTxDigest: j['suiTxDigest']?.toString(),
        anchorTxHash: j['anchorTxHash']?.toString(),
        suiNetwork: j['suiNetwork']?.toString(),
        suiExplorerUrl: (j['suiscanTxUrl'] ?? j['suiExplorerUrl'])?.toString(),
        walrusNetwork: j['walrusNetwork']?.toString(),
      );
}

/// A premium creator forecast ("signal") — drafted, sealed via AES-256-GCM on
/// Walrus & attested on Arc, and sold per-read via x402 USDC nanopayments.
class CreatorSignal {
  CreatorSignal({
    required this.id,
    required this.creatorUserId,
    required this.title,
    this.creatorName,
    this.stance,
    required this.priceUsdc,
    required this.status,
    this.marketQuestion,
    this.marketSlug,
    this.marketLink,
    this.sources = const [],
    this.rawSources = const [],
    this.sourcesCount = 0,
    this.trackRecord,
    this.confidence,
    this.edgeBps,
    this.horizon,
    this.teaser,
    this.thesis,
    this.unlocked = false,
    this.isOwner = false,
    this.vaultLocked = false,
    this.onchain,
    this.analytics,
    this.publishedAt,
    this.bond,
    this.marketResolved = false,
    this.marketOutcome,
    this.walrusSeal,
    this.walrusUnlock,
    this.plaintextSha256,
    this.decryptionKeyHex,
  });

  final String id;
  final String creatorUserId;
  final String? creatorName;
  final String title;
  final String? stance; // 'YES' | 'NO' — null until unlocked (paid alpha)
  final double priceUsdc;
  final String status; // 'draft' | 'published' | 'archived'
  final String? marketQuestion;
  final String? marketSlug;
  final String? marketLink;
  final List<SignalSource> sources;
  /// Sources exactly as the API returned them, used to rebuild the sealed bytes.
  final List<dynamic> rawSources;
  final int sourcesCount; // # researched sources (shown even while locked)
  final CreatorTrackRecord? trackRecord;
  final double? confidence; // 0..1
  final int? edgeBps;
  final String? horizon;
  final String? teaser;
  final String? thesis; // present only when unlocked or owner
  final bool unlocked;
  final bool isOwner;
  final bool vaultLocked;
  final SignalOnchain? onchain;
  final SignalAnalytics? analytics;
  final DateTime? publishedAt;
  final SignalBond? bond;
  final bool marketResolved; // linked market resolved on-chain → signal finished
  final bool? marketOutcome; // resolved outcome (YES = true) when known
  final WalrusSignalSeal? walrusSeal;
  final WalrusProofRecord? walrusUnlock;
  final String? plaintextSha256;
  final String? decryptionKeyHex;

  bool get isPublished => status == 'published';
  bool get isDraft => status == 'draft';
  bool get hasThesis => thesis != null && thesis!.isNotEmpty;
  bool get canReadThesis => (unlocked || isOwner) && hasThesis;
  bool get hasMarketLink => (marketSlug != null && marketSlug!.isNotEmpty);
  bool get hasSources => sources.isNotEmpty;

  /// The linked market has resolved (outcome known) OR the staked bond has
  /// settled — either way the call is over and the alpha is closed: the UI
  /// shows it as Finished and it can no longer be unlocked/bought.
  ///
  /// Checks three conditions:
  /// 1. [marketResolved] — the linked market resolved on-chain.
  /// 2. Bond exists AND is not active (returned or slashed = settled).
  /// 3. Bond exists AND `correct` is set (the bond was judged right/wrong) —
  ///    this catches signals where the bond status field might still say
  ///    'active' in the DB but the `correct` field has been populated by the
  ///    settlement process, which is the authoritative signal that the call
  ///    is finished.
  bool get isFinished =>
      marketResolved ||
      (bond != null && !bond!.isActive) ||
      (bond != null && bond!.correct != null) ||
      marketOutcome != null;

  /// True only when the paid alpha (the YES/NO pick) is legitimately available
  /// to this viewer: they've unlocked it (paid per-read) or they own it.
  ///
  /// This is the ONLY gate any UI should use before rendering [stance]. It does
  /// NOT rely on `stance != null`: the server normally nulls the stance on a
  /// locked signal, but if a stance ever leaks into the payload, gating on the
  /// unlock state keeps the paid pick hidden until it's actually been bought.
  bool get stanceVisible => (unlocked || isOwner) && stanceRevealed;

  /// Whether the payload carries a stance string at all. Internal — UIs must
  /// gate on [stanceVisible], not this, so paid alpha can't leak pre-payment.
  bool get stanceRevealed => stance != null && stance!.isNotEmpty;

  static double? _num(dynamic v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v.trim());
    return null;
  }

  static int? _int(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.round();
    if (v is String) return int.tryParse(v.trim());
    return null;
  }

  factory CreatorSignal.fromJson(Map<String, dynamic> j) {
    final sealRaw = j['walrusSeal'];
    final unlockRaw = j['walrusUnlock'];
    return CreatorSignal(
      id: '${j['id']}',
      creatorUserId: (j['creatorUserId'] ?? j['creator_user_id'] ?? '').toString(),
      creatorName: (j['creatorName'] ?? j['creator_name'])?.toString(),
      title: (j['title'] ?? '').toString(),
      stance: (j['stance'] as String?)?.toUpperCase(),
      priceUsdc: _num(j['priceUsdc'] ?? j['price_usdc']) ?? 0,
      status: (j['status'] ?? 'draft').toString(),
      marketQuestion: (j['marketQuestion'] ?? j['market_question'])?.toString(),
      marketSlug: (j['marketSlug'] ?? j['market_slug'])?.toString(),
      marketLink: j['marketLink'] as String?,
      sources: (j['sources'] as List?)
              ?.whereType<Map>()
              .map((m) => SignalSource.fromJson(Map<String, dynamic>.from(m)))
              .toList() ??
          const [],
      rawSources: (j['sources'] as List?) ?? const [],
      sourcesCount: _int(j['sourcesCount']) ?? 0,
      trackRecord: j['creatorTrackRecord'] is Map
          ? CreatorTrackRecord.fromJson(Map<String, dynamic>.from(j['creatorTrackRecord'] as Map))
          : null,
      confidence: _num(j['confidence']),
      edgeBps: _int(j['edgeBps'] ?? j['edge_bps']),
      horizon: j['horizon'] as String?,
      teaser: j['teaser'] as String?,
      thesis: j['thesis'] as String?,
      unlocked: j['unlocked'] == true,
      isOwner: j['isOwner'] == true,
      vaultLocked: j['vaultLocked'] == true,
      onchain: j['onchain'] is Map
          ? SignalOnchain.fromJson(Map<String, dynamic>.from(j['onchain'] as Map))
          : null,
      analytics: j['analytics'] is Map
          ? SignalAnalytics.fromJson(Map<String, dynamic>.from(j['analytics'] as Map))
          : null,
      publishedAt: DateTime.tryParse((j['publishedAt'] ?? j['published_at'] ?? '').toString()),
      bond: j['bond'] is Map
          ? SignalBond.fromJson(Map<String, dynamic>.from(j['bond'] as Map))
          : null,
      marketResolved: j['marketResolved'] == true,
      marketOutcome: j['marketOutcome'] is bool ? j['marketOutcome'] as bool : null,
      walrusSeal: sealRaw is Map
          ? WalrusSignalSeal.fromJson(Map<String, dynamic>.from(sealRaw))
          : null,
      walrusUnlock: unlockRaw is Map
          ? WalrusProofRecord.fromJson(Map<String, dynamic>.from(unlockRaw))
          : null,
      plaintextSha256: j['plaintextSha256']?.toString(),
      decryptionKeyHex: j['decryptionKeyHex']?.toString(),
    );
  }
}

/// A live web source the creator researched for a signal (proof of grounding).
class SignalSource {
  const SignalSource({required this.title, required this.url, this.source});

  final String title;
  final String url;
  final String? source; // hostname, e.g. "espn.com"

  factory SignalSource.fromJson(Map<String, dynamic> j) => SignalSource(
        title: (j['title'] as String?)?.trim().isNotEmpty == true
            ? j['title'] as String
            : (j['source'] as String? ?? j['url'] as String? ?? 'Source'),
        url: j['url'] as String? ?? '',
        source: j['source'] as String?,
      );
}

/// A creator's honest track record: win-rate over signals whose linked market
/// has resolved. [winRate] is null when nothing has resolved yet.
class CreatorTrackRecord {
  const CreatorTrackRecord({
    required this.resolved,
    required this.correct,
    required this.published,
    this.winRate,
  });

  final int resolved;
  final int correct;
  final int published;
  final double? winRate; // 0..1, null if nothing resolved yet

  bool get hasRecord => resolved > 0 && winRate != null;

  factory CreatorTrackRecord.fromJson(Map<String, dynamic> j) => CreatorTrackRecord(
        resolved: (j['resolved'] as num?)?.toInt() ?? 0,
        correct: (j['correct'] as num?)?.toInt() ?? 0,
        published: (j['published'] as num?)?.toInt() ?? 0,
        winRate: (j['winRate'] as num?)?.toDouble(),
      );
}

/// On-chain attestation proof for a published signal.
class SignalOnchain {
  SignalOnchain({required this.tx, this.signalId, this.contentHash, this.explorer});

  final String tx;
  final String? signalId;
  final String? contentHash;
  final String? explorer;

  factory SignalOnchain.fromJson(Map<String, dynamic> j) => SignalOnchain(
        tx: j['tx'] as String? ?? '',
        signalId: j['signalId'] as String?,
        contentHash: j['contentHash'] as String?,
        explorer: j['explorer'] as String?,
      );
}

/// Per-signal creator analytics.
class SignalAnalytics {
  SignalAnalytics({required this.views, required this.unlocks, required this.revenueUsdc, this.conversion});

  final int views;
  final int unlocks;
  final double revenueUsdc;
  final double? conversion;

  factory SignalAnalytics.fromJson(Map<String, dynamic> j) => SignalAnalytics(
        views: (j['views'] as num?)?.toInt() ?? 0,
        unlocks: (j['unlocks'] as num?)?.toInt() ?? 0,
        revenueUsdc: (j['revenueUsdc'] as num?)?.toDouble() ?? 0,
        conversion: (j['conversion'] as num?)?.toDouble(),
      );
}

/// Skin-in-the-game: the on-chain USDC bond an agent staked on this call.
/// Slashed to the treasury if the call resolves wrong, returned if right.
class SignalBond {
  const SignalBond({
    required this.amountUsdc,
    required this.status,
    this.correct,
    this.tx,
    this.contract,
    this.explorer,
  });

  final double amountUsdc;
  final String status; // 'active' | 'returned' | 'slashed'
  final bool? correct;
  final String? tx; // on-chain hash once backfilled (Circle id until then)
  final String? contract;
  final String? explorer; // AgentBond contract page on Arcscan

  bool get isActive => status == 'active';
  bool get isSlashed => status == 'slashed';
  bool get isReturned => status == 'returned';

  /// Best verifiable link: a real tx hash if we have one, else the contract.
  String? get link {
    if (tx != null && tx!.startsWith('0x')) {
      return 'https://testnet.arcscan.app/tx/$tx';
    }
    return explorer;
  }

  factory SignalBond.fromJson(Map<String, dynamic> j) => SignalBond(
        amountUsdc: (j['amountUsdc'] as num?)?.toDouble() ?? 0,
        status: j['status'] as String? ?? 'active',
        correct: j['correct'] as bool?,
        tx: j['tx'] as String?,
        contract: j['contract'] as String?,
        explorer: j['explorer'] as String?,
      );
}
