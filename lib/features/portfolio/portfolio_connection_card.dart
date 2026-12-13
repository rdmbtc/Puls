import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/pulse_button.dart';

/// Both account options remain available before a user has a portfolio.
class PortfolioConnectionCard extends StatelessWidget {
  const PortfolioConnectionCard(
      {super.key,
      required this.networkLabel,
      required this.onConnectWallet,
      required this.onGoogle,
      this.loading = false,
      this.error});

  final String networkLabel;
  final VoidCallback onConnectWallet, onGoogle;
  final bool loading;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final t = context.puls;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
          color: t.surface,
          border: Border.all(color: t.border),
          borderRadius: BorderRadius.circular(20)),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.account_balance_wallet_outlined, size: 36, color: t.brand),
        const SizedBox(height: 18),
        Text('Connect your portfolio',
            textAlign: TextAlign.center,
            style: TextStyle(
                color: t.text, fontSize: 22, fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        Text(
            'Use your wallet on Arc Mainnet or Testnet, or continue with Google to create a Circle wallet.',
            textAlign: TextAlign.center,
            style: TextStyle(color: t.textMuted, height: 1.6)),
        const SizedBox(height: 22),
        PulseButton(
            key: const ValueKey('portfolio-connect-wallet'),
            label: 'Connect wallet · $networkLabel',
            icon: Icons.account_balance_wallet_outlined,
            loading: loading,
            onPressed: loading ? null : onConnectWallet),
        const SizedBox(height: 12),
        SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
                key: const ValueKey('portfolio-connect-google'),
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    foregroundColor: t.text,
                    side: BorderSide(color: t.border)),
                onPressed: loading ? null : onGoogle,
                icon: const Icon(Icons.login_rounded, size: 18),
                label: const Text('Continue with Google'))),
        const SizedBox(height: 10),
        Text('Google wallet · Arc Testnet',
            style: TextStyle(color: t.textSubtle, fontSize: 12)),
        if (error != null) ...[
          const SizedBox(height: 16),
          Text(error!,
              textAlign: TextAlign.center,
              style: TextStyle(color: t.no, height: 1.5)),
        ],
      ]),
    );
  }
}
