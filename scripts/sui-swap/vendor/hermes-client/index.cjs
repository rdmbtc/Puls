'use strict';

// Deliberately implements only the hex price-update API used by Cetus 1.7.9.
// It does not expose Hermes streaming, generated schemas, or Zodios APIs.
const MAX_RESPONSE_BYTES = 1024 * 1024;
const MAX_PRICE_IDS = 100;
const sleep = (milliseconds) => new Promise((resolve) => setTimeout(resolve, milliseconds));
const invalidResponse = () => new Error('Invalid Hermes price-update response');

async function readBoundedJson(response, signal) {
  const declared = response.headers.get('content-length');
  if (declared !== null && (!/^\d+$/.test(declared) || Number(declared) > MAX_RESPONSE_BYTES)) {
    await response.body?.cancel().catch(() => {});
    throw new Error('Hermes response exceeds size limit');
  }
  if (!response.body) throw invalidResponse();
  const reader = response.body.getReader();
  const onAbort = () => { reader.cancel().catch(() => {}); };
  signal.addEventListener('abort', onAbort, { once: true });
  if (signal.aborted) onAbort();
  const chunks = [];
  let total = 0;
  try {
    while (true) {
      if (signal.aborted) throw new Error('Hermes request aborted or timed out');
      const { done, value } = await reader.read();
      if (signal.aborted) throw new Error('Hermes request aborted or timed out');
      if (done) break;
      total += value.byteLength;
      if (total > MAX_RESPONSE_BYTES) {
        await reader.cancel().catch(() => {});
        throw new Error('Hermes response exceeds size limit');
      }
      chunks.push(value);
    }
  } finally {
    signal.removeEventListener('abort', onAbort);
    reader.releaseLock();
  }
  try {
    return JSON.parse(Buffer.concat(chunks, total).toString('utf8'));
  } catch {
    throw invalidResponse();
  }
}

class HermesClient {
  constructor(baseURL, config = {}) {
    try {
      this.baseURL = new URL(`${baseURL}${String(baseURL).endsWith('/') ? '' : '/'}`);
      if (!['http:', 'https:'].includes(this.baseURL.protocol) || this.baseURL.username || this.baseURL.password) throw new Error();
      this.headers = new Headers(config.headers);
      if (config.accessToken !== undefined && !this.headers.has('authorization')) {
        this.headers.set('authorization', `Bearer ${config.accessToken}`);
      }
    } catch {
      throw new Error('Invalid Hermes client configuration');
    }
    this.timeout = config.timeout ?? 5000;
    this.httpRetries = config.httpRetries ?? 3;
    if (!Number.isInteger(this.timeout) || this.timeout < 1 || this.timeout > 2147483647 ||
        !Number.isInteger(this.httpRetries) || this.httpRetries < 0 || this.httpRetries > 3) {
      throw new Error('Invalid Hermes client configuration');
    }
  }

  async getLatestPriceUpdates(ids, options = {}, fetchOptions = {}) {
    if (!Array.isArray(ids) || ids.length < 1 || ids.length > MAX_PRICE_IDS ||
        !ids.every((id) => typeof id === 'string' && /^(?:0x)?[a-fA-F0-9]{64}$/.test(id))) {
      throw new Error('Invalid Hermes price feed IDs');
    }
    if (!options || (options.encoding !== undefined && options.encoding !== 'hex') ||
        (options.parsed !== undefined && options.parsed !== false) ||
        (options.ignoreInvalidPriceIds !== undefined && typeof options.ignoreInvalidPriceIds !== 'boolean') ||
        Object.keys(options).some((key) => !['encoding', 'parsed', 'ignoreInvalidPriceIds'].includes(key))) {
      throw new Error('Unsupported Hermes price-update options');
    }
    const url = new URL('./v2/updates/price/latest', this.baseURL);
    for (const id of ids) url.searchParams.append('ids[]', id);
    url.searchParams.set('encoding', 'hex');
    url.searchParams.set('parsed', 'false');
    for (const [key, value] of Object.entries(options)) {
      if (key !== 'encoding' && value !== undefined) {
        url.searchParams.set(key.replace(/[A-Z]/g, (letter) => `_${letter.toLowerCase()}`), String(value));
      }
    }
    let headers;
    try {
      headers = new Headers(this.headers);
      new Headers(fetchOptions.headers).forEach((value, key) => headers.set(key, value));
    } catch {
      throw new Error('Invalid Hermes request headers');
    }
    for (let attempt = 0; attempt <= this.httpRetries; attempt++) {
      const signal = AbortSignal.any([
        AbortSignal.timeout(this.timeout),
        ...(fetchOptions.signal ? [fetchOptions.signal] : []),
      ]);
      if (signal.aborted) throw new Error('Hermes request aborted or timed out');
      let response;
      try {
        response = await fetch(url.toString(), { ...fetchOptions, method: 'GET', signal, headers });
      } catch (error) {
        if (signal.aborted || ['AbortError', 'TimeoutError'].includes(error?.name)) {
          throw new Error('Hermes request aborted or timed out');
        }
        if (attempt === this.httpRetries) throw new Error('Hermes network request failed');
        await sleep(100 * 2 ** attempt);
        continue;
      }
      if (!response.ok) {
        await response.body?.cancel().catch(() => {});
        if ((response.status === 429 || response.status >= 500) && attempt < this.httpRetries) {
          await sleep(100 * 2 ** attempt);
          continue;
        }
        throw new Error(`Hermes HTTP ${response.status}`);
      }
      let data;
      try {
        data = await readBoundedJson(response, signal);
      } catch (error) {
        if (signal.aborted) throw new Error('Hermes request aborted or timed out');
        if (error?.message === 'Hermes response exceeds size limit' || error?.message === 'Invalid Hermes price-update response') throw error;
        throw new Error('Hermes response could not be read');
      }
      const binary = data?.binary;
      if (binary?.encoding !== 'hex' || !Array.isArray(binary.data) || binary.data.length < 1 ||
          binary.data.length > MAX_PRICE_IDS || !binary.data.every((value) =>
            typeof value === 'string' && value.length > 0 && value.length % 2 === 0 && /^[a-fA-F0-9]+$/.test(value))) {
        throw invalidResponse();
      }
      return { binary: { encoding: 'hex', data: binary.data } };
    }
  }
}

exports.HermesClient = HermesClient;
