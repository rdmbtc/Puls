// Vercel serverless proxy for GET /api/walrus/blob/:blobId
// Proxies raw bytes from Walrus Testnet Aggregator as a CORS fallback.

const WALRUS_AGGREGATOR_BASE = 'https://aggregator.walrus-testnet.walrus.space/v1/blobs';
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

  try {
    const upstream = await fetch(`${WALRUS_AGGREGATOR_BASE}/${encodeURIComponent(blobId)}`);
    if (!upstream.ok) {
      res.statusCode = upstream.status;
      res.setHeader('Content-Type', 'application/json; charset=utf-8');
      return res.end(JSON.stringify({ error: `Walrus aggregator returned ${upstream.status}`, blobId }));
    }

    const bytes = Buffer.from(await upstream.arrayBuffer());
    res.statusCode = 200;
    res.setHeader('Content-Type', upstream.headers.get('content-type') || 'application/octet-stream');
    res.setHeader('Content-Length', bytes.length);
    res.setHeader('Cache-Control', 'public, max-age=31536000, immutable');
    res.setHeader('Access-Control-Allow-Origin', '*');
    res.setHeader('X-Walrus-Blob-Id', blobId);
    return res.end(bytes);
  } catch (err) {
    res.statusCode = 502;
    res.setHeader('Content-Type', 'application/json; charset=utf-8');
    return res.end(JSON.stringify({ error: 'Failed to proxy Walrus blob', details: err.message }));
  }
};
