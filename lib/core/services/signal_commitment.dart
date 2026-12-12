import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import '../config.dart';
import '../../data/models/creator_signal.dart';

/// Rebuilds the exact byte sequence the backend seals on Walrus, so a browser
/// can recompute the SHA-256 commitment locally instead of trusting the API.
///
/// Byte-for-byte mirror of `build_sealed_vault` in `puls_backend/.../signal_vault.rs`:
/// compact `serde_json` object, keys in written order, sources kept verbatim.
String canonicalSealedSignalJson({
  required String signalId,
  required String stance,
  required String thesis,
  required List<dynamic> sources,
}) {
  final b = StringBuffer('{"schema":"puls.walrus-sealed-signal.v1"');
  b.write(',"signalId":${_jsonValue(signalId)}');
  b.write(',"stance":${_jsonValue(stance.toUpperCase())}');
  b.write(',"thesis":${_jsonValue(thesis)}');
  b.write(',"sources":${_jsonValue(sources)}}');
  return b.toString();
}

/// serde_json compatible compact encoder (escaping + number formatting).
String _jsonValue(Object? v) {
  if (v == null) return 'null';
  if (v is String) return _jsonString(v);
  if (v is bool) return v ? 'true' : 'false';
  if (v is int) return v.toString();
  if (v is num) {
    final d = v.toDouble();
    if (!d.isFinite) return 'null';
    if (d == d.truncateToDouble() && d.abs() < 1e21) {
      return d.toStringAsFixed(1); // serde writes f64 3 as `3.0`
    }
    return d.toString();
  }
  if (v is List) return '[${v.map(_jsonValue).join(',')}]';
  if (v is Map) {
    final parts = v.entries.map((e) => '${_jsonString('${e.key}')}:${_jsonValue(e.value)}');
    return '{${parts.join(',')}}';
  }
  return _jsonString('$v');
}

String _jsonString(String s) {
  final b = StringBuffer('"');
  for (final rune in s.runes) {
    switch (rune) {
      case 0x22:
        b.write(r'\"');
      case 0x5C:
        b.write(r'\\');
      case 0x08:
        b.write(r'\b');
      case 0x0C:
        b.write(r'\f');
      case 0x0A:
        b.write(r'\n');
      case 0x0D:
        b.write(r'\r');
      case 0x09:
        b.write(r'\t');
      default:
        if (rune < 0x20) {
          b.write('\\u${rune.toRadixString(16).padLeft(4, '0')}');
        } else {
          b.writeCharCode(rune);
        }
    }
  }
  b.write('"');
  return b.toString();
}

/// Result of re-hashing the revealed signal against the Walrus envelope.
class SealedCommitmentCheck {
  const SealedCommitmentCheck({
    required this.recomputedSha256,
    required this.sealedSha256,
    required this.blobId,
    this.error,
  });

  final String recomputedSha256;
  final String sealedSha256;
  final String blobId;
  final String? error;

  bool get matches => error == null && _sameHex(recomputedSha256, sealedSha256);
}

bool _sameHex(String a, String b) {
  String norm(String v) => v.trim().toLowerCase().replaceFirst('0x', '');
  return norm(a).isNotEmpty && norm(a) == norm(b);
}

/// Re-hash the revealed plaintext in the browser and compare it with the
/// `plaintextSha256` stored inside the public Walrus envelope.
///
/// Throws when the revealed text is still locked or no Walrus seal exists.
Future<SealedCommitmentCheck> verifySealedCommitment(
  CreatorSignal sig, {
  http.Client? client,
}) async {
  final seal = sig.walrusSeal;
  final blobId = seal?.walrusBlobId ?? '';
  final stance = sig.stance;
  final thesis = sig.thesis;
  if (stance == null || thesis == null) {
    throw StateError('Signal is still sealed; unlock it before verifying.');
  }
  if (blobId.isEmpty) {
    throw StateError('Signal has no Walrus envelope to verify against.');
  }

  final recomputed = '0x${sha256.convert(utf8.encode(canonicalSealedSignalJson(
    signalId: sig.id,
    stance: stance,
    thesis: thesis,
    sources: sig.rawSources,
  )))}';

  final httpClient = client ?? http.Client();
  try {
    final envelope = await _fetchEnvelope(blobId, httpClient,
        walrusViewUrl: seal?.resolvedBlobUrl);
    return SealedCommitmentCheck(
      recomputedSha256: recomputed,
      sealedSha256: (envelope['plaintextSha256'] ?? '').toString(),
      blobId: blobId,
    );
  } on Object catch (e) {
    return SealedCommitmentCheck(
      recomputedSha256: recomputed,
      sealedSha256: '',
      blobId: blobId,
      error: 'Could not read the Walrus envelope: $e',
    );
  } finally {
    if (client == null) httpClient.close();
  }
}

Future<Map<String, dynamic>> _fetchEnvelope(String blobId, http.Client client,
    {String? walrusViewUrl}) async {
  final urls = [
    walrusViewUrl ??
        'https://aggregator.walrus-testnet.walrus.space/v1/blobs/$blobId',
    '$backendUrl/api/walrus/blob/$blobId',
  ];
  Object? lastError;
  for (final url in urls) {
    try {
      final res = await client.get(Uri.parse(url)).timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) {
        lastError = 'HTTP ${res.statusCode} from $url';
        continue;
      }
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      lastError = 'Unexpected envelope payload from $url';
    } on Object catch (e) {
      lastError = e;
    }
  }
  throw lastError ?? 'Walrus envelope unavailable';
}
