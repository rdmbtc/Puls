import '../../data/pari/pari_api_client.dart';
import 'pari_wallet_bridge_stub.dart'
    if (dart.library.js_interop) 'pari_wallet_bridge_web.dart' as impl;

class PariWalletResult {
  const PariWalletResult(
      {this.address,
      this.txHash,
      this.approvalTxHash,
      this.error,
      this.pending = false});
  final String? address, txHash, approvalTxHash, error;
  final bool pending;
  bool get confirmed => error == null && !pending && txHash != null;
}

Future<PariWalletResult> connectPariWallet(PariSession session) =>
    impl.connect(session);
Future<PariWalletResult> betOnPari(
    {required PariSession session,
    required String marketId,
    required bool isYes,
    required String amountUsdc,
    String? expectedAddress,
    String? expectedMultiplier}) {
  return impl.bet(session, pariMarketId(marketId), isYes,
      pariUsdcUnits(amountUsdc), expectedAddress, expectedMultiplier);
}

Future<PariWalletResult> claimPari(
        {required PariSession session,
        required String marketId,
        String? expectedAddress}) =>
    impl.claim(session, pariMarketId(marketId), expectedAddress);

Future<PariWalletResult> pariReceipt(PariSession session, String txHash) =>
    impl.receipt(session, txHash);

/// The same wallet boundary is injectable for transaction lifecycle tests.
class PariWalletActions {
  const PariWalletActions();

  Future<PariWalletResult> bet(PariSession session, String marketId, bool side,
          String amountUsdc, String expectedAddress,
          {String? expectedMultiplier}) =>
      betOnPari(
          session: session,
          marketId: marketId,
          isYes: side,
          amountUsdc: amountUsdc,
          expectedAddress: expectedAddress,
          expectedMultiplier: expectedMultiplier);
  Future<PariWalletResult> claim(
          PariSession session, String marketId, String expectedAddress) =>
      claimPari(
          session: session,
          marketId: marketId,
          expectedAddress: expectedAddress);
  Future<PariWalletResult> receipt(PariSession session, String txHash) =>
      pariReceipt(session, txHash);
}
