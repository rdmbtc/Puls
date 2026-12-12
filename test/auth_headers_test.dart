import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:puls/core/auth_headers.dart';

String _makeUnpaddedJwt(Map<String, dynamic> payload) {
  String b64(Object obj) => base64Url
      .encode(utf8.encode(jsonEncode(obj)))
      .replaceAll('=', ''); // RFC 7515 JWTs omit '=' padding
  return '${b64({'alg': 'HS256', 'typ': 'JWT'})}.${b64(payload)}.sig';
}

void main() {
  group('isJwtExpired', () {
    test('detects expired unpadded JWT payloads (non-multiple-of-4 length)', () {
      // Craft payloads with all 3 unpadded lengths mod 4 (2, 3, 0)
      for (final sub in ['a', 'ab', 'abc', 'supabase_12345']) {
        final expired = _makeUnpaddedJwt({'sub': sub, 'exp': 1700000000});
        expect(isJwtExpired(expired), isTrue, reason: 'Failed for sub=$sub');
      }
    });

    test('accepts valid future unpadded JWT payloads', () {
      final futureExp = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
      for (final sub in ['x', 'xy', 'xyz', 'supabase_valid_user']) {
        final valid = _makeUnpaddedJwt({'sub': sub, 'exp': futureExp});
        expect(isJwtExpired(valid), isFalse, reason: 'Failed for sub=$sub');
      }
    });

    test('respects leewaySeconds for near-expiry detection', () {
      final soonExp = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 20;
      final token = _makeUnpaddedJwt({'sub': 'u', 'exp': soonExp});
      expect(isJwtExpired(token, leewaySeconds: 0), isFalse);
      expect(isJwtExpired(token, leewaySeconds: 60), isTrue);
    });

    test('handles malformed tokens gracefully without throwing', () {
      expect(isJwtExpired(''), isFalse);
      expect(isJwtExpired('not-a-jwt'), isFalse);
      expect(isJwtExpired('a.!!!.c'), isFalse);
    });
  });
}
