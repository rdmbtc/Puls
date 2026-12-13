import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puls/core/theme/app_theme.dart';
import 'package:puls/data/pari/pari_api_client.dart';
import 'package:puls/features/market/pari/pari_markets_screen.dart';

import 'pari_api_test.dart' as fixtures;

class _MarketsApi extends PariApiClient {
  final markets = List.generate(
    3,
    (index) => PariMarket.fromJson(fixtures.market()
      ..['id'] = index
      ..['question'] = 'Will prediction market ${index + 1} resolve this year?'
      ..['resolved'] = false
      ..['deadline'] = 4102444800),
  );

  @override
  Future<PariSession> session() async => PariSession.fromApi(
      fixtures.status(), fixtures.factory(), const PariConfig());

  @override
  Future<PariMarketPage> listMarkets({int limit = 20, int offset = 0}) async =>
      PariMarketPage(total: markets.length, items: markets);

  @override
  Future<PariMarket> market(String marketId) async =>
      markets.firstWhere((market) => market.id == marketId);
}

void main() {
  for (final width in [320.0, 390.0, 1440.0]) {
    testWidgets('market discovery fits $width with enlarged text',
        (tester) async {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = _MarketsApi();
      addTearDown(api.dispose);
      await tester.pumpWidget(MaterialApp(
        theme: PulsTheme.dark(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(width < 600 ? 1.6 : 1),
          ),
          child: child!,
        ),
        home: PariMarketsScreen(api: api),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      if (width < 1180) {
        final next = find.byKey(const ValueKey('pari-market-preview-1'));
        await tester.ensureVisible(next);
        await tester.tap(next);
        await tester.pumpAndSettle();
        expect(
            tester
                .widget<PariMarketPanel>(find.byType(PariMarketPanel))
                .market
                .id,
            '1');
        expect(tester.takeException(), isNull);
      }

      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
