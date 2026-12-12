// Vercel serverless proxy for GET /api/walrus/blob/:blobId
// Proxies Walrus mainnet and historical testnet bytes as a CORS fallback.

const WALRUS_AGGREGATORS = {
  mainnet: 'https://aggregator.walrus-mainnet.walrus.space/v1/blobs',
  testnet: 'https://aggregator.walrus-testnet.walrus.space/v1/blobs',
};
const BLOB_ID_REGEX = /^[a-zA-Z0-9_-]{8,128}$/;

module.exports = async (req, res) => {
  if (req.method === 'OPTIONS') {
    res.statusCode = 204;
    res.setHeader('Access-Control-Allow-Origin', '*');
    res.setHeader('Access-Control-Allow-Methods', 'GET, OPTIONS');
    return res.end();
  }

  if (req.method !== 'GET') {
    res.statusCode = 405;
    res.setHeader('Content-Type', 'application/json; charset=utf-8');
    return res.end(JSON.stringify({ error: 'Method not allowed' }));
  }

  const blobId = String(req.query.blobId || '').trim();
  if (!BLOB_ID_REGEX.test(blobId)) {
    res.statusCode = 400;
    res.setHeader('Content-Type', 'application/json; charset=utf-8');
    return res.end(JSON.stringify({ error: 'Invalid Walrus blobId format' }));
  }

  const network = req.query.network;
  if (network !== undefined && network !== 'mainnet' && network !== 'testnet') {
    res.statusCode = 400;
    res.setHeader('Content-Type', 'application/json; charset=utf-8');
    return res.end(JSON.stringify({ error: 'Invalid Walrus network' }));
  }
  const networks = network ? [network] : ['mainnet', 'testnet'];
  let lastStatus = 502;
  for (const selectedNetwork of networks) {
  try {
    const upstream = await fetch(`${WALRUS_AGGREGATORS[selectedNetwork]}/${encodeURIComponent(blobId)}`, {
      headers: { 'User-Agent': 'Puls-Proof-Verifier/1.0' },
      signal: AbortSignal.timeout(12000),
    });
    if (!upstream.ok) {
      lastStatus = upstream.status;
      continue;
    }

    const bytes = Buffer.from(await upstream.arrayBuffer());
    res.statusCode = 200;
    res.setHeader('Content-Type', upstream.headers.get('content-type') || 'application/octet-stream');
    res.setHeader('Content-Length', bytes.length);
    res.setHeader('Cache-Control', 'public, max-age=31536000, immutable');
    res.setHeader('Access-Control-Allow-Origin', '*');
    res.setHeader('X-Walrus-Blob-Id', blobId);
    res.setHeader('X-Walrus-Network', selectedNetwork);
    return res.end(bytes);
  } catch {
    lastStatus = 502;
  }
  }
  res.statusCode = lastStatus;
  res.setHeader('Content-Type', 'application/json; charset=utf-8');
  return res.end(JSON.stringify({ error: 'Failed to proxy Walrus blob', blobId }));
};
