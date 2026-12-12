import 'dart:convert';
import 'dart:js_interop';
import '../../data/pari/pari_api_client.dart';
import 'pari_wallet_bridge.dart';

@JS('pulsPariConnect')
external JSPromise<JSString> _connect(JSString config);
@JS('pulsPariBet')
external JSPromise<JSString> _bet(
    JSString config, JSString marketId, JSBoolean side, JSString amountUnits);
@JS('pulsPariClaim')
external JSPromise<JSString> _claim(JSString config, JSString marketId);
@JS('pulsPariReceipt')
external JSPromise<JSString> _receipt(JSString config, JSString txHash);

Future<PariWalletResult> _result(Future<JSString> Function() call) async {
  try {
    final data = jsonDecode((await call()).toDart) as Map<String, dynamic>;
    return PariWalletResult(
        address: data['address'] as String?,
        txHash: data['txHash'] as String?,
        approvalTxHash: data['approvalTxHash'] as String?,
        error: data['error'] as String?,
        pending: data['pending'] == true);
  } catch (_) {
    return const PariWalletResult(
        error: 'External wallet unavailable. Reload PULS and retry.');
  }
}

JSString _config(PariSession session,
        [String? expectedAddress, String? expectedMultiplier]) =>
    jsonEncode({
      ...session.toWalletJson(),
      if (expectedAddress != null) 'expectedAddress': expectedAddress,
      if (expectedMultiplier != null) 'expectedMultiplier': expectedMultiplier,
    }).toJS;
Future<PariWalletResult> connect(PariSession session) =>
    _result(() => _connect(_config(session)).toDart);
Future<PariWalletResult> bet(
        PariSession session,
        String marketId,
        bool side,
        String amountUnits,
        String? expectedAddress,
        String? expectedMultiplier) =>
    _result(() => _bet(_config(session, expectedAddress, expectedMultiplier),
            marketId.toJS, side.toJS, amountUnits.toJS)
        .toDart);
Future<PariWalletResult> claim(
        PariSession session, String marketId, String? expectedAddress) =>
    _result(
        () => _claim(_config(session, expectedAddress), marketId.toJS).toDart);
Future<PariWalletResult> receipt(PariSession session, String txHash) =>
    _result(() => _receipt(_config(session), txHash.toJS).toDart);
