import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puls/core/theme/app_theme.dart';
import 'package:puls/core/utils/market_image.dart';
import 'package:puls/core/widgets/market_cover_image.dart';
import 'package:puls/data/pari/pari_models.dart';
import 'package:puls/data/polymarket/polymarket_repository.dart';

import 'pari_api_test.dart' as fixtures;

void main() {
  test('cover selection accepts API aliases and event artwork', () {
    expect(
        marketImageUrl(
            {'image': '', 'imageUrl': 'https://example.com/cover.png'}),
        'https://example.com/cover.png');
    expect(
        marketImageUrl({
          'image': '💠',
          'events': [
            {'icon': 'https://example.com/event.png'}
          ]
        }),
        'https://example.com/event.png');
    final pari = PariMarket.fromJson(
        fixtures.market()..['image_url'] = 'https://example.com/pari.png');
    expect(pari.imageUrl, 'https://example.com/pari.png');
  });

  test('restored source artwork stays available after parsing and copy', () {
    final markets = PolymarketRepository().parseRawMarketsJson(jsonEncode([
      {
        'id': 'birds',
        'question': 'Will The Angry Birds Movie 3 score at least 50?',
        'image': 'https://example.com/angry-birds.jpg',
      },
      {
        'id': 'event',
        'question': 'Will Bitcoin rise?',
        'events': [
          {'image': 'https://example.com/bitcoin.jpg'}
        ],
      },
    ]));
    expect(
        markets.first.displayImageUrl, 'https://example.com/angry-birds.jpg');
    expect(markets.first.copyWith().displayImageUrl,
        markets.first.displayImageUrl);
    expect(markets.last.imageUrl, 'https://example.com/bitcoin.jpg');
  });

  testWidgets('missing and failed cover keep bundled artwork visible',
      (tester) async {
    for (final source in [
      '',
      'assets/nonexistent-cover.png',
      '🪐',
      'https://example.com/unavailable-cover.png',
      'https://puls-api.mercenta.xyz/api/image-proxy?url=https%3A%2F%2Fexample.com%2Funavailable-cover.png',
    ]) {
      await tester.pumpWidget(MaterialApp(
        theme: PulsTheme.dark(),
        home: Scaffold(
            body: Center(
                child: MarketCoverImage(
          url: source,
          question: 'Will Bitcoin rise?',
          category: 'Crypto',
          width: 240,
          height: 100,
        ))),
      ));
      await tester.pumpAndSettle();
      final artwork = tester.widgetList<Image>(find.byType(Image));
      expect(
          artwork.any((image) =>
              image.image is AssetImage &&
              (image.image as AssetImage).assetName ==
                  'assets/emoji/blockchain-technology.png'),
          isTrue);
      expect(tester.takeException(), isNull);
    }
  });
}
