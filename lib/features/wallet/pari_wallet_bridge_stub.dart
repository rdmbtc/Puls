import '../../data/pari/pari_api_client.dart';
import 'pari_wallet_bridge.dart';

const _unavailable =
    PariWalletResult(error: 'Open PULS in a browser with an external wallet.');
Future<PariWalletResult> connect(PariSession session) async => _unavailable;
Future<PariWalletResult> bet(
        PariSession session,
        String marketId,
        bool side,
        String amountUnits,
        String? expectedAddress,
        String? expectedMultiplier) async =>
    _unavailable;
Future<PariWalletResult> claim(
        PariSession session, String marketId, String? expectedAddress) async =>
    _unavailable;
Future<PariWalletResult> receipt(PariSession session, String txHash) async =>
    _unavailable;
