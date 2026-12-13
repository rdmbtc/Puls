'use strict';

const { test, afterEach } = require('node:test');
const assert = require('node:assert/strict');
const { HermesClient } = require('./index.cjs');
const originalFetch = global.fetch;
const id = 'ab'.repeat(32);
const otherId = `0x${'cd'.repeat(32)}`;
const valid = { binary: { encoding: 'hex', data: ['aabb', '0123'] } };
const json = (body, init) => new Response(JSON.stringify(body), init);
afterEach(() => { global.fetch = originalFetch; });

test('preserves URL base path, repeated IDs, options, headers and hex output', async () => {
  global.fetch = async (input, options) => {
    const url = new URL(input);
    assert.equal(url.pathname, '/custom/v2/updates/price/latest');
    assert.deepEqual(url.searchParams.getAll('ids[]'), [id, otherId]);
    assert.equal(url.searchParams.get('encoding'), 'hex');
    assert.equal(url.searchParams.get('ignore_invalid_price_ids'), 'true');
    assert.equal(url.searchParams.get('parsed'), 'false');
    assert.equal(options.method, 'GET');
    assert.equal(options.headers.get('authorization'), 'Bearer fixture');
    assert.equal(options.headers.get('x-custom'), 'request');
    assert.equal(options.headers.get('x-config'), 'config');
    return json({ ...valid, parsed: [{ ignored: true }] });
  };
  const client = new HermesClient('https://hermes.example/custom', {
    accessToken: 'fixture', headers: { 'X-Custom': 'initial', 'X-Config': 'config' },
  });
  assert.deepEqual(await client.getLatestPriceUpdates([id, otherId], {
    encoding: 'hex', parsed: false, ignoreInvalidPriceIds: true,
  }, { headers: { 'X-Custom': 'request' } }), valid);
});

test('request authorization overrides configured headers and token', async () => {
  global.fetch = async (_, options) => {
    assert.equal(options.headers.get('authorization'), 'Bearer request-fixture');
    return json(valid);
  };
  const client = new HermesClient('https://hermes.example/', {
    accessToken: 'fixture', headers: { authorization: 'Bearer configured-fixture' },
  });
  await client.getLatestPriceUpdates([id], {}, { headers: { authorization: 'Bearer request-fixture' } });
});

test('rejects malformed JSON and malformed price data without retries', async () => {
  const bodies = [null, {}, { binary: {} }, { binary: { encoding: 'base64', data: ['aabb'] } },
    { binary: { encoding: 'hex', data: [] } }, { binary: { encoding: 'hex', data: [''] } },
    { binary: { encoding: 'hex', data: ['abc'] } }, { binary: { encoding: 'hex', data: ['zz'] } },
    { binary: { encoding: 'hex', data: [null] } }, { binary: { encoding: 'hex', data: Array(101).fill('aa') } }];
  let calls = 0;
  for (const body of bodies) {
    global.fetch = async () => { calls++; return json(body); };
    await assert.rejects(new HermesClient('https://hermes.example').getLatestPriceUpdates([id]), /Invalid Hermes price-update response/);
  }
  global.fetch = async () => { calls++; return new Response('private diagnostic body'); };
  await assert.rejects(new HermesClient('https://hermes.example').getLatestPriceUpdates([id]), { message: 'Invalid Hermes price-update response' });
  assert.equal(calls, bodies.length + 1);
});

test('bounds streamed response bytes and cancels the reader', async () => {
  let cancelled = false;
  global.fetch = async () => new Response(new ReadableStream({
    start(controller) {
      controller.enqueue(new Uint8Array(1024 * 1024));
      controller.enqueue(new Uint8Array(1));
    },
    cancel() { cancelled = true; },
  }));
  await assert.rejects(new HermesClient('https://hermes.example').getLatestPriceUpdates([id]), /exceeds size limit/);
  assert.equal(cancelled, true);
});

test('rejects oversized declared content length before reading', async () => {
  let cancelled = false;
  global.fetch = async () => new Response(new ReadableStream({ cancel() { cancelled = true; } }), {
    headers: { 'content-length': String(1024 * 1024 + 1) },
  });
  await assert.rejects(new HermesClient('https://hermes.example').getLatestPriceUpdates([id]), /exceeds size limit/);
  assert.equal(cancelled, true);
});

test('retries transient HTTP and network failures, then succeeds', async () => {
  let calls = 0;
  global.fetch = async () => {
    calls++;
    if (calls === 1) throw new Error('private transport diagnostic');
    if (calls === 2) return new Response('private retry body', { status: 429 });
    if (calls === 3) return new Response('private retry body', { status: 503 });
    return json(valid);
  };
  assert.deepEqual(await new HermesClient('https://hermes.example').getLatestPriceUpdates([id]), valid);
  assert.equal(calls, 4);
});

test('HTTP errors and transport errors do not expose response bodies or URLs', async () => {
  let calls = 0;
  global.fetch = async () => { calls++; return new Response('private error body', { status: 403 }); };
  await assert.rejects(new HermesClient('https://hermes.example/?private=fixture').getLatestPriceUpdates([id]), { message: 'Hermes HTTP 403' });
  assert.equal(calls, 1);
  global.fetch = async () => { calls++; throw new Error('private transport diagnostic'); };
  await assert.rejects(new HermesClient('https://hermes.example', { httpRetries: 1 }).getLatestPriceUpdates([id]), { message: 'Hermes network request failed' });
  assert.equal(calls, 3);
});

test('abort and timeout failures are not retried', async () => {
  for (const name of ['AbortError', 'TimeoutError']) {
    let calls = 0;
    global.fetch = async () => { calls++; throw new DOMException('private abort diagnostic', name); };
    await assert.rejects(new HermesClient('https://hermes.example').getLatestPriceUpdates([id]), { message: 'Hermes request aborted or timed out' });
    assert.equal(calls, 1);
  }
  let calls = 0;
  global.fetch = async () => { calls++; return json(valid); };
  await assert.rejects(new HermesClient('https://hermes.example').getLatestPriceUpdates([id], {}, {
    signal: AbortSignal.abort(),
  }), /aborted or timed out/);
  assert.equal(calls, 0);
});

test('cancels a stalled body when the caller aborts', async () => {
  const controller = new AbortController();
  let cancelled = false;
  let calls = 0;
  global.fetch = async () => {
    calls++;
    queueMicrotask(() => controller.abort());
    return new Response(new ReadableStream({ cancel() { cancelled = true; } }));
  };
  await assert.rejects(new HermesClient('https://hermes.example').getLatestPriceUpdates([id], {}, {
    signal: controller.signal,
  }), /aborted or timed out/);
  assert.equal(cancelled, true);
  assert.equal(calls, 1);
});

test('rejects invalid IDs and unsupported options before requesting', async () => {
  let calls = 0;
  global.fetch = async () => { calls++; return json(valid); };
  const client = new HermesClient('https://hermes.example');
  for (const ids of [null, [], [''], ['0x1234'], ['g'.repeat(64)], Array(101).fill(id)]) {
    await assert.rejects(client.getLatestPriceUpdates(ids), /Invalid Hermes price feed IDs/);
  }
  for (const options of [{ encoding: 'base64' }, { parsed: true }, { unknown: true }, { ignoreInvalidPriceIds: 'yes' }]) {
    await assert.rejects(client.getLatestPriceUpdates([id], options), /Unsupported Hermes price-update options/);
  }
  assert.equal(calls, 0);
});

test('supports CommonJS and ESM named imports', async () => {
  const imported = await import('./index.cjs');
  assert.equal(imported.HermesClient, HermesClient);
  assert.equal(typeof new imported.HermesClient('https://hermes.example').getLatestPriceUpdates, 'function');
});
