import 'package:flutter/material.dart';

import '../network/arc_network.dart';
import '../theme/app_theme.dart';

class ArcNetworkSelector extends StatelessWidget {
  const ArcNetworkSelector({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = ArcNetworkController.instance;
    final t = context.puls;
    final largeText = MediaQuery.textScalerOf(context).scale(12) > 16;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Tooltip(
        message: '${controller.networkLabel} · Chain ${controller.chainId}',
        child: Container(
          width: largeText ? 220 : 166,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: t.surface,
            border: Border.all(color: t.border),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (final network in ArcNetwork.values)
              Expanded(
                  child: Semantics(
                key: ValueKey('arc-network-${network.name}'),
                button: true,
                selected: controller.network == network,
                child: TextButton(
                  onPressed: () => controller.select(network),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(70, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    foregroundColor:
                        controller.network == network ? t.text : t.textMuted,
                    backgroundColor: controller.network == network
                        ? t.surfaceRaised
                        : Colors.transparent,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                  ),
                  child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        network == ArcNetwork.mainnet ? 'Mainnet' : 'Testnet',
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w600),
                      )),
                ),
              )),
          ]),
        ),
      ),
    );
  }
}
