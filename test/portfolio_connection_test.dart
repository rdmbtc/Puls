import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puls/core/theme/app_theme.dart';
import 'package:puls/features/portfolio/portfolio_connection_card.dart';

void main() {
  for (final network in ['Arc Mainnet', 'Arc Testnet']) {
    testWidgets('Portfolio offers Google and external wallet on $network',
        (tester) async {
      var wallet = 0, google = 0;
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(MaterialApp(
          theme: PulsTheme.dark(),
          home: Scaffold(
            body: SingleChildScrollView(
                child: PortfolioConnectionCard(
              networkLabel: network,
              onConnectWallet: () => wallet++,
              onGoogle: () => google++,
            )),
          )));
      expect(find.text('Connect wallet · $network'), findsOneWidget);
      expect(find.text('Continue with Google'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('portfolio-connect-wallet')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('portfolio-connect-google')));
      expect(wallet, 1);
      expect(google, 1);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('pending connection disables both choices and displays an error',
      (tester) async {
    var clicks = 0;
    await tester.pumpWidget(MaterialApp(
        theme: PulsTheme.dark(),
        home: Scaffold(
          body: SingleChildScrollView(
              child: PortfolioConnectionCard(
            networkLabel: 'Arc Mainnet',
            onConnectWallet: () => clicks++,
            onGoogle: () => clicks++,
            loading: true,
            error: 'Wallet request declined.',
          )),
        )));
    expect(find.text('Wallet request declined.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('portfolio-connect-wallet')));
    await tester.tap(find.byKey(const ValueKey('portfolio-connect-google')));
    expect(clicks, 0);
  });
}
