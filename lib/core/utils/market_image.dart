import '../config.dart';

/// Keep artwork supplied by the market or its event, including older API keys.
String marketImageUrl(Map<String, dynamic> json) {
  for (final key in ['image', 'imageUrl', 'image_url', 'icon']) {
    final value = json[key];
    if (value is String && proxifyImageUrl(value).isNotEmpty) {
      return value.trim();
    }
  }
  final events = json['events'];
  if (events is List) {
    for (final event in events.whereType<Map>()) {
      final image = marketImageUrl(Map<String, dynamic>.from(event));
      if (image.isNotEmpty) return image;
    }
  }
  return '';
}

/// Bundled artwork keeps markets visible when a source has no cover or is down.
String marketFallbackAsset(String category, String question) {
  final topic = '$category $question'.toLowerCase();
  if (RegExp(
          r'crypto|bitcoin|btc|ethereum|\beth\b|solana|token|walrus|blockchain')
      .hasMatch(topic)) {
    return 'assets/emoji/blockchain-technology.png';
  }
  if (RegExp(r'politic|election|president|trump|senate|congress|vote')
      .hasMatch(topic)) {
    return 'assets/emoji/privacy-policy.png';
  }
  if (RegExp(
          r'sport|soccer|football|basketball|tennis|league|world cup|\bfc\b|\bnba\b|\bnfl\b')
      .hasMatch(topic)) {
    return 'assets/emoji/trainers.png';
  }
  if (RegExp(r'movie|cinema|music|album|grammy|oscar|entertainment|culture')
      .hasMatch(topic)) {
    return 'assets/emoji/film-reel.png';
  }
  if (RegExp(r'\bai\b|agent|tech|openai|gpt|software').hasMatch(topic)) {
    return 'assets/emoji/processor.png';
  }
  if (RegExp(r'science|weather|climate|biotech').hasMatch(topic)) {
    return 'assets/emoji/biotech.png';
  }
  if (RegExp(r'finance|macro|fed|rate|inflation|stock|pool|lmsr|market')
      .hasMatch(topic)) {
    return 'assets/emoji/stocks.png';
  }
  return 'assets/logo.png';
}
