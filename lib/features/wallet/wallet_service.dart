import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config.dart' show backendUrl;
import '../../core/network/arc_network.dart';
import '../../core/services/testnet_agents.dart';
import '../../core/utils/analytics.dart';
import '../../core/utils/kv_store.dart';
import '../../core/utils/web_url.dart';
import 'web3_wallet_bridge.dart' as web3;
import 'legacy_market_binding.dart';
import '../../core/utils/session_fetch_stub.dart'
    if (dart.library.js_interop) '../../core/utils/session_fetch_web.dart';
const _backendUrl = backendUrl;

final _supabase = Supabase.instance.client;

class WalletState {
  const WalletState({
    this.userId,
    this.walletId,
    this.walletAddress,
    this.usdcBalance = '0',
    this.isLoading = false,
    this.error,
    this.isExternalWallet = false,
    this.balanceChainId,
  });

  final String? userId;
  final String? walletId;
  final String? walletAddress;
  final String usdcBalance;
  final bool isLoading;
  final String? error;
  final bool isExternalWallet;
  /// External balances are usable only on the chain verified by the wallet.
  final int? balanceChainId;

  bool canDisplayBalanceOn(int chainId) {
    final value = double.tryParse(usdcBalance);
    return walletAddress != null && walletAddress!.isNotEmpty &&
        !isLoading && error == null && value != null && value.isFinite &&
        (isExternalWallet ? balanceChainId == chainId : chainId == 5042002);
  }

  bool get hasWallet => walletId != null || isExternalWallet;

  WalletState copyWith({
    String? userId,
    String? walletId,
    String? walletAddress,
    String? usdcBalance,
    bool? isLoading,
    String? error,
    bool? isExternalWallet,
    int? balanceChainId,
  }) =>
      WalletState(
        userId: userId ?? this.userId,
        walletId: walletId ?? this.walletId,
        walletAddress: walletAddress ?? this.walletAddress,
        usdcBalance: usdcBalance ?? this.usdcBalance,
        isLoading: isLoading ?? this.isLoading,
        error: error,
        isExternalWallet: isExternalWallet ?? this.isExternalWallet,
        balanceChainId: balanceChainId ?? this.balanceChainId,
      );
}

class WalletService extends ChangeNotifier {
  WalletState _state = const WalletState();
  int _externalConnectRequest = 0;
  int _walletEpoch = 0;
  bool _disposed = false;
  int _externalBalanceRequest = 0;
  WalletState get state => _state;
  Timer? _refreshTimer;
  final http.Client _client;
  final Future<web3.WalletConnectResult> Function(int)? _externalConnector;
  final Future<web3.BrowserWalletSnapshot> Function(int)? _externalReader;
  final Map<String, ({DateTime at, dynamic data})> _readCache = {};
  final Map<String, Future<dynamic>> _inFlightReads = {};

  Future<T> _cachedRead<T>(
    String key,
    Duration ttl,
    Future<T> Function() loader,
  ) {
    final hit = _readCache[key];
    if (hit != null && DateTime.now().difference(hit.at) < ttl && hit.data is T) {
      return Future<T>.value(hit.data as T);
    }
    final existing = _inFlightReads[key];
    if (existing != null) {
      return existing.then((v) => v as T);
    }
    final fut = loader().then((val) {
      _readCache[key] = (at: DateTime.now(), data: val);
      return val;
    });
    _inFlightReads[key] = fut;
    fut.whenComplete(() => _inFlightReads.remove(key));
    return fut;
  }

  /// Bumped whenever a trade is placed (by the user or the agent) so other
  /// screens (Portfolio) can reload instantly instead of waiting on realtime.
  final ValueNotifier<int> tradeSignal = ValueNotifier<int>(0);

  /// Call after any trade to trigger an instant balance refresh + portfolio reload.
  void notifyTrade() {
    refreshBalance();
    tradeSignal.value++;
  }

  WalletService({http.Client? client,
      Future<web3.WalletConnectResult> Function(int)? externalConnector,
      Future<web3.BrowserWalletSnapshot> Function(int)? externalReader})
      : _client = client ?? http.Client(),
        _externalConnector = externalConnector,
        _externalReader = externalReader {
    ArcNetworkController.instance.addListener(_onArcNetworkChanged);
    _initAuth();
  }

  void _onArcNetworkChanged() {
    if (!_state.isExternalWallet) return;
    _setState(_state.copyWith(usdcBalance: '—', error: null));
    // The selector is an explicit request to use this chain. Connecting also
    // verifies the wallet switch before showing a balance for it.
    signInWithExternalWallet();
  }

  Future<void> _initAuth() async {
    final epoch = _walletEpoch;
    // 1. Process inbound Google OAuth redirect parameters: ?auth_token=...&user_id=... OR #auth_token=...&user_id=...
    if (kIsWeb) {
      try {
        final href = currentHref();
        final uri = Uri.parse(href);
        String? authToken = uri.queryParameters['auth_token'];
        String? userId = uri.queryParameters['user_id'];

        if ((userId == null || userId.isEmpty) && uri.fragment.isNotEmpty) {
          try {
            final fragParams = Uri.splitQueryString(uri.fragment);
            authToken = fragParams['auth_token'] ?? authToken;
            userId = fragParams['user_id'] ?? userId;
          } catch (_) {}
        }

        if (userId != null && userId.isNotEmpty) {
          final data = {
            'userId': userId,
            'token': authToken ?? '',
          };
          kvSet('direct_auth', jsonEncode(data));
          _setState(_state.copyWith(userId: userId, isLoading: true));
          _getOrCreateWallet(userId);
          try {
            replaceUrl(uri.path.isEmpty ? '/' : uri.path);
          } catch (_) {}
          return;
        }

        // 1a. Handle Google OAuth authorization code redirect back to
        // https://app.pulsmarket.tech/?code=...&state=puls_google
        final oauthError = uri.queryParameters['error'];
        final oauthCode = uri.queryParameters['code'];
        final oauthState = uri.queryParameters['state'];
        final oauthIss = uri.queryParameters['iss'] ?? '';
        if (oauthError != null && oauthError.isNotEmpty) {
          _setState(_state.copyWith(
            isLoading: false,
            error: 'Google sign-in failed: $oauthError',
          ));
          try {
            replaceUrl(uri.path.isEmpty ? '/' : uri.path);
          } catch (_) {}
          return;
        }
        if (oauthCode != null &&
            oauthCode.isNotEmpty &&
            (oauthState == 'puls_google' ||
                oauthIss.contains('accounts.google.com'))) {
          final cleanRedirectUri = '${uri.scheme}://${uri.host}';
          try {
            replaceUrl(uri.path.isEmpty ? '/' : uri.path);
          } catch (_) {}
          _setState(_state.copyWith(isLoading: true, error: null));
          await _exchangeGoogleOAuthCode(oauthCode, cleanRedirectUri);
          return;
        }
      } catch (e) {
        debugPrint('[WalletService] OAuth URL parse error: $e');
      }
    }

    // 1b. Check saved direct_auth session FIRST (0ms localStorage read) so
    // returning users never block on a cross-origin /api/auth/session round-trip.
    Map<String, dynamic>? savedAuth;
    try {
      final raw = kvGet('direct_auth');
      if (raw != null && raw.isNotEmpty) {
        savedAuth = jsonDecode(raw) as Map<String, dynamic>?;
      }
    } catch (_) {}
    if (savedAuth != null && savedAuth['userId'] != null) {
      final userId = savedAuth['userId'] as String;
      // Hydrate last known wallet state immediately for instant Frame-1 UI.
      String? cachedWalletId;
      String? cachedAddr;
      String cachedBal = '0';
      try {
        final wsRaw = kvGet('wallet_state');
        if (wsRaw != null && wsRaw.isNotEmpty) {
          final ws = jsonDecode(wsRaw) as Map<String, dynamic>?;
          if (ws != null && ws['userId'] == userId) {
            cachedWalletId = ws['walletId'] as String?;
            cachedAddr = ws['walletAddress'] as String?;
            cachedBal = ws['usdcBalance'] as String? ?? '0';
          }
        }
      } catch (_) {}
      // Validate/refresh token BEFORE calling get-or-create so an expired
      // direct_auth token never fires a 401 on boot.
      final validToken = await _freshAccessToken();
      if (_disposed || epoch != _walletEpoch) return;
      if (validToken != null && validToken.isNotEmpty) {
        _setState(_state.copyWith(
          userId: userId,
          walletId: cachedWalletId,
          walletAddress: cachedAddr,
          usdcBalance: cachedBal,
          isLoading: cachedWalletId == null,
        ));
        _getOrCreateWallet(userId);
        return;
      } else {
        // Unrecoverable stale session — clear silently instead of looping 401s.
        kvRemove('direct_auth');
        kvRemove('wallet_state');
        savedAuth = null;
      }
    }

    // 2. Claim the one-time OAuth handoff cookie only when not already signed in.
    // Backend returns HTTP 200 { authenticated: false } when no cookie exists
    // (0 red 404 console errors).
    if (kIsWeb) {
      final session = await fetchSessionWithCookies('$_backendUrl/api/auth/session');
      if (_disposed || epoch != _walletEpoch) return;
      if (session != null) {
        final userId = session['userId'] as String?;
        final token = session['token'] as String? ?? '';
        if (userId != null && userId.isNotEmpty && token.isNotEmpty) {
          final data = {
            'userId': userId,
            'token': token,
          };
          kvSet('direct_auth', jsonEncode(data));
          _setState(_state.copyWith(userId: userId, isLoading: true));
          _getOrCreateWallet(userId);
          return;
        }
      }
    }

    // 3. Fallback to Supabase auth listener
    try {
      _supabase.auth.onAuthStateChange.listen((data) {
        if (_disposed) return;
        if (data.session != null && _state.userId == null) {
          try {
            kvSet('direct_auth', jsonEncode({
              'userId': data.session!.user.id,
              'token': data.session!.accessToken,
            }));
          } catch (_) {}
          _onSignedIn(data.session!.user);
        } else if (data.session == null && !_state.isExternalWallet && savedAuth == null) {
          _refreshTimer?.cancel();
          _state = const WalletState();
          notifyListeners();
        }
      });
      final existing = _supabase.auth.currentSession;
      if (existing != null && !_state.isExternalWallet) {
        try {
          kvSet('direct_auth', jsonEncode({
            'userId': existing.user.id,
            'token': existing.accessToken,
          }));
        } catch (_) {}
        _onSignedIn(existing.user);
      }
    } catch (e) {
      debugPrint('[WalletService] Supabase auth init error: $e');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _walletEpoch++;
    _externalConnectRequest++;
    ArcNetworkController.instance.removeListener(_onArcNetworkChanged);
    _refreshTimer?.cancel();
    _client.close();
    tradeSignal.dispose();
    super.dispose();
  }

  void _startPeriodicRefresh() {
    if (_disposed) return;
    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(
        Duration(seconds: _state.isExternalWallet ? 5 : 30),
        (_) => refreshBalance());
  }

  // ── Auth ──────────────────────────────────────────────────────────────────

  Future<void> _exchangeGoogleOAuthCode(String code, String redirectUri) async {
    final epoch = _walletEpoch;
    try {
      final res = await _client
          .post(
            Uri.parse('$_backendUrl/api/auth/google/exchange'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'code': code,
              'redirectUri': redirectUri,
            }),
          )
          .timeout(const Duration(seconds: 20));
      final decoded = jsonDecode(res.body);
      if (_disposed || epoch != _walletEpoch || _state.isExternalWallet) return;
      if (res.statusCode != 200 || decoded is! Map) {
        final msg = (decoded is Map ? decoded['error'] : null)?.toString() ??
            'Google sign-in exchange failed (HTTP ${res.statusCode})';
        _setState(_state.copyWith(isLoading: false, error: msg));
        return;
      }
      final userId = decoded['userId']?.toString() ?? '';
      final token = decoded['token']?.toString() ?? '';
      if (userId.isEmpty || token.isEmpty) {
        _setState(_state.copyWith(
          isLoading: false,
          error: 'Google sign-in returned incomplete session.',
        ));
        return;
      }
      kvSet('direct_auth', jsonEncode({'userId': userId, 'token': token}));
      _setState(_state.copyWith(userId: userId, isLoading: true));
      trackEvent('signed_in', {'method': 'google'});
      await _getOrCreateWallet(userId);
    } catch (e) {
      debugPrint('[WalletService] Google OAuth code exchange failed: $e');
      if (_disposed || epoch != _walletEpoch || _state.isExternalWallet) return;
      _setState(_state.copyWith(isLoading: false, error: e.toString()));
    }
  }

  Future<void> signInWithGoogle() async {
    _setState(_state.copyWith(isLoading: true, error: null));
    // Funnel event: a user clicked "Sign in with Google" (the start of the
    // sign-in flow). Paired with `signed_in` below, this measures the
    // drop-off between clicking sign-in and actually completing it (users
    // who close the OAuth popup, deny permissions, etc.).
    trackEvent('sign_in_started', {'method': 'google'});
    try {
      if (kIsWeb) {
        // Direct backend Google OAuth flow (bypasses Supabase egress restrictions)
        redirectToWebUrl('https://puls-api.mercenta.xyz/api/auth/google');
      } else {
        await _supabase.auth.signInWithOAuth(
          OAuthProvider.google,
          redirectTo: 'io.supabase.puls://login-callback',
        );
      }
    } catch (e) {
      _setState(_state.copyWith(isLoading: false, error: e.toString()));
    }
  }

  Future<void> signOut() async {
    _walletEpoch++;
    _externalConnectRequest++;
    kvRemove('direct_auth');
    kvRemove('wallet_state');
    if (_state.isExternalWallet) {
      web3.disconnectBrowserWallet();
    } else {
      try { await _supabase.auth.signOut(); } catch (_) {}
    }
    _refreshTimer?.cancel();
    _state = const WalletState();
    notifyListeners();
  }

  // ── External wallet (MetaMask) ────────────────────────────────────────────

  /// Connect an external browser wallet (MetaMask, etc.)
  Future<void> signInWithExternalWallet() async {
    if (!kIsWeb && _externalConnector == null) {
      _setState(_state.copyWith(error: 'Open the PULS web app in a browser with a wallet extension.'));
      return;
    }
    final request = ++_externalConnectRequest;
    final chainId = ArcNetworkController.instance.chainId;
    _setState(_state.copyWith(isLoading: true, error: null));
    try {
      final result = await (_externalConnector?.call(chainId) ??
          web3.connectBrowserWallet(chainId: chainId));
      if (request != _externalConnectRequest || chainId != ArcNetworkController.instance.chainId) return;
      if (result.error != null) {
        _setState(_state.copyWith(isLoading: false, error: result.error));
        return;
      }
      final address = result.address;
      if (address == null ||
          !RegExp(r'^0x[0-9a-fA-F]{40}$').hasMatch(address)) {
        throw StateError('No wallet account selected.');
      }
      final userId = 'eth_$address';
      _walletEpoch++;
      _setState(WalletState(
        userId: userId,
        walletAddress: address,
        usdcBalance: '—',
        isExternalWallet: true,
        isLoading: false,
      ));
      // Notify backend to register external wallet & update user traction stats immediately
      _post('/api/wallet/connect-external', {
        'address': address,
        'userId': userId,
      }).catchError((e) {
        debugPrint('[WalletService] connect-external non-critical error: $e');
        return <String, dynamic>{};
      });
      // Fetch balance from chain
      await _fetchBalanceFromChain(address);
      _startPeriodicRefresh();
    } catch (e) {
      if (request == _externalConnectRequest) {
        _setState(_state.copyWith(isLoading: false, error: e.toString()));
      }
    }
  }

  /// Whether a browser wallet (MetaMask) is available.
  bool get hasBrowserWalletAvailable => kIsWeb && web3.hasBrowserWallet();

  void _onSignedIn(User user) {
    if (_disposed || _state.isExternalWallet) return;
    _walletEpoch++;
    final userId = 'supabase_${user.id}';
    _setState(_state.copyWith(userId: userId, isLoading: true));
    // Funnel event: the user actually completed sign-in (the OAuth round-trip
    // succeeded and Supabase restored a session). Paired with `sign_in_started`
    // above, this measures the drop-off between clicking sign-in and completing
    // it — the most common leak in OAuth flows.
    trackEvent('signed_in', {'method': 'google'});
    _getOrCreateWallet(userId);
  }

  // ── Wallet — auto-created by backend, no WebView needed ───────────────────

  Future<void> _getOrCreateWallet(String userId) async {
    final epoch = _walletEpoch;
    bool isCurrent() => !_disposed && epoch == _walletEpoch &&
        !_state.isExternalWallet && _state.userId == userId;
    if (!isCurrent()) return;
    try {
      final res = await _post('/api/wallet/get-or-create', {'userId': userId});
      if (!isCurrent()) return;
      final walletId = res['walletId'] as String;
      final address = res['address'] as String? ?? '';
      final balance = res['usdcBalance'] as String? ?? '0';
      try {
        kvSet('wallet_state', jsonEncode({
          'userId': userId,
          'walletId': walletId,
          'walletAddress': address,
          'usdcBalance': balance,
        }));
      } catch (_) {}
      _setState(_state.copyWith(
        walletId: walletId,
        walletAddress: address,
        usdcBalance: balance,
        isLoading: false,
      ));
      if (address.isNotEmpty) {
        _fetchBalanceFromChain(address);
      } else {
        debugPrint('[Puls] wallet address empty from backend, balance: $balance');
      }
      _startPeriodicRefresh();
      // Fire-and-forget: if this user arrived via a friend's ?ref= link, attribute
      // the referral now that they have a verified account + wallet.
      _maybeClaimReferral();
    } catch (e) {
      if (!isCurrent()) return;
      debugPrint('[Puls] get-or-create error: $e');
      final msg = e.toString().toLowerCase();
      if (msg.contains('unauthorized') || msg.contains('401')) {
        // Stale/revoked credentials: reset cleanly so the app never loops 401s.
        kvRemove('direct_auth');
        kvRemove('wallet_state');
        _refreshTimer?.cancel();
        _setState(const WalletState());
        return;
      }
      _setState(_state.copyWith(isLoading: false, error: e.toString()));
    }
  }

  /// Attribute a pending referral (captured from a `?ref=CODE` link at startup)
  /// once the user has a verified account. Idempotent server-side — claiming
  /// twice, self-referring, or using a bad code all fail harmlessly. We clear
  /// the stored code afterward either way so it never retries in a loop.
  /// External (web3 guest) wallets are read-only server-side, so skip them.
  Future<void> _maybeClaimReferral() async {
    final userId = _state.userId;
    if (userId == null || !userId.startsWith('supabase_')) return;
    final code = kvGet('puls_ref');
    if (code == null || code.isEmpty) return;
    try {
      await _post('/api/referrals/claim', {'userId': userId, 'code': code});
    } catch (_) {
      // Invalid / self / already-claimed — nothing to do.
    } finally {
      kvRemove('puls_ref');
    }
  }

  Future<void> refreshBalance() async {
    if (_state.userId == null) return;
    if (_state.isExternalWallet) {
      await _refreshExternalBalance();
      return;
    }
    if (_state.walletAddress != null && _state.walletAddress!.isNotEmpty) {
      await _fetchBalanceFromChain(_state.walletAddress!);
      return;
    }
    // No address yet — reload wallet info from backend
    await reloadWallet();
  }

  /// Re-fetches wallet info from backend (address + balance).
  Future<void> reloadWallet() async {
    if (_state.isExternalWallet) { await _refreshExternalBalance(); return; }
    final userId = _state.userId;
    final epoch = _walletEpoch;
    if (userId == null) return;
    try {
      final res = await _post('/api/wallet/get-or-create', {'userId': userId});
      if (_disposed || epoch != _walletEpoch || _state.isExternalWallet || _state.userId != userId) return;
      final address = res['address'] as String? ?? '';
      _setState(_state.copyWith(
        walletId: res['walletId'] as String? ?? _state.walletId,
        walletAddress: address.isNotEmpty ? address : _state.walletAddress,
        usdcBalance: res['usdcBalance'] as String? ?? _state.usdcBalance,
        isLoading: false,
      ));
      if (address.isNotEmpty) _fetchBalanceFromChain(address);
    } catch (e) {
      debugPrint('[Puls] reloadWallet failed: $e');
    }
  }

  /// ── Puls Invest (agent sponsorship) via the gasless SCA wallet ────────────

  /// Invest `amountUsdc` into an agent. The backend transfers USDC from this
  /// user's Circle SCA wallet to the treasury and credits the investment.
  /// Returns { ok, agent, invested, pool, payment, note }.
  Future<Map<String, dynamic>> investInAgent(String agentId, double amountUsdc) {
    final userId = _state.userId;
    if (userId == null) throw Exception('Sign in with Google to invest');
    return _post('/api/invest/$agentId', {
      'userId': userId,
      'amountUsdc': amountUsdc.toStringAsFixed(2),
    }, timeout: const Duration(seconds: 45));
  }

  /// Withdraw the claimable share from an agent. The backend pays out from
  /// the treasury to this user's SCA wallet (no wallet signature needed).
  /// Returns { ok, agentId, investor, amountUsdc, txHash, claimableAfter }.
  Future<Map<String, dynamic>> withdrawFromAgent(String agentId) {
    final userId = _state.userId;
    final address = _state.walletAddress;
    if (userId == null) throw Exception('Sign in with Google to withdraw');
    if (address == null || address.isEmpty) throw Exception('No wallet address');
    return _post('/api/invest/withdraw', {
      'userId': userId,
      'agentId': agentId,
      'address': address,
    }, timeout: const Duration(seconds: 45));
  }

  /// Reads USDC balance directly from Arc Testnet via eth_call — no backend needed.
  Future<void> _fetchBalanceFromChain(String address) async {
    if (_state.isExternalWallet) {
      await _refreshExternalBalance();
      return;
    }
    final epoch = _walletEpoch;
    final userId = _state.userId;
    bool isCurrent() => !_disposed && epoch == _walletEpoch &&
        !_state.isExternalWallet && _state.userId == userId &&
        _state.walletAddress?.toLowerCase() == address.toLowerCase();
    const publicRpc = 'https://rpc.testnet.arc.network';
    const usdc = '0x3600000000000000000000000000000000000000';
    final padded = address.toLowerCase().replaceFirst('0x', '').padLeft(64, '0');
    final data = '0x70a08231$padded';
    try {
      // Try backend RPC Proxy first (which hides credentials and supports CORS on web)
      try {
        const proxyUrl = '$_backendUrl/api/rpc-proxy';
        final res = await _client.post(
          Uri.parse(proxyUrl),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'jsonrpc': '2.0',
            'method': 'eth_call',
            'params': [{'to': usdc, 'data': data}, 'latest'],
            'id': 1,
          }),
        ).timeout(const Duration(seconds: 4));
        if (!isCurrent()) return;
        final result = (jsonDecode(res.body) as Map)['result'] as String?;
        if (result != null && result.length >= 2) {
          final raw = BigInt.tryParse(result.replaceFirst('0x', ''), radix: 16) ?? BigInt.zero;
          final balance = raw / BigInt.from(1000000);
          _setState(_state.copyWith(usdcBalance: balance.toStringAsFixed(2)));
          return;
        }
      } catch (e) {
        debugPrint('[Puls] RPC proxy balance fetch failed: $e');
      }

      // Fallback to public RPC with retry — only on native (web is always
      // CORS-blocked against third-party RPCs, backend endpoint is the fallback)
      if (!kIsWeb) {
        for (int attempt = 0; attempt < 2; attempt++) {
          if (!isCurrent()) return;
          try {
            final res = await _client.post(
              Uri.parse(publicRpc),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'jsonrpc': '2.0',
                'method': 'eth_call',
                'params': [{'to': usdc, 'data': data}, 'latest'],
                'id': 1,
              }),
            ).timeout(const Duration(seconds: 8));
            if (!isCurrent()) return;
            final result = (jsonDecode(res.body) as Map)['result'] as String?;
            if (result != null && result.length >= 2) {
              final raw = BigInt.tryParse(result.replaceFirst('0x', ''), radix: 16) ?? BigInt.zero;
              final balance = raw / BigInt.from(1000000);
              _setState(_state.copyWith(usdcBalance: balance.toStringAsFixed(2)));
              return;
            }
            break; // got a response but no usable result — don't retry
          } catch (e) {
            debugPrint('[Puls] Public RPC attempt ${attempt + 1} failed: $e');
            if (attempt == 0) await Future.delayed(const Duration(seconds: 2));
          }
        }
      }
    } catch (e) {
      if (!isCurrent()) return;
      debugPrint('[Puls] chain balance error: $e');
      // Fallback to backend balance endpoint
      try {
        if (_state.userId != null) {
          final res = await _get('/api/wallet/balance', {'userId': _state.userId!});
          if (!isCurrent()) return;
          _setState(_state.copyWith(
            usdcBalance: res['usdcBalance'] as String? ?? _state.usdcBalance,
          ));
        }
      } catch (e) {
        debugPrint('[Puls] backend balance fallback failed: $e');
      }
    }
  }

  Future<void> _refreshExternalBalance() async {
    final request = ++_externalBalanceRequest;
    final epoch = _walletEpoch;
    final network = ArcNetworkController.instance;
    final chainId = network.chainId;
    final snapshot = await (_externalReader?.call(chainId) ??
        web3.getBrowserWalletSnapshot(chainId));
    if (_disposed || request != _externalBalanceRequest || epoch != _walletEpoch || !_state.isExternalWallet || chainId != network.chainId) return;
    final address = snapshot.address;
    if (address == null && snapshot.error == null) {
      _refreshTimer?.cancel();
      _setState(const WalletState());
      return;
    }
    if (snapshot.error != null || snapshot.chainId != chainId) {
      _setState(WalletState(
        userId: address == null ? _state.userId : 'eth_$address',
        walletAddress: address ?? _state.walletAddress,
        isExternalWallet: true,
        usdcBalance: '—',
        error: snapshot.error ?? 'Reconnect your wallet.',
      ));
      return;
    }
    final raw = BigInt.tryParse(snapshot.microUsdc ?? '');
    if (raw == null || address == null) return;
    final padded = raw.toString().padLeft(7, '0');
    final balance =
        '${padded.substring(0, padded.length - 6)}.${padded.substring(padded.length - 6)}';
    _setState(WalletState(
      userId: 'eth_$address',
      walletAddress: address,
      isExternalWallet: true,
      usdcBalance: balance,
      balanceChainId: chainId,
    ));
  }

  // ── Trade ─────────────────────────────────────────────────────────────────

  // A confirmed wallet transaction remains successful if indexing is offline.
  // The backend can reconcile the immutable transaction hash afterwards.
  Future<void> _saveExternalTrade(Map<String, dynamic> trade) async {
    try {
      await _post('/api/trade/save-external', trade);
    } catch (_) {
      debugPrint('[Puls] Confirmed wallet transaction awaiting portfolio sync.');
    }
  }

  /// Fire-and-forget: deploy the market's on-chain LMSR contract ahead of a
  /// trade (e.g. when its detail screen opens) so the user's first buy/sell
  /// doesn't wait on a cold deploy. Server-side no-op if already deployed.
  void prewarmMarket(String slug, int deadline) {
    if (slug.isEmpty) return;
    _post('/api/market/activate', {'slug': slug, 'deadline': deadline})
        .then((_) {}, onError: (_) {});
  }

  Future<Map<String, dynamic>> buyPosition({
    required bool isYes,
    required double usdcAmount,
    required String question,
    required String slug,
    required int deadline,
    double entryPrice = 0.5,
    String? contractAddress,
  }) async {
    if (_state.userId == null) throw Exception('Not signed in');
    if (!_state.hasWallet) throw Exception('No wallet');

    if (!usdcAmount.isFinite || usdcAmount <= 0) {
      throw const FormatException('Enter a positive USDC amount.');
    }

    // Optimistic balance update: subtract transaction amount immediately (1ms UI response)
    final currentVal = double.tryParse(_state.usdcBalance) ?? 0.0;
    final newVal = (currentVal - usdcAmount).clamp(0.0, double.infinity);
    _setState(_state.copyWith(usdcBalance: newVal.toStringAsFixed(2)));

    try {
      if (_state.isExternalWallet) {
        String addr = contractAddress ?? '';
        if (addr.isEmpty) {
          final activateRes = await _post('/api/market/activate', {
            'slug': slug,
            'deadline': deadline,
          });
          addr = activateRes['contractAddress'] as String? ?? '';
          if (addr.isEmpty) {
            throw Exception('Failed to activate prediction market contract');
          }
        }
        await verifyLegacyMarketAddress(addr, client: _client);
        final web3Res = await web3.buyPositionOnChain(isYes, usdcAmount, addr,
            expectedAddress: _state.walletAddress);
        if (web3Res.error != null) throw Exception(web3Res.error!);

        final txHash = web3Res.txHash!;
        await _saveExternalTrade({
          'userId': _state.userId!,
          'side': isYes ? 'YES' : 'NO',
          'usdcAmount': usdcAmount.toStringAsFixed(6),
          'entryPrice': entryPrice.toStringAsFixed(4),
          'question': question,
          'txHash': txHash,
          'marketId': addr,
        });

        notifyTrade();
        return {'txId': txHash, 'state': 'COMPLETE'};
      }

      // Cold markets deploy their LMSR contract on-chain inside this request
      // (several seconds), so give the first trade a generous timeout — a 15s
      // cap was causing a "Future not completed" error on the first buy.
      final res = await _post(
          '/api/trade/buy',
          {
            'userId': _state.userId!,
            'side': isYes ? 'YES' : 'NO',
            'usdcAmount': usdcAmount.toStringAsFixed(6),
            'question': question,
            'entryPrice': entryPrice.toStringAsFixed(4),
            'slug': slug,
            'deadline': deadline,
          },
          timeout: contractAddress == null
              ? const Duration(seconds: 75)
              : const Duration(seconds: 30));

      // Trigger a sync in the background immediately
      refreshBalance();
      // Instant portfolio update: the trade row already exists server-side, so
      // listeners (portfolio) can show the position right away and then poll it
      // from pending -> confirmed without a page reload.
      notifyTrade();
      return res;
    } catch (e) {
      // Revert optimistic update on failure by fetching real balance
      refreshBalance();
      rethrow;
    }
  }

  Future<Map<String, dynamic>> sellPosition({
    required bool isYes,
    required double shares,
    required String question,
    required String slug,
    required int deadline,
    double entryPrice = 0.5,
    String? contractAddress,
    String owner = 'user',
  }) async {
    if (_state.userId == null) throw Exception('Not signed in');
    if (!_state.hasWallet) throw Exception('No wallet');

    if (!shares.isFinite || shares <= 0) {
      throw const FormatException('Enter a positive share amount.');
    }

    // Agent-bought positions are held by the user's AI-agent (MPC) wallet, so they
    // must be sold server-side from that wallet — never via the browser wallet.
    final isAgentPosition = owner == 'agent';

    // Optimistic balance update: estimate payout based on entryPrice (1ms UI update)
    final currentVal = double.tryParse(_state.usdcBalance) ?? 0.0;
    final estimatedPayout = shares * entryPrice;
    final newVal = currentVal + estimatedPayout;
    _setState(_state.copyWith(usdcBalance: newVal.toStringAsFixed(2)));

    try {
      final safeShares = (shares * 1000000).floor() / 1000000.0;
      final sendShares = safeShares > 0 ? safeShares : shares;

      if (_state.isExternalWallet && !isAgentPosition) {
        String addr = contractAddress ?? '';
        if (addr.isEmpty) {
          final activateRes = await _post('/api/market/activate', {
            'slug': slug,
            'deadline': deadline,
          });
          addr = activateRes['contractAddress'] as String? ?? '';
          if (addr.isEmpty) {
            throw Exception('Failed to retrieve contract address for selling');
          }
        }
        await verifyLegacyMarketAddress(addr, client: _client);
        final web3Res = await web3.sellPositionOnChain(isYes, sendShares, addr,
            expectedAddress: _state.walletAddress);
        if (web3Res.error != null) throw Exception(web3Res.error!);

        final txHash = web3Res.txHash!;
        final estimatedPayout = sendShares * entryPrice;
        await _saveExternalTrade({
          'userId': _state.userId!,
          'side': isYes ? 'YES' : 'NO',
          'usdcAmount': (-estimatedPayout).toStringAsFixed(
              6), // Estimated USDC payout (reconciled by webhook)
          'entryPrice': entryPrice.toStringAsFixed(4),
          'question': question,
          'txHash': txHash,
          'marketId': addr,
        });

        notifyTrade();
        return {'txId': txHash, 'state': 'COMPLETE'};
      }

      final res = await _post(
          '/api/trade/sell',
          {
            'userId': _state.userId!,
            'side': isYes ? 'YES' : 'NO',
            'shares': sendShares.toStringAsFixed(6),
            'question': question,
            'entryPrice': entryPrice.toStringAsFixed(4),
            'slug': slug,
            'deadline': deadline,
            'owner': owner,
            if (contractAddress != null && contractAddress.isNotEmpty)
              'contractAddress': contractAddress,
          },
          timeout: const Duration(seconds: 40));

      notifyTrade();
      return res;
    } catch (e) {
      // Revert optimistic update on failure by fetching real balance
      refreshBalance();
      rethrow;
    }
  }

  /// Resolve the caller's currently held open shares on a market (for Sell preview when opened from Feed/Detail).
  Future<double?> getHeldSharesForMarket({
    required String slug,
    String? contractAddress,
    required bool isYes,
    String owner = 'user',
  }) async {
    final uid = _state.userId;
    if (uid == null || !_state.hasWallet) return null;
    try {
      final data = await _get('/api/portfolio', {'userId': uid});
      final positions = (data['positions'] as List?) ?? const [];
      final targetSide = isYes ? 'YES' : 'NO';
      final caLow = contractAddress?.trim().toLowerCase();
      double total = 0.0;
      for (final raw in positions) {
        if (raw is! Map) continue;
        if ((raw['resolved'] as bool? ?? false) ||
            (raw['isExpired'] as bool? ?? false)) {
          continue;
        }
        final posSide = (raw['side'] as String? ?? '').toUpperCase();
        if (posSide != targetSide) continue;
        final posOwner = (raw['owner'] as String? ?? 'user');
        if (posOwner != owner) continue;
        final st = (raw['state'] as String? ?? '');
        if (st == 'FAILED' || st == 'DENIED' || st == 'CANCELLED') continue;
        final posSlug = raw['slug'] as String? ?? '';
        final posAddr =
            ((raw['contractAddress'] ?? raw['marketId']) as String? ?? '')
                .trim()
                .toLowerCase();
        final matches =
            (caLow != null && caLow.isNotEmpty && posAddr == caLow) ||
                (slug.isNotEmpty && posSlug == slug);
        if (!matches) continue;
        total += (raw['shares'] as num?)?.toDouble() ?? 0.0;
      }
      return total;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> claimWinnings(
      {String? contractAddress, String? slug}) async {
    if (_state.userId == null) throw Exception('Not signed in');

    if (_state.isExternalWallet) {
      if (contractAddress == null || contractAddress.isEmpty) {
        throw Exception('Market contract address not available');
      }
      final addr = contractAddress;
      await verifyLegacyMarketAddress(addr, client: _client);
      final web3Res =
          await web3.claimOnChain(addr, expectedAddress: _state.walletAddress);
      if (web3Res.error != null) throw Exception(web3Res.error!);

      final txHash = web3Res.txHash!;
      await _saveExternalTrade({
        'userId': _state.userId!,
        'side': 'CLAIM',
        'usdcAmount': '0',
        'entryPrice': '0',
        'question': 'Claim Winnings',
        'txHash': txHash,
        'marketId': addr,
      });

      notifyTrade();
      return {'txId': txHash, 'state': 'COMPLETE'};
    }

    final res = await _post('/api/trade/claim', {
      'userId': _state.userId!,
      'slug': slug ?? '',
      if (contractAddress != null && contractAddress.isNotEmpty)
        'contractAddress': contractAddress,
    });
    // Refresh immediately + again after 8s for on-chain confirmation
    notifyTrade();
    Future.delayed(const Duration(seconds: 8), refreshBalance);
    return res;
  }

  // ── Profiles & Leaderboard ────────────────────────────────────────────────

  Future<List<dynamic>> getLeaderboard(
      {String sort = 'pnl', int limit = 50, String type = 'all'}) async {
    return _cachedRead<List<dynamic>>(
      'lb:$sort:$limit:$type',
      const Duration(seconds: 15),
      () async {
        final uri = Uri.parse('$backendUrl/api/leaderboard').replace(queryParameters: {
          'sort': sort,
          'limit': limit.toString(),
          'type': type,
        });
        final res = await _client.get(uri).timeout(const Duration(seconds: 10));
        if (res.statusCode != 200) {
          final data = jsonDecode(res.body) as Map<String, dynamic>;
          throw Exception(data['error'] ?? 'Failed to load leaderboard');
        }
        final decoded = jsonDecode(res.body);
        return decoded is List ? decoded : [];
      },
    );
  }

  Future<Map<String, dynamic>> getUserProfile(String userId) async {
    final headers = <String, String>{};
    final session = _supabase.auth.currentSession;
    if (session != null) {
      headers['Authorization'] = 'Bearer ${session.accessToken}';
    }
    final uri = Uri.parse('$backendUrl/api/profile/$userId');
    final res = await _client.get(uri, headers: headers).timeout(const Duration(seconds: 10));
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) throw Exception(data['error'] ?? 'Failed to load profile');
    return data;
  }

  /// My referral code, share link, and who I've invited.
  /// Sends userId explicitly: the auth middleware can't reliably inject
  /// req.query.userId on GET requests, so without this the server inserts a
  /// null user_id and 500s. `_get` also attaches a fresh token (cold-load safe).
  Future<Map<String, dynamic>> getReferralInfo() async {
    return _get('/api/referrals/me', {
      if (_state.userId != null) 'userId': _state.userId!,
    });
  }

  /// Generate a Puls API key (for the Puls CLI / programmatic access). The raw
  /// `pk_live_…` key is returned ONCE — surface it immediately for copying.
  Future<Map<String, dynamic>> generateApiKey({String? label}) async {
    return _post('/api/keys/generate', {
      if (_state.userId != null) 'userId': _state.userId!,
      if (label != null && label.isNotEmpty) 'label': label,
    });
  }

  /// List my API keys (prefix + metadata only; never the raw key). Sends userId
  /// explicitly (GET query injection isn't reliable server-side).
  Future<List<dynamic>> listApiKeys() async {
    final r = await _get('/api/keys', {
      if (_state.userId != null) 'userId': _state.userId!,
    });
    return r['keys'] as List<dynamic>? ?? const [];
  }

  /// Revoke one of my API keys.
  Future<void> revokeApiKey(String id) async {
    await _post('/api/keys/revoke', {
      if (_state.userId != null) 'userId': _state.userId!,
      'id': id,
    });
  }

  // ── Copy-trade ────────────────────────────────────────────────────────────

  /// Whether the signed-in user is currently copying [leaderUserId].
  /// Returns { following: bool, maxPerTradeUsdc: num?, live: bool }.
  Future<Map<String, dynamic>> getCopyStatus(String leaderUserId) async {
    final headers = <String, String>{};
    final session = _supabase.auth.currentSession;
    if (session != null) {
      headers['Authorization'] = 'Bearer ${session.accessToken}';
    }
    final uri = Uri.parse('$backendUrl/api/copy/status').replace(queryParameters: {
      if (_state.userId != null) 'userId': _state.userId!,
      'leaderUserId': leaderUserId,
    });
    final res = await _client.get(uri, headers: headers).timeout(const Duration(seconds: 10));
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) throw Exception(data['error'] ?? 'Failed to load copy status');
    return data;
  }

  /// Start copying [leaderUserId] with a per-trade USDC spend cap.
  Future<void> copyFollow(String leaderUserId, double maxPerTradeUsdc) async {
    if (_state.userId == null) throw Exception('Not signed in');
    await _post('/api/copy/follow', {
      'userId': _state.userId!,
      'leaderUserId': leaderUserId,
      'maxPerTradeUsdc': maxPerTradeUsdc,
    });
  }

  /// Stop copying [leaderUserId].
  Future<void> copyUnfollow(String leaderUserId) async {
    if (_state.userId == null) throw Exception('Not signed in');
    await _post('/api/copy/unfollow', {
      'userId': _state.userId!,
      'leaderUserId': leaderUserId,
    });
  }

  // ── Alpha paid-analysis ─────────────────────────────────────────────────

  /// List premium forecasts. Teaser only; annotates which the user unlocked.
  /// Returns { signals: [...], live: bool, seller }.
  Future<Map<String, dynamic>> getAlphaList() async {
    final headers = <String, String>{};
    final session = _supabase.auth.currentSession;
    if (session != null) {
      headers['Authorization'] = 'Bearer ${session.accessToken}';
    }
    final uri = Uri.parse('$backendUrl/api/alpha/list').replace(queryParameters: {
      if (_state.userId != null) 'userId': _state.userId!,
    });
    final res = await _client.get(uri, headers: headers).timeout(const Duration(seconds: 10));
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) throw Exception(data['error'] ?? 'Failed to load alpha');
    return data;
  }

  /// Full thesis for one signal (only if unlocked). Returns { locked, signal }.
  /// 402 (locked) is returned as data, not thrown.
  Future<Map<String, dynamic>> getAlphaSignal(String id) async {
    final headers = <String, String>{};
    final session = _supabase.auth.currentSession;
    if (session != null) {
      headers['Authorization'] = 'Bearer ${session.accessToken}';
    }
    final uri = Uri.parse('$backendUrl/api/alpha/$id').replace(queryParameters: {
      if (_state.userId != null) 'userId': _state.userId!,
    });
    final res = await _client.get(uri, headers: headers).timeout(const Duration(seconds: 10));
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  /// Unlock a signal — pays the creator a per-read USDC micro-fee.
  /// Returns { ok, live?, alreadyUnlocked?, signal, receipt? }.
  Future<Map<String, dynamic>> unlockAlpha(String id) async {
    if (_state.userId == null) throw Exception('Not signed in');
    return _post('/api/alpha/$id/unlock', {'userId': _state.userId!}, timeout: const Duration(seconds: 30));
  }

  // ── Creator Signals (full creator-economy content layer) ─────────────────

  /// Persistent viewer id for anonymous/judge x402 Signal unlocks (so paying
  /// unlocks only the bought signal while other signals remain sealed).
  String get guestViewerId {
    const key = 'puls_guest_viewer_id';
    final existing = kvGet(key);
    if (existing != null && existing.length >= 10) return existing;
    final rng = math.Random.secure();
    final suffix = List.generate(12, (_) => rng.nextInt(36).toRadixString(36)).join();
    final created = 'guest_$suffix';
    kvSet(key, created);
    return created;
  }

  /// List signals. Pass [creatorUserId] for a creator's signals (your own =
  /// drafts + analytics + thesis; others = published teasers). Returns the raw
  /// { signals: [...], live } map.
  Future<Map<String, dynamic>> getSignals({String? creatorUserId}) async {
    final key = 'signals:${_state.userId ?? ''}:${creatorUserId ?? ''}';
    return _cachedRead<Map<String, dynamic>>(
      key,
      const Duration(seconds: 10),
      () => _get(
        '/api/signals',
        {
          if (_state.userId != null) 'userId': _state.userId!,
          'guestViewerId': guestViewerId,
          if (creatorUserId != null) 'creatorUserId': creatorUserId,
        },
        authRequired: false,
      ),
    );
  }

  /// The autonomous agent swarm roster (names, brains, balances, decisions).
  Future<Map<String, dynamic>> getAgentRoster() async {
    if (!ArcNetworkController.instance.isTestnet) {
      return const {'enabled': false, 'agents': []};
    }
    return _cachedRead<Map<String, dynamic>>(
      'roster',
      const Duration(seconds: 15),
      () async {
        final agents = await fetchLiveTestnetAgents(_client);
        return {'enabled': agents.isNotEmpty, 'agents': agents};
      },
    );
  }

  /// Unified AI Colony feed — every swarm agent's actions, newest first.
  Future<Map<String, dynamic>> getColonyFeed({int limit = 40}) async {
    return _cachedRead<Map<String, dynamic>>(
      'colony:$limit',
      const Duration(seconds: 10),
      () => _get('/api/agents/feed', {'limit': '$limit'}, authRequired: false),
    );
  }

  /// AI Oracle Panel — swarm consensus vs crowd (Polymarket) for a market.
  Future<Map<String, dynamic>> getOracle(String slug) async {
    return _get('/api/oracle/$slug', const {}, authRequired: false);
  }

  /// AI predict-to-predict correlations for a market.
  Future<Map<String, dynamic>> getOracleCorrelations(String slug) async {
    return _get('/api/oracle/correlations/$slug', const {}, authRequired: false);
  }

  /// Ask an agent to defend a side of a market with live sources.
  Future<Map<String, dynamic>> askAgent({
    required String slug,
    String? question,
    String? side,
    String? agentName,
  }) async {
    return _post('/api/oracle/ask', {
      if (_state.userId != null) 'userId': _state.userId!,
      'slug': slug,
      if (question != null) 'question': question,
      if (side != null) 'side': side,
      if (agentName != null) 'agentName': agentName,
    }, timeout: const Duration(seconds: 35));
  }

  /// Chat directly with an agent.
  Future<Map<String, dynamic>> chatWithAgent({
    required String agentKey,
    required String message,
  }) async {
    if (_state.userId == null) throw Exception('Not signed in');
    return _post('/api/agents/chat', {
      'userId': _state.userId!,
      'agentKey': agentKey,
      'message': message,
    }, timeout: const Duration(seconds: 45));
  }

  /// Blog feed — posts by humans + AI agents (public).
  Future<Map<String, dynamic>> getBlogPosts(
      {String? tag, String? author, int limit = 30, int offset = 0}) async {
    return _get(
      '/api/blog',
      {
        'limit': '$limit',
        if (offset > 0) 'offset': '$offset',
        if (tag != null && tag.isNotEmpty) 'tag': tag,
        if (author != null && author.isNotEmpty) 'author': author,
      },
      authRequired: false,
    );
  }

  /// A single blog post with full markdown body (counts a view).
  Future<Map<String, dynamic>> getBlogPost(String id) async {
    return _get('/api/blog/$id', const {}, authRequired: false);
  }

  /// Publish a blog post (verified users). Body is markdown.
  Future<Map<String, dynamic>> createBlogPost({
    required String title,
    required String body,
    String? excerpt,
    String? coverUrl,
    List<String>? tags,
  }) async {
    if (_state.userId == null) throw Exception('Not signed in');
    return _post('/api/blog', {
      'userId': _state.userId!,
      'title': title,
      'body': body,
      if (excerpt != null) 'excerpt': excerpt,
      if (coverUrl != null) 'coverUrl': coverUrl,
      if (tags != null) 'tags': tags,
    }, timeout: const Duration(seconds: 20));
  }

  /// Points/XP summary for the signed-in user (level, XP, streak).
  Future<Map<String, dynamic>> getPoints() async {
    return _get('/api/points/me', {
      if (_state.userId != null) 'userId': _state.userId!,
    });
  }

  /// Onboarding + daily quests with this user's status.
  Future<Map<String, dynamic>> getQuests() async {
    return _get('/api/quests', {
      if (_state.userId != null) 'userId': _state.userId!,
    });
  }

  /// Claim a completed quest (server re-validates). Returns { ok, awarded, points }.
  Future<Map<String, dynamic>> claimQuest(String questKey) async {
    return _post('/api/quests/claim', {
      'userId': _state.userId,
      'quest_key': questKey,
    });
  }

  /// Batch-claim every resolved+won+unclaimed position. Returns { ok, claimed }.
  Future<Map<String, dynamic>> claimAllWinnings() async {
    if (_state.isExternalWallet) {
      // Web3 users: they need to claim individually on-chain via MetaMask.
      // The frontend should call claimWinnings() per market, not claim-all.
      // Return empty so the UI doesn't crash.
      return {'ok': true, 'claimed': 0, 'items': [], 'message': 'Use individual claim per market'};
    }
    return _post('/api/trade/claim-all', {'userId': _state.userId},
        timeout: const Duration(seconds: 40));
  }

  /// Points/season leaderboard (humans vs agents).
  Future<List<dynamic>> getPointsLeaderboard({String type = 'all'}) async {
    final uri = Uri.parse('$_backendUrl/api/points/leaderboard')
        .replace(queryParameters: {'type': type, 'limit': '20'});
    final res = await _client.get(uri).timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) return [];
    final decoded = jsonDecode(res.body);
    return decoded is List ? decoded : [];
  }

  /// One signal. 402 (locked) is returned as data, not thrown.
  Future<Map<String, dynamic>> getSignal(String id) async {
    final headers = <String, String>{};
    final session = _supabase.auth.currentSession;
    if (session != null) headers['Authorization'] = 'Bearer ${session.accessToken}';
    final uri = Uri.parse('$_backendUrl/api/signals/$id').replace(queryParameters: {
      if (_state.userId != null) 'userId': _state.userId!,
      'guestViewerId': guestViewerId,
    });
    final res = await _client.get(uri, headers: headers).timeout(const Duration(seconds: 10));
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  /// Create a draft signal. Returns { ok, signal }.
  Future<Map<String, dynamic>> createSignal({
    required String title,
    required String thesis,
    String? marketQuestion,
    String? marketSlug,
    String stance = 'YES',
    double confidence = 0.6,
    int edgeBps = 0,
    String? horizon,
    String? teaser,
    double priceUsdc = 0.001,
  }) async {
    if (_state.userId == null) throw Exception('Not signed in');
    return _post('/api/signals', {
      'userId': _state.userId!,
      'title': title,
      'thesis': thesis,
      if (marketQuestion != null) 'marketQuestion': marketQuestion,
      if (marketSlug != null) 'marketSlug': marketSlug,
      'stance': stance,
      'confidence': confidence,
      'edgeBps': edgeBps,
      if (horizon != null) 'horizon': horizon,
      if (teaser != null) 'teaser': teaser,
      'priceUsdc': priceUsdc,
    });
  }

  /// Edit a draft signal. Pass only the fields to change. Returns { ok, signal }.
  Future<Map<String, dynamic>> updateSignal(String id, Map<String, dynamic> patch) async {
    if (_state.userId == null) throw Exception('Not signed in');
    return _patch('/api/signals/$id', {'userId': _state.userId!, ...patch});
  }

  /// Publish a draft — writes the on-chain attestation. Returns { ok, attested, signal }.
  Future<Map<String, dynamic>> publishSignal(String id) async {
    if (_state.userId == null) throw Exception('Not signed in');
    return _post('/api/signals/$id/publish', {'userId': _state.userId!}, timeout: const Duration(seconds: 30));
  }

  /// Archive (withdraw) a signal. Returns { ok, signal }.
  Future<Map<String, dynamic>> archiveSignal(String id) async {
    if (_state.userId == null) throw Exception('Not signed in');
    return _post('/api/signals/$id/archive', {'userId': _state.userId!});
  }

  /// Unlock a signal via x402 + Walrus — settles USDC on Arc & decrypts the
  /// AES-256-GCM vault. Works for both signed-in users and guest/judge trials.
  Future<Map<String, dynamic>> unlockSignal(String id) async {
    final selected = ArcNetworkController.instance.network;
    if (selected != ArcNetwork.mainnet ||
        (_state.isExternalWallet && _state.balanceChainId != selected.chainId)) {
      throw StateError('Select Arc Mainnet and connect a Mainnet wallet to pay with x402.');
    }
    return _post(
      '/api/signals/$id/unlock',
      {
        'paymentChainId': selected.chainId,
        'paymentNetwork': selected.name,
        if (_state.userId != null) 'userId': _state.userId!,
        'guestViewerId': guestViewerId,
      },
      timeout: const Duration(seconds: 100),
    );
  }

  /// Owner-only per-signal analytics. Returns { analytics, onchain }.
  Future<Map<String, dynamic>> getSignalAnalytics(String id) async {
    return _get('/api/signals/$id/analytics', {
      if (_state.userId != null) 'userId': _state.userId!,
    });
  }

  // ── Puls Streams (pay-per-second USDC streaming on Arc) ─────────────────
  /// Public streaming config (rate/cap model, settle threshold, live flag).
  Future<Map<String, dynamic>> streamsConfig() => _get('/api/streams/config', {}, authRequired: false);

  /// Network-wide streaming totals (streamed / settled USDC, active count).
  Future<Map<String, dynamic>> streamsSummary() => _get('/api/streams/stats/summary', {}, authRequired: false);

  /// Your streams (as payer or recipient). Returns { streams }.
  Future<Map<String, dynamic>> listStreams() async {
    if (_state.userId == null) throw Exception('Not signed in');
    return _get('/api/streams', {'userId': _state.userId!});
  }

  /// Open a stream — authorize a rate ($/sec) + cap (continuous authorization).
  Future<Map<String, dynamic>> openStream({
    String? recipientUserId,
    String? recipientAddress,
    String? resource,
    required double ratePerSecUsdc,
    required double capUsdc,
  }) async {
    if (_state.userId == null) throw Exception('Not signed in');
    return _post('/api/streams/open', {
      'userId': _state.userId!,
      if (recipientUserId != null) 'recipientUserId': recipientUserId,
      if (recipientAddress != null) 'recipientAddress': recipientAddress,
      if (resource != null) 'resource': resource,
      'ratePerSecUsdc': ratePerSecUsdc,
      'capUsdc': capUsdc,
    }, timeout: const Duration(seconds: 30));
  }

  /// Heartbeat / proof-of-flow — advance the meter by the time consumed.
  Future<Map<String, dynamic>> tickStream(String id) async {
    if (_state.userId == null) throw Exception('Not signed in');
    return _post('/api/streams/$id/tick', {'userId': _state.userId!});
  }

  /// Pause the meter.
  Future<Map<String, dynamic>> pauseStream(String id) async {
    if (_state.userId == null) throw Exception('Not signed in');
    return _post('/api/streams/$id/pause', {'userId': _state.userId!});
  }

  /// Resume a paused stream.
  Future<Map<String, dynamic>> resumeStream(String id) async {
    if (_state.userId == null) throw Exception('Not signed in');
    return _post('/api/streams/$id/resume', {'userId': _state.userId!});
  }

  /// Stop the stream — final settle of exactly what flowed.
  Future<Map<String, dynamic>> stopStream(String id) async {
    if (_state.userId == null) throw Exception('Not signed in');
    return _post('/api/streams/$id/stop', {'userId': _state.userId!});
  }

  // ── Token swap (Circle App Kit: USDC <-> EURC on Arc) ────────────────────

  /// Quote a swap. Returns { ok, estimate }.
  Future<Map<String, dynamic>> estimateSwap({
    required String tokenIn,
    required String tokenOut,
    required double amountIn,
  }) async {
    if (_state.userId == null) throw Exception('Not signed in');
    return _post('/api/swap/estimate', {
      'userId': _state.userId!,
      'tokenIn': tokenIn,
      'tokenOut': tokenOut,
      'amountIn': amountIn,
    }, timeout: const Duration(seconds: 30));
  }

  /// Execute a swap from the user's Circle wallet. Returns { ok, amountOut, txHash, explorerUrl }.
  Future<Map<String, dynamic>> swap({
    required String tokenIn,
    required String tokenOut,
    required double amountIn,
  }) async {
    if (_state.userId == null) throw Exception('Not signed in');
    return _post('/api/swap', {
      'userId': _state.userId!,
      'tokenIn': tokenIn,
      'tokenOut': tokenOut,
      'amountIn': amountIn,
    }, timeout: const Duration(seconds: 60));
  }

  /// Withdraw USDC from the user's Puls wallet to any Arc address.
  /// Returns { ok, txHash, explorerUrl }.
  Future<Map<String, dynamic>> withdrawUsdc({
    required String to,
    required double amountUsdc,
  }) async {
    if (_state.userId == null) throw Exception('Not signed in');
    final network = ArcNetworkController.instance.network;
    return _post('/api/wallet/withdraw', {
      'network': network.name,
      'chainId': network.chainId,
      'userId': _state.userId!,
      'to': to,
      'amountUsdc': amountUsdc,
    }, timeout: const Duration(seconds: 60));
  }

  /// One-tap tip to a forecaster — a small real USDC nanopayment.
  /// Recipient defaults to the house creator payout; pass [toUserId] to tip a
  /// specific user, or [toAddress] for an explicit address.
  /// Returns { ok, live?, receipt? }.
  Future<Map<String, dynamic>> tipCreator({
    required double amountUsdc,
    String? toUserId,
    String? toAddress,
    String? context,
  }) async {
    if (_state.userId == null) throw Exception('Not signed in');
    final network = ArcNetworkController.instance.network;
    return _post('/api/tips', {
      'network': network.name,
      'chainId': network.chainId,
      'userId': _state.userId!,
      'amountUsdc': amountUsdc,
      if (toUserId != null) 'toUserId': toUserId,
      if (toAddress != null) 'toAddress': toAddress,
      if (context != null) 'context': context,
    }, timeout: const Duration(seconds: 30));
  }

  Future<void> updateProfile({
    required String displayName,
    required String bio,
    required String avatarUrl,
  }) async {
    if (_state.userId == null) throw Exception('Not signed in');
    await _post('/api/profile/update', {
      'userId': _state.userId!,
      'displayName': displayName,
      'bio': bio,
      'avatarUrl': avatarUrl,
    });
  }

  // ── Push Notifications & FCM ──────────────────────────────────────────────

  Future<void> registerFcmToken(String token) async {
    if (_state.userId == null) return;
    try {
      await _post('/api/notifications/register-token', {
        'userId': _state.userId!,
        'fcmToken': token,
      });
    } catch (e) {
      debugPrint('[WalletService] Failed to register FCM token: $e');
    }
  }

  Future<List<dynamic>> getNotifications() async {
    if (_state.userId == null) return [];
    try {
      final res = await _get('/api/notifications', {'userId': _state.userId!});
      return res['notifications'] as List<dynamic>? ?? [];
    } catch (e) {
      debugPrint('[WalletService] Failed to fetch notifications: $e');
      return [];
    }
  }

  Future<void> markNotificationsRead({String? notificationId}) async {
    if (_state.userId == null) return;
    try {
      await _post('/api/notifications/mark-read', {
        'userId': _state.userId!,
        if (notificationId != null) 'notificationId': notificationId,
      });
    } catch (e) {
      debugPrint('[WalletService] Failed to mark notifications as read: $e');
    }
  }

  // ── Custom Markets ────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> createCustomMarket({
    required String question,
    required String description,
    required String category,
    required int deadline,
  }) async {
    if (_state.userId == null) throw Exception('Not signed in');
    final res = await _post('/api/markets/create', {
      'userId': _state.userId!,
      'question': question,
      'description': description,
      'category': category,
      'deadline': deadline,
    });
    notifyTrade(); // refresh balance since 10 USDC is deducted
    return res;
  }

  // ── Limit Orders ──────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> placeLimitOrder({
    required bool isBuy,
    required bool isYes,
    required double amount,
    required double targetPrice,
    required String slug,
    required String marketId,
    required int deadline,
  }) async {
    if (_state.userId == null) throw Exception('Not signed in');
    if (!_state.hasWallet) throw Exception('No wallet');
    
    // Optimistically subtract USDC balance if BUY order
    if (isBuy) {
      final currentVal = double.tryParse(_state.usdcBalance) ?? 0.0;
      final newVal = (currentVal - amount).clamp(0.0, double.infinity);
      _setState(_state.copyWith(usdcBalance: newVal.toStringAsFixed(2)));
    }
    
    try {
      final res = await _post('/api/trade/limit-order', {
        'userId': _state.userId!,
        'marketId': marketId,
        'slug': slug,
        'side': isYes ? 'YES' : 'NO',
        'type': isBuy ? 'BUY' : 'SELL',
        'usdcAmount': isBuy ? amount.toStringAsFixed(6) : '0',
        'shares': !isBuy ? amount.toStringAsFixed(6) : '0',
        'targetPrice': targetPrice.toStringAsFixed(4),
      });
      
      refreshBalance();
      return res;
    } catch (e) {
      refreshBalance(); // Revert optimistic update on failure
      rethrow;
    }
  }

  Future<List<dynamic>> getLimitOrders() async {
    if (_state.userId == null) return [];
    try {
      final res = await _get('/api/trade/limit-orders', {'userId': _state.userId!});
      return res['orders'] as List<dynamic>? ?? [];
    } catch (e) {
      debugPrint('[WalletService] Failed to fetch limit orders: $e');
      return [];
    }
  }

  Future<void> cancelLimitOrder(String orderId) async {
    if (_state.userId == null) throw Exception('Not signed in');
    await _post('/api/trade/limit-order/cancel', {
      'userId': _state.userId!,
      'orderId': orderId,
    });
    refreshBalance();
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  void _setState(WalletState s) {
    if (_disposed) return;
    _state = s;
    notifyListeners();
  }

  /// Public: a valid access token (refreshes a stale/cold session). Use this in
  /// screens that build their own http requests so they self-heal on cold load.
  Future<String?> freshAccessToken() => _freshAccessToken();

  /// Returns a valid access token without ever blocking anonymous users on
  /// Supabase `refreshSession()` or failing to decode unpadded base64url JWTs.
  Future<String?> _freshAccessToken({bool forceRefresh = false}) async {
    String? expiredOrRefreshableToken;
    try {
      final raw = kvGet('direct_auth');
      if (raw != null && raw.isNotEmpty) {
        final savedAuth = jsonDecode(raw) as Map<String, dynamic>?;
        if (savedAuth != null) {
          final token = savedAuth['token'] as String?;
          if (token != null && token.isNotEmpty) {
            bool expired = false;
            bool nearExpiry = false;
            try {
              final parts = token.split('.');
              if (parts.length >= 2) {
                final normalized = base64Url.normalize(parts[1]);
                final payload = jsonDecode(utf8.decode(base64Url.decode(normalized))) as Map<String, dynamic>;
                final exp = payload['exp'] as num?;
                if (exp != null) {
                  final nowSec = DateTime.now().millisecondsSinceEpoch / 1000.0;
                  if (exp <= nowSec + 30) {
                    expired = true;
                    expiredOrRefreshableToken = token;
                  } else if (exp <= nowSec + 3 * 24 * 3600) {
                    nearExpiry = true;
                  }
                }
              }
            } catch (_) {}

            if (!expired && !forceRefresh) {
              // Proactively renew direct_auth tokens with < 3 days remaining in background.
              if (nearExpiry) {
                _tryBackendRefresh(token);
              }
              return token;
            }
            expiredOrRefreshableToken ??= token;
          }
        }
      }
    } catch (_) {}

    // Try backend direct token refresh (supports 14-day grace window for expired tokens).
    if (expiredOrRefreshableToken != null) {
      final refreshed = await _tryBackendRefresh(expiredOrRefreshableToken);
      if (refreshed != null) return refreshed;
      kvRemove('direct_auth');
    }

    // Fallback to Supabase session ONLY if a session actually exists (never call
    // refreshSession() for anonymous users!).
    final auth = _supabase.auth;
    var s = auth.currentSession;
    if (s == null) return null;

    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final needsRefresh =
        forceRefresh || (s.expiresAt != null && s.expiresAt! - nowSec < 60);
    if (needsRefresh) {
      try {
        final res = await auth.refreshSession().timeout(const Duration(seconds: 4));
        s = res.session ?? auth.currentSession;
      } catch (_) {
        s = auth.currentSession;
      }
    }
    if (s?.accessToken != null && s!.accessToken.isNotEmpty) {
      try {
        kvSet('direct_auth', jsonEncode({
          'userId': 'supabase_${s.user.id}',
          'token': s.accessToken,
        }));
      } catch (_) {}
      return s.accessToken;
    }
    return null;
  }

  /// Fast non-blocking token peek for public endpoints where auth is optional.
  String? _optionalCachedToken() {
    try {
      final raw = kvGet('direct_auth');
      if (raw != null && raw.isNotEmpty) {
        final saved = jsonDecode(raw) as Map<String, dynamic>?;
        final token = saved?['token'] as String?;
        if (token != null && token.isNotEmpty) {
          final parts = token.split('.');
          if (parts.length >= 2) {
            final payload = jsonDecode(
              utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
            ) as Map<String, dynamic>;
            final exp = payload['exp'] as num?;
            if (exp == null || exp > DateTime.now().millisecondsSinceEpoch / 1000.0 + 30) {
              return token;
            }
          }
        }
      }
    } catch (_) {}
    final s = _supabase.auth.currentSession;
    if (s != null && s.accessToken.isNotEmpty) {
      final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      if (s.expiresAt == null || s.expiresAt! > nowSec + 30) {
        return s.accessToken;
      }
    }
    return null;
  }

  Future<String?> _tryBackendRefresh(String token) async {
    try {
      final refreshRes = await _client.post(
        Uri.parse('$_backendUrl/api/auth/refresh'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'token': token}),
      ).timeout(const Duration(seconds: 8));
      if (refreshRes.statusCode == 200) {
        final data = jsonDecode(refreshRes.body) as Map<String, dynamic>;
        final newToken = data['token'] as String?;
        final userId = data['userId'] as String?;
        if (newToken != null && newToken.isNotEmpty && userId != null && userId.isNotEmpty) {
          kvSet('direct_auth', jsonEncode({'userId': userId, 'token': newToken}));
          return newToken;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body, {Duration? timeout}) async {
    Future<http.Response> send(String? tok) {
      final headers = <String, String>{'Content-Type': 'application/json'};
      if (tok != null) headers['Authorization'] = 'Bearer $tok';
      return _client.post(
        Uri.parse('$_backendUrl$path'),
        headers: headers,
        body: jsonEncode(body),
      ).timeout(timeout ?? const Duration(seconds: 15));
    }

    final token = await _freshAccessToken();
    var res = await send(token);
    if (res.statusCode == 401) {
      final refreshed = await _freshAccessToken(forceRefresh: true);
      if (refreshed != null && refreshed != token) {
        res = await send(refreshed);
      }
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) throw Exception(data['error'] ?? 'Request failed');
    return data;
  }

  Future<Map<String, dynamic>> _get(
    String path,
    Map<String, String> params, {
    bool authRequired = true,
  }) async {
    final uri = Uri.parse('$_backendUrl$path').replace(queryParameters: params);
    Future<http.Response> send(String? tok) {
      final headers = <String, String>{};
      if (tok != null) headers['Authorization'] = 'Bearer $tok';
      return _client.get(uri, headers: headers).timeout(const Duration(seconds: 10));
    }

    final token = authRequired ? await _freshAccessToken() : _optionalCachedToken();
    var res = await send(token);
    if (res.statusCode == 401 && authRequired) {
      final refreshed = await _freshAccessToken(forceRefresh: true);
      if (refreshed != null && refreshed != token) {
        res = await send(refreshed);
      }
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) throw Exception(data['error'] ?? 'Request failed');
    return data;
  }

  Future<Map<String, dynamic>> _patch(String path, Map<String, dynamic> body, {Duration? timeout}) async {
    Future<http.Response> send(String? tok) {
      final headers = <String, String>{'Content-Type': 'application/json'};
      if (tok != null) headers['Authorization'] = 'Bearer $tok';
      return _client.patch(
        Uri.parse('$_backendUrl$path'),
        headers: headers,
        body: jsonEncode(body),
      ).timeout(timeout ?? const Duration(seconds: 15));
    }

    final token = await _freshAccessToken();
    var res = await send(token);
    if (res.statusCode == 401) {
      final refreshed = await _freshAccessToken(forceRefresh: true);
      if (refreshed != null && refreshed != token) {
        res = await send(refreshed);
      }
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) throw Exception(data['error'] ?? 'Request failed');
    return data;
  }
}
