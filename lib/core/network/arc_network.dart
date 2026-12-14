import 'package:flutter/foundation.dart';

import '../../data/pari/pari_config.dart';
import '../utils/kv_store.dart';

enum ArcNetwork {
  mainnet(5042),
  testnet(5042002);

  const ArcNetwork(this.chainId);
  final int chainId;
  String get label => this == mainnet ? 'Arc Mainnet' : 'Arc Testnet';

  /// Older endpoint responses may omit some fields. Every label that is
  /// present must agree with the selected Arc deployment.
  bool matches(Map row) {
    for (final field in [
      'arcChainId',
      'arc_chain_id',
      'chainId',
      'chain_id',
      'paymentChainId',
      'payment_chain_id',
    ]) {
      if (row[field] != null && '${row[field]}' != '$chainId') return false;
    }
    for (final field in [
      'network',
      'arcNetwork',
      'arc_network',
      'paymentNetwork',
      'payment_network',
    ]) {
      final value = row[field];
      if (value != null && value != name && value != 'eip155:$chainId') {
        return false;
      }
    }
    return true;
  }
}

/// One persisted Arc selection for markets, portfolio and external wallets.
/// Sui publication and Walrus storage keep their own per-proof networks.
class ArcNetworkController extends ChangeNotifier {
  ArcNetworkController._() {
    // A landing-page link selects the initial view for this browser session.
    // Only an explicit switch in the app changes the saved preference.
    if (kIsWeb) {
      final requested = Uri.base.queryParameters['network'];
      for (final network in ArcNetwork.values) {
        if (network.name == requested) {
          _network = network;
          return;
        }
      }
    }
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
  int get chainId => _network.chainId;
  String get networkLabel => network.label;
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
