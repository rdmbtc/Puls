import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puls/core/theme/app_theme.dart';
import 'package:puls/features/market/pari/pari_markets_screen.dart';

Widget host(Widget child) => MaterialApp(
      theme: PulsTheme.dark(),
      home: Scaffold(
          body: Padding(padding: const EdgeInsets.all(24), child: child)),
    );

void main() {
  testWidgets('one-sided pool shows 1:1 refund and allows the exact API payout',
      (tester) async {
    var claims = 0;
    await tester.pumpWidget(host(Column(children: [
      const PariPoolsView(
          poolYes: '1.00',
          poolNo: '0.00',
          multiplierYes: '0',
          multiplierNo: '0',
          oneSided: true),
      PariClaimPanel(
          resolved: true,
          oneSided: true,
          claimed: false,
          canClaim: true,
          claimsClosed: false,
          preview: '1.00',
          onClaim: () => claims++),
    ])));
    expect(find.text(pariOneSidedLabel), findsOneWidget);
    expect(find.text('Claim 1.00 USDC'), findsOneWidget);
    expect(find.textContaining('No bets on the other side yet.'), findsWidgets);
    expect(find.textContaining('×'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('pari-claim-button')));
    expect(claims, 1);
  });

  testWidgets('losing side previewClaim=0 has no claim button', (tester) async {
    var claims = 0;
    await tester.pumpWidget(host(PariClaimPanel(
        resolved: true,
        oneSided: false,
        claimed: false,
        claimsClosed: false,
        preview: '0.0',
        onClaim: () => claims++)));
    expect(find.byKey(const ValueKey('pari-claim-button')), findsNothing);
    expect(find.text('This position did not win'), findsOneWidget);
    expect(claims, 0);
  });

  for (final currentClaimable in ['0', '2.96']) {
    testWidgets('claimed ignores current claimable amount $currentClaimable',
        (tester) async {
      await tester.pumpWidget(host(PariClaimPanel(
          resolved: true,
          oneSided: false,
          claimed: true,
          claimsClosed: false,
          preview: currentClaimable,
          onClaim: () => fail('must not claim twice'))));
      expect(find.byKey(const ValueKey('pari-claim-button')), findsNothing);
      expect(find.text('Claimed'), findsOneWidget);
      expect(find.textContaining('USDC'), findsNothing);
    });
  }

  testWidgets('unresolved zero preview awaits result rather than claiming loss',
      (tester) async {
    await tester.pumpWidget(host(PariClaimPanel(
        resolved: false,
        oneSided: false,
        claimed: false,
        canClaim: false,
        claimsClosed: false,
        preview: '0',
        onClaim: () => fail('unresolved market must not claim'))));
    expect(find.text('Awaiting resolution'), findsOneWidget);
    expect(find.text('This position did not win'), findsNothing);
    expect(find.byKey(const ValueKey('pari-claim-button')), findsNothing);
  });

  testWidgets('positive preview without canClaim never offers a transaction',
      (tester) async {
    await tester.pumpWidget(host(PariClaimPanel(
        resolved: true,
        oneSided: false,
        claimed: false,
        canClaim: false,
        claimsClosed: false,
        preview: '2.96',
        onClaim: () => fail('API forbids claiming'))));
    expect(find.byKey(const ValueKey('pari-claim-button')), findsNothing);
    expect(find.text('Payout is not available yet'), findsOneWidget);
  });

  testWidgets('claim shows the complete on-chain micro-USDC amount',
      (tester) async {
    await tester.pumpWidget(host(PariClaimPanel(
        resolved: true,
        oneSided: false,
        claimed: false,
        canClaim: true,
        claimsClosed: false,
        preview: '2.960001',
        onClaim: () {})));
    expect(find.text('Claim 2.960001 USDC'), findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(
                find.byKey(const ValueKey('pari-claim-button')))
            .onPressed,
        isNotNull);
  });
}
