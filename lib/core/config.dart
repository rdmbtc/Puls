const backendUrl = 'https://puls-api.mercenta.xyz'; // via Cloudflare Tunnel on VPS (HTTP/2 + HTTP/3 + WSS)
const factoryAddress = '0x92c2fd35c0f1a501993be8e0fdae7caa34a8b80b';
const appBaseUrl = 'https://pulsmarket.tech';
const appUrl = 'https://app.pulsmarket.tech'; // the product lives here; pulsmarket.tech is the landing

String proxifyImageUrl(String url) {
  final trimmed = url.trim();
  if (trimmed.isEmpty ||
      trimmed.startsWith(backendUrl) ||
      trimmed.startsWith('assets/') ||
      trimmed.startsWith('http://localhost')) {
    return trimmed;
  }
  // Never proxy non-HTTP strings (e.g. emoji placeholders like '💠' or '🪐') —
  // sending them to /api/image-proxy causes slow 400/500 errors.
  if (!(trimmed.startsWith('http://') || trimmed.startsWith('https://'))) {
    return '';
  }
  return '$backendUrl/api/image-proxy?url=${Uri.encodeComponent(trimmed)}';
}
