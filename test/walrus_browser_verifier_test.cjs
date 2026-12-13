const test = require('node:test');
const assert = require('node:assert/strict');
const vm = require('node:vm');
const fs = require('node:fs');
const path = require('node:path');
const { webcrypto } = require('node:crypto');

const source = fs.readFileSync(path.join(__dirname, '../web/index.html'), 'utf8');
const verifier = source.match(/window\.verifyWalrusProofSha256 = async function[\s\S]*?\n    };/)[0];
const blob = 'test_blob_123';
const bytes = new TextEncoder().encode('{"proof":"stored"}');

async function verify(recordUrl, rejectDirect = false) {
  const requests = [];
  const context = {
    window: { location: { origin: 'https://app.pulsmarket.tech' } },
    URL, TextDecoder, Uint8Array, crypto: webcrypto,
    fetch: async url => {
      requests.push(url);
      if (rejectDirect && String(url).startsWith('https://aggregator.')) {
        throw new Error('CORS');
      }
      return { ok: true, arrayBuffer: async () => bytes.buffer };
    },
  };
  vm.runInNewContext(verifier, context);
  const expected = '0x' + Buffer.from(await webcrypto.subtle.digest('SHA-256', bytes)).toString('hex');
  const result = JSON.parse(await context.window.verifyWalrusProofSha256(
    blob, expected, 'https://puls-api.mercenta.xyz', recordUrl,
  ));
  return { requests, result };
}

test('Walrus verification preserves Mainnet and historical Testnet through CORS fallback', async () => {
  for (const network of ['mainnet', 'testnet']) {
    const url = `https://aggregator.walrus-${network}.walrus.space/v1/blobs/${blob}`;
    const { requests, result } = await verify(url, true);
    assert.deepEqual(requests, [url, `/api/walrus/blob/${blob}?network=${network}`]);
    assert.equal(result.matched, true);
    assert.equal(result.usedProxyFallback, true);
  }
});

test('unknown storage networks use the proxy without assuming Testnet', async () => {
  const { requests, result } = await verify('');
  assert.deepEqual(requests, [`/api/walrus/blob/${blob}`]);
  assert.equal(result.matched, true);
});

test('a URL for a different blob cannot override the recorded content address', async () => {
  const { requests, result } = await verify('https://aggregator.walrus-mainnet.walrus.space/v1/blobs/other');
  assert.deepEqual(requests, [`/api/walrus/blob/${blob}`]);
  assert.equal(result.matched, true);
});
