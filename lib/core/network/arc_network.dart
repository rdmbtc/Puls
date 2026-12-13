import 'package:flutter/foundation.dart';

import '../../data/pari/pari_config.dart';
import '../utils/kv_store.dart';

enum ArcNetwork { mainnet, testnet }

/// One persisted Arc selection for markets, portfolio and external wallets.
/// Sui publication and Walrus storage keep their own per-proof networks.
class ArcNetworkController extends ChangeNotifier {
  ArcNetworkController._() {
    try {
      _network = kvGet(_storageKey) == 'mainnet'
          ? ArcNetwork.mainnet
          : ArcNetwork.testnet;
    } catch (_) {
      _network = ArcNetwork.testnet;
    }
  }

  static final instance = ArcNetworkController._();
  static const _storageKey = 'puls_arc_network';
  late ArcNetwork _network;

  ArcNetwork get network => _network;
  bool get isTestnet => network == ArcNetwork.testnet;
  int get chainId => isTestnet ? 5042002 : 5042;
  String get networkLabel => isTestnet ? 'Arc Testnet' : 'Arc Mainnet';
  PariConfig get config => PariConfig(
        chainId: chainId,
        factoryAddress:
            isTestnet ? PariConfig.testnetFactory : PariConfig.mainnetFactory,
      );

  void select(ArcNetwork value) {
    if (_network == value) return;
    _network = value;
    // Browsers may block localStorage. The selection must still take effect
    // for this session and notify all network-bound views.
    try {
      kvSet(_storageKey, value.name);
    } catch (_) {}
    notifyListeners();
  }
}
