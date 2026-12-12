import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'utils/kv_store.dart' show kvGet, kvRemove;

/// Returns `true` if a JWT's `exp` claim is in the past (handles unpadded
/// RFC 7515 base64url payloads properly via `base64Url.normalize`).
bool isJwtExpired(String token, {int leewaySeconds = 0}) {
  try {
    final parts = token.split('.');
    if (parts.length < 2) return false;
    final normalized = base64Url.normalize(parts[1]);
    final payload = jsonDecode(utf8.decode(base64Url.decode(normalized)));
    if (payload is! Map<String, dynamic>) return false;
    final exp = payload['exp'];
    if (exp is num) {
      final nowSec = DateTime.now().millisecondsSinceEpoch / 1000.0;
      return exp.toDouble() <= nowSec + leewaySeconds;
    }
  } catch (_) {}
  return false;
}

/// Reads a non-expired Puls Direct Auth token from `direct_auth` in kv-store.
String? readValidDirectAuthToken() {
  try {
    final raw = kvGet('direct_auth');
    if (raw == null || raw.isEmpty) return null;
    final saved = jsonDecode(raw) as Map<String, dynamic>?;
    final token = saved?['token'] as String?;
    if (token == null || token.isEmpty) return null;
    if (isJwtExpired(token)) {
      return null;
    }
    return token;
  } catch (_) {
    return null;
  }
}

/// Builds an authenticated JSON header map for Puls backend calls.
///
/// Prefers a valid Puls Direct Auth token (`direct_auth`, used by Google OAuth
/// on web), falling back to a Supabase session. Only calls `refreshSession()`
/// when an existing Supabase session is actually about to expire — NEVER blocks
/// anonymous visitors with an unnecessary refresh round-trip.
Future<Map<String, String>> pulsAuthHeaders() async {
  final h = <String, String>{'Content-Type': 'application/json'};

  final directToken = readValidDirectAuthToken();
  if (directToken != null) {
    h['Authorization'] = 'Bearer $directToken';
    return h;
  }

  try {
    final auth = Supabase.instance.client.auth;
    var s = auth.currentSession;
    if (s != null) {
      final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final nearExpiry = s.expiresAt != null && s.expiresAt! - nowSec < 60;
      if (nearExpiry) {
        try {
          final res = await auth
              .refreshSession()
              .timeout(const Duration(seconds: 4));
          s = res.session ?? auth.currentSession;
        } catch (_) {
          s = auth.currentSession;
        }
      }
      if (s != null && s.accessToken.isNotEmpty && !isJwtExpired(s.accessToken)) {
        h['Authorization'] = 'Bearer ${s.accessToken}';
      }
    }
  } catch (_) {}

  return h;
}

/// Variant without `Content-Type` header (for GET requests), preferring direct
/// auth and safely falling back to Supabase without triggering 401/refresh loops
/// when signed out.
Future<Map<String, String>> pulsAuthHeadersWithDirectAuth() async {
  final h = await pulsAuthHeaders();
  h.remove('Content-Type');
  return h;
}

/// Clears a broken/revoked `direct_auth` entry after an unrecoverable 401.
void clearStaleDirectAuth() {
  try {
    kvRemove('direct_auth');
  } catch (_) {}
}
