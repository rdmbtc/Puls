import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:puls/core/network/arc_network.dart';
import 'package:puls/core/utils/kv_store.dart';
import 'package:puls/features/wallet/wallet_service.dart';
import 'package:puls/features/wallet/web3_wallet_bridge.dart';

const googleAddress = '0x1111111111111111111111111111111111111111';
const externalAddress = '0x2222222222222222222222222222222222222222';
const google = WalletState(
    userId: 'google_user',
    walletId: 'circle',
    walletAddress: googleAddress,
    usdcBalance: '5.00');

Future<void> flush() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

void main() {
  setUp(() {
    ArcNetworkController.instance.select(ArcNetwork.testnet);
    kvSet('direct_auth',
        jsonEncode({'userId': 'google_user', 'token': 'saved-google-token'}));
    kvSet(
        'wallet_state',
        jsonEncode({
          'userId': 'google_user',
          'walletId': 'circle',
          'walletAddress': googleAddress,
          'usdcBalance': '5.00'
        }));
  });
  tearDown(() {
    kvRemove('direct_auth');
    kvRemove('wallet_state');
    ArcNetworkController.instance.select(ArcNetwork.testnet);
  });

  test('Google balances remain Testnet even when the site selects Mainnet', () {
    expect(google.canDisplayBalanceOn(5042002), isTrue);
    expect(google.canDisplayBalanceOn(5042), isFalse);
  });
  test(
      'external balances need a verified matching chain and completed connection',
      () {
    const verified = WalletState(
        userId: 'eth_wallet',
        walletAddress: externalAddress,
        isExternalWallet: true,
        usdcBalance: '20.00',
        balanceChainId: 5042);
    expect(verified.canDisplayBalanceOn(5042), isTrue);
    expect(verified.canDisplayBalanceOn(5042002), isFalse);
    expect(
        verified.copyWith(isLoading: true).canDisplayBalanceOn(5042), isFalse);
    expect(
        verified.copyWith(error: 'Switch declined').canDisplayBalanceOn(5042),
        isFalse);
    expect(
        verified.copyWith(usdcBalance: '—').canDisplayBalanceOn(5042), isFalse);
    expect(
        const WalletState(
                walletAddress: externalAddress,
                isExternalWallet: true,
                usdcBalance: '20.00')
            .canDisplayBalanceOn(5042),
        isFalse);
  });

  for (final status in [200, 500]) {
    test(
        'late Google wallet reply ($status) cannot overwrite an external wallet',
        () async {
      final pendingGoogle = Completer<http.Response>();
      final wallet = WalletService(
          client: MockClient((request) async {
            if (request.url.path == '/api/wallet/get-or-create') {
              return pendingGoogle.future;
            }
            return http.Response('{}', 200);
          }),
          externalConnector: (_) async =>
              WalletConnectResult(address: externalAddress),
          externalReader: (chainId) async => BrowserWalletSnapshot(
              address: externalAddress,
              chainId: chainId,
              microUsdc: '20000000'));
      addTearDown(wallet.dispose);
      await flush();
      expect(wallet.state.walletAddress, googleAddress);
      await wallet.signInWithExternalWallet();
      pendingGoogle.complete(http.Response(
          jsonEncode(status == 200
              ? {
                  'walletId': 'circle',
                  'address': googleAddress,
                  'usdcBalance': '999'
                }
              : {'error': 'Google wallet unavailable'}),
          status));
      await flush();
      expect(wallet.state.walletAddress, externalAddress);
      expect(wallet.state.walletId, isNull);
      expect(wallet.state.usdcBalance, '20.000000');
      expect(wallet.state.error, isNull);
      expect(wallet.state.isExternalWallet, isTrue);
      expect(jsonDecode(kvGet('direct_auth')!)['token'], 'saved-google-token');
    });
  }

  test('late Google RPC balance does not replace a verified external balance',
      () async {
    final pendingBalance = Completer<http.Response>();
    final wallet = WalletService(
        client: MockClient((request) async {
          if (request.url.path == '/api/wallet/get-or-create')
            return http.Response(
                jsonEncode({
                  'walletId': 'circle',
                  'address': googleAddress,
                  'usdcBalance': '5.00'
                }),
                200);
          if (request.url.path == '/api/rpc-proxy')
            return pendingBalance.future;
          return http.Response('{}', 200);
        }),
        externalConnector: (_) async =>
            WalletConnectResult(address: externalAddress),
        externalReader: (chainId) async => BrowserWalletSnapshot(
            address: externalAddress, chainId: chainId, microUsdc: '20000000'));
    addTearDown(wallet.dispose);
    await flush();
    await wallet.signInWithExternalWallet();
    pendingBalance
        .complete(http.Response(jsonEncode({'result': '0x3b8b87c0'}), 200));
    await flush();
    expect(wallet.state.walletAddress, externalAddress);
    expect(wallet.state.usdcBalance, '20.000000');
    expect(wallet.state.balanceChainId, 5042002);
  });

  test('declining Mainnet switch hides the previously verified Testnet balance',
      () async {
    final wallet = WalletService(
        client: MockClient((request) async {
          if (request.url.path == '/api/wallet/get-or-create')
            return http.Response(
                jsonEncode({
                  'walletId': 'circle',
                  'address': googleAddress,
                  'usdcBalance': '5.00'
                }),
                200);
          return http.Response('{}', 200);
        }),
        externalConnector: (chainId) async => chainId == 5042
            ? WalletConnectResult(error: 'Wallet request declined.')
            : WalletConnectResult(address: externalAddress),
        externalReader: (chainId) async => BrowserWalletSnapshot(
            address: externalAddress, chainId: chainId, microUsdc: '20000000'));
    addTearDown(wallet.dispose);
    await flush();
    await wallet.signInWithExternalWallet();
    expect(wallet.state.canDisplayBalanceOn(5042002), isTrue);
    ArcNetworkController.instance.select(ArcNetwork.mainnet);
    await flush();
    expect(wallet.state.canDisplayBalanceOn(5042), isFalse);
    expect(wallet.state.usdcBalance, '—');
    expect(wallet.state.error, 'Wallet request declined.');
  });
}
