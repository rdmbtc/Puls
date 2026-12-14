import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puls/core/network/arc_network.dart';
import 'package:puls/core/theme/app_theme.dart';
import 'package:puls/core/utils/kv_store.dart';
import 'package:puls/core/widgets/arc_network_selector.dart';
import 'package:puls/data/pari/pari_config.dart';

void main() {
  final controller = ArcNetworkController.instance;
  late ArcNetwork original;
  setUp(() {
    original = controller.network;
  });
  tearDown(() {
    controller.select(original);
  });

  test('deployment chain, network labels and factory cannot conflict', () {
    for (final network in ArcNetwork.values) {
      controller.select(network);
      final selected = controller.config;
      expect(selected.rpcUrl, 'https://rpc.${network.name}.arc.io');
      final other = ArcNetwork.values.firstWhere((value) => value != network);
      expect(
          network.matches({'chainId': selected.chainId, 'network': other.name}),
          isFalse);
      expect(
          network
              .matches({'network': network.name, 'arcChainId': other.chainId}),
          isFalse);
      expect(
        () => PariConfig(
                chainId: other.chainId, factoryAddress: selected.trustedFactory)
            .trustedFactory,
        throwsFormatException,
      );
    }
  });

  test('network selection persists and emits one update per actual change', () {
    controller.select(ArcNetwork.testnet);
    var updates = 0;
    void onChange() => updates++;
    controller.addListener(onChange);
    try {
      controller.select(ArcNetwork.mainnet);
      expect(controller.chainId, 5042);
      expect(controller.config.trustedFactory, PariConfig.mainnetFactory);
      expect(controller.networkLabel, 'Arc Mainnet');
      expect(kvGet('puls_arc_network'), 'mainnet');
      controller.select(ArcNetwork.mainnet);
      expect(updates, 1);
      controller.select(ArcNetwork.testnet);
      expect(controller.chainId, 5042002);
      expect(controller.config.trustedFactory, PariConfig.testnetFactory);
      expect(kvGet('puls_arc_network'), 'testnet');
      expect(updates, 2);
    } finally {
      controller.removeListener(onChange);
    }
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets(
        'network controls fit a 320px mobile header at text scale $scale',
        (tester) async {
      controller.select(ArcNetwork.testnet);
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
        theme: PulsTheme.dark(),
        home: MediaQuery(
          data: MediaQueryData(
              size: const Size(320, 640), textScaler: TextScaler.linear(scale)),
          child: const Scaffold(
              body: Padding(
            padding: EdgeInsets.all(16),
            child: Row(children: [
              Expanded(child: Text('Arc Testnet')),
              ArcNetworkSelector()
            ]),
          )),
        ),
      ));
      expect(tester.takeException(), isNull);
      final mainnet = find.byKey(const ValueKey('arc-network-mainnet'));
      final testnet = find.byKey(const ValueKey('arc-network-testnet'));
      await tester.tap(mainnet);
      await tester.pump();
      expect(controller.network, ArcNetwork.mainnet);
      expect(tester.widget<Semantics>(mainnet).properties.selected, isTrue);
      await tester.tap(testnet);
      await tester.pump();
      expect(controller.network, ArcNetwork.testnet);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
