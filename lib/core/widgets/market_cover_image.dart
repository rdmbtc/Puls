import 'package:flutter/material.dart';

import '../config.dart';
import '../theme/app_theme.dart';
import '../utils/market_image.dart';

/// Market artwork with bundled artwork while loading and after source failures.
class MarketCoverImage extends StatelessWidget {
  const MarketCoverImage({
    super.key,
    required this.url,
    required this.question,
    this.category = '',
    this.width,
    this.height,
    this.fit = BoxFit.cover,
  });

  final String url, question, category;
  final double? width, height;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final source = proxifyImageUrl(url);
    final fallback = ColoredBox(
      color: context.puls.surfaceRaised,
      child: LayoutBuilder(builder: (context, constraints) {
        final edge = constraints.biggest.shortestSide;
        return Padding(
          padding: EdgeInsets.all(edge.isFinite ? edge * .14 : 10),
          child: Image.asset(marketFallbackAsset(category, question),
              fit: BoxFit.contain, excludeFromSemantics: true),
        );
      }),
    );

    Widget artwork;
    if (source.isEmpty) {
      artwork = fallback;
    } else if (source.startsWith('assets/')) {
      artwork =
          Image.asset(source, fit: fit, errorBuilder: (_, __, ___) => fallback);
    } else {
      Widget remote(String imageUrl, {bool retryOriginal = true}) =>
          Image.network(
            imageUrl,
            fit: fit,
            width: width ?? double.infinity,
            height: height,
            // Cap one decode dimension to preserve the original aspect ratio.
            cacheHeight: height == null || !height!.isFinite
                ? null
                : (height! * (MediaQuery.maybeDevicePixelRatioOf(context) ?? 1))
                    .round()
                    .clamp(64, 1600),
            frameBuilder: (_, child, frame, synchronous) =>
                synchronous || frame != null ? child : fallback,
            errorBuilder: (_, __, ___) {
              // Older persisted feeds already contain the proxy URL.
              final parsed = Uri.tryParse(url.trim());
              final original = parsed?.path == '/api/image-proxy'
                  ? parsed?.queryParameters['url'] ?? url.trim()
                  : url.trim();
              if (retryOriginal &&
                  original != source &&
                  (original.startsWith('https://') ||
                      original.startsWith('http://'))) {
                return remote(original, retryOriginal: false);
              }
              return fallback;
            },
          );
      artwork = remote(source);
    }
    return Semantics(
      image: true,
      label: 'Market artwork: $question',
      child: SizedBox(width: width, height: height, child: artwork),
    );
  }
}
