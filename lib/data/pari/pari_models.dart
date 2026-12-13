import 'pari_config.dart';
import '../../core/utils/market_image.dart';

String pariMarketId(Object? value) {
  final text = value?.toString() ?? '';
  if (!RegExp(r'^(0|[1-9][0-9]*)$').hasMatch(text)) {
    throw const FormatException('Invalid pari-mutuel market ID.');
  }
  final id = BigInt.parse(text);
  if (id >= (BigInt.one << 256)) {
    throw const FormatException('Market ID exceeds uint256.');
  }
  return text;
}

String _decimal(Object? value, String name) {
  final text = value?.toString() ?? '';
  if (!RegExp(r'^[0-9]+(\.[0-9]+)?$').hasMatch(text)) {
    throw FormatException('Invalid $name in pari API response.');
  }
  return text;
}

String _multiplier(Map<String, dynamic> json, String key) {
  final bps = json['${key}Bps'];
  if (bps != null) {
    final raw = pariMarketId(bps);
    final padded = raw.padLeft(5, '0');
    final fraction =
        padded.substring(padded.length - 4).replaceFirst(RegExp(r'0+$'), '');
    final integer = padded.substring(0, padded.length - 4);
    return fraction.isEmpty ? integer : '$integer.$fraction';
  }
  if (json[key] == null && json['oneSided'] == true) return '0';
  return _decimal(json[key], key);
}

String _microDecimal(Object? value) {
  final raw = pariMarketId(value).padLeft(7, '0');
  return '${raw.substring(0, raw.length - 6)}.${raw.substring(raw.length - 6)}';
}

String? _previewStake(Map<String, dynamic> json, String side) {
  final micro = json['stake${side}Micro'] ?? json['stakes${side}Micro'];
  if (micro != null) return _microDecimal(micro);
  final value = json['stake$side'] ?? json['stakes$side'];
  return value == null ? null : _decimal(value, 'stake$side');
}

int _integer(Object? value, String name) {
  final parsed = int.tryParse(value?.toString() ?? '');
  if (parsed == null || parsed < 0) {
    throw FormatException('Invalid $name in pari API response.');
  }
  return parsed;
}

bool _boolean(Object? value, String name) {
  if (value is! bool) {
    throw FormatException('Invalid $name in pari API response.');
  }
  return value;
}

class PariSession {
  const PariSession._(
      {required this.config,
      required this.factoryAddress,
      required this.treasury,
      required this.resolver,
      required this.feeBps,
      required this.maxFeeBps,
      required this.marketCount});

  factory PariSession.fromApi(Map<String, dynamic> status,
      Map<String, dynamic> factory, PariConfig config) {
    final trusted = config.trustedFactory;
    for (final reply in [status, factory]) {
      if (reply['ok'] != true ||
          reply['mode'] != 'pari-mutuel' ||
          reply['factory']?.toString().toLowerCase() != trusted) {
        throw const FormatException(
            'Pari API deployment does not match the trusted factory.');
      }
      if (reply['chainId'] != null &&
          _integer(reply['chainId'], 'chainId') != config.chainId) {
        throw const FormatException(
            'Pari API chain does not match the trusted chain.');
      }
    }
    if (status['enabled'] != true) {
      throw const FormatException('Pari-mutuel markets are unavailable.');
    }
    if (factory['usdc']?.toString().toLowerCase() != PariConfig.usdc) {
      throw const FormatException(
          'Pari API collateral does not match Arc USDC.');
    }
    final fee = _integer(factory['feeBps'], 'feeBps');
    final maxFee = _integer(factory['maxFeeBps'], 'maxFeeBps');
    if (maxFee != 500 || fee > maxFee) {
      throw const FormatException('Invalid pari-mutuel fee settings.');
    }
    for (final key in ['treasury', 'resolver']) {
      final address = factory[key]?.toString() ?? '';
      if (!PariConfig.isEvmAddress(address) ||
          address.toLowerCase() == PariConfig.zeroAddress) {
        throw FormatException('Invalid $key in pari API response.');
      }
    }
    return PariSession._(
        config: config,
        factoryAddress: trusted,
        treasury: factory['treasury'] as String,
        resolver: factory['resolver'] as String,
        feeBps: fee,
        maxFeeBps: maxFee,
        marketCount: _integer(factory['marketCount'], 'marketCount'));
  }

  final PariConfig config;
  final String factoryAddress, treasury, resolver;
  final int feeBps, maxFeeBps, marketCount;
  int get chainId => config.chainId;
  String get usdc => PariConfig.usdc;
  bool get isTestnet => config.isTestnet;
  Map<String, dynamic> toWalletJson() => {
        'chainId': chainId,
        'factory': factoryAddress,
        'trustedFactory': config.trustedFactory,
        'usdc': usdc,
        'rpcUrl': config.rpcUrl,
        'explorerUrl': config.explorerUrl,
        'feeBps': feeBps,
        'maxFeeBps': maxFeeBps,
      };
}

class PariMarket {
  PariMarket.fromJson(Map<String, dynamic> json)
      : id = pariMarketId(json['id']),
        question = json['question'] as String,
        imageUrl = marketImageUrl(json),
        category = json['category'] is String ? json['category'] as String : '',
        deadlineUnix = _integer(json['deadline'], 'deadline'),
        resolved = _boolean(json['resolved'], 'resolved'),
        outcome = json['resolved'] == false && json['outcome'] == null
            ? false
            : _boolean(json['outcome'], 'outcome'),
        claimsClosed = _boolean(json['claimsClosed'], 'claimsClosed'),
        oneSided = _boolean(json['oneSided'], 'oneSided'),
        poolYes = _decimal(json['poolYes'], 'poolYes'),
        poolNo = _decimal(json['poolNo'], 'poolNo'),
        poolTotal = _decimal(json['poolTotal'], 'poolTotal'),
        multiplierYes = _multiplier(json, 'multiplierYes'),
        multiplierNo = _multiplier(json, 'multiplierNo'),
        multiplierSource = json['multiplierSource'] as String?,
        feeAmount = _decimal(json['feeAmount'], 'feeAmount'),
        feeBps = _integer(json['feeBps'], 'feeBps'),
        eligibleClaims = _integer(json['eligibleClaims'], 'eligibleClaims'),
        processedClaims = _integer(json['processedClaims'], 'processedClaims');

  final String id,
      question,
      imageUrl,
      category,
      poolYes,
      poolNo,
      poolTotal,
      multiplierYes,
      multiplierNo,
      feeAmount;
  final int deadlineUnix, feeBps, eligibleClaims, processedClaims;
  final String? multiplierSource;
  final bool resolved, outcome, claimsClosed, oneSided;
  DateTime get deadline =>
      DateTime.fromMillisecondsSinceEpoch(deadlineUnix * 1000, isUtc: true);
  bool canBetAt(DateTime time) => !resolved && time.toUtc().isBefore(deadline);
}

class PariMarketPage {
  PariMarketPage({required this.total, required Iterable<PariMarket> items})
      : items = List<PariMarket>.unmodifiable(items);

  PariMarketPage.fromJson(Map<String, dynamic> json)
      : total = _integer(json['total'], 'total'),
        items = List<PariMarket>.unmodifiable((json['items'] as List).map(
            (item) =>
                PariMarket.fromJson(Map<String, dynamic>.from(item as Map))));
  final int total;
  final List<PariMarket> items;
}

class PariPreview {
  PariPreview.fromJson(Map<String, dynamic> json)
      : marketId = pariMarketId(json['marketId']),
        user = json['user'] as String,
        onChain = json['previewClaimMicro'] != null
            ? _microDecimal(json['previewClaimMicro'])
            : _decimal(json['onChain'], 'onChain'),
        claimed = json['claimed'] == null
            ? null
            : _boolean(json['claimed'], 'claimed'),
        canClaim = json['canClaim'] == null
            ? false
            : _boolean(json['canClaim'], 'canClaim'),
        stakeYes = _previewStake(json, 'Yes'),
        stakeNo = _previewStake(json, 'No');
  final String marketId, user, onChain;
  final bool? claimed;
  final bool canClaim;
  final String? stakeYes, stakeNo;
}
