const test = require('node:test');
const assert = require('node:assert/strict');
const vm = require('node:vm');
const fs = require('node:fs');
const path = require('node:path');
const source = fs.readFileSync(path.join(__dirname, '../web/legacy_wallet.js'), 'utf8');
const market = '0x1111111111111111111111111111111111111111';
const user = '0x2222222222222222222222222222222222222222';
const other = '0x3333333333333333333333333333333333333333';
const factory = '0x92c2fd35c0f1a501993be8e0fdae7caa34a8b80b';
const hash = '0x' + 'a'.repeat(64);
function harness(options = {}) {
  const sends = [], reads = [], storage = new Map();
  let chain = options.chain ?? 5042002;
  let account = user;
  const tx = kind => ({ hash, wait: async () => {
    if (kind === 'approval' && options.changeChain) chain = 5042;
    if (kind === 'approval' && options.changeAccount) account = other;
    if (options.timeout === kind) throw new Error('transport error with PRIVATE_PAYLOAD');
    return { status: options.revert === kind ? 0 : 1 };
  }});
  class JsonRpcProvider {
    constructor(url, expected) { reads.push(['rpc', url, expected]); }
    async getNetwork() { return { chainId: options.rpcChain ?? 5042002 }; }
    destroy() {}
  }
  class BrowserProvider {
    async getSigner() { return { getAddress: async () => account }; }
    async getTransactionReceipt() { return options.receipt ?? null; }
  }
  class Contract {
    constructor(address) { this.address = address; }
    async allMarkets() { reads.push(['factory', this.address]); return options.markets ?? [market]; }
    async allowance() { return options.approved ? 100000000000n : 0n; }
    async approve(spender, amount) { sends.push(['approve', spender, amount]); return tx('approval'); }
    async buyYes(amount) { sends.push(['buyYes', this.address, amount]); return tx('buy'); }
    async buyNo(amount) { sends.push(['buyNo', this.address, amount]); return tx('buy'); }
    async sellYes(amount) { sends.push(['sellYes', this.address, amount]); return tx('sell'); }
    async sellNo(amount) { sends.push(['sellNo', this.address, amount]); return tx('sell'); }
    async claim() { sends.push(['claim', this.address]); return tx('claim'); }
  }
  const window = { ethers: { JsonRpcProvider, BrowserProvider, Contract }, _walletAddress: user,
    ethereum: { request: async ({ method }) => {
      if (options.providerError) throw new Error('PRIVATE_PAYLOAD');
      if (method === 'eth_chainId') return '0x' + chain.toString(16);
      if (method === 'eth_accounts') return [account];
      throw new Error('Unexpected request');
    }}, localStorage: {
      getItem: key => storage.get(key) ?? null,
      setItem: (key, value) => {
        if (options.storageDisabled || (options.storageFailsAfterBroadcast && !key.endsWith('_probe'))) throw new Error('storage full');
        storage.set(key, value);
      },
      removeItem: key => storage.delete(key),
    }};
  vm.runInNewContext(source, { window, ethers: window.ethers });
  return { window, sends, reads, storage };
}
test('legacy buy verifies pinned factory, approves only the amount, then confirms the chosen side', async () => {
  const h = harness();
  assert.deepEqual(JSON.parse(await h.window.buyPositionOnChain(false, '2.500001', market, user)), { txHash: hash });
  assert.deepEqual(h.reads, [['rpc', 'https://rpc.testnet.arc.io', 5042002], ['factory', factory]]);
  assert.deepEqual(h.sends, [['approve', market, 2500001n], ['buyNo', market, 2500001n]]);
  assert.equal(h.storage.size, 0);
});
test('legacy sale and claim use address based contracts without approving USDC', async () => {
  const h = harness();
  assert.equal(JSON.parse(await h.window.sellPositionOnChain(true, '1.000001', market, user)).txHash, hash);
  assert.equal(JSON.parse(await h.window.claimOnChain(market, user)).txHash, hash);
  assert.deepEqual(h.sends, [['sellYes', market, 1000001n], ['claim', market]]);
});
test('mainnet, account mismatch, numeric pari ID, and injected spenders cannot send transactions', async () => {
  for (const [options, addr, expected] of [
    [{ chain: 5042 }, market, user], [{}, market, other],
    [{}, '0', user], [{ markets: [other] }, market, user],
    [{ rpcChain: 5042 }, market, user],
  ]) {
    const h = harness(options);
    assert.ok(JSON.parse(await h.window.buyPositionOnChain(true, '1.0', addr, expected)).error);
    assert.deepEqual(h.sends, []);
  }
});
test('network or account changes during approval stop the market transaction', async () => {
  for (const options of [{ changeChain: true }, { changeAccount: true }]) {
    const h = harness(options);
    assert.ok(JSON.parse(await h.window.buyPositionOnChain(true, '1', market, user)).error);
    assert.deepEqual(h.sends, [['approve', market, 1000000n]]);
  }
});
test('invalid amounts stop before any wallet spend', async () => {
  for (const value of ['0', '-1', 'NaN', '1e5', '1.0000001', 'Infinity']) {
    const h = harness();
    assert.ok(JSON.parse(await h.window.buyPositionOnChain(true, value, market, user)).error);
    assert.deepEqual(h.sends, []);
  }
});
test('unknown confirmation persists the hash and blocks a duplicate send', async () => {
  const h = harness({ timeout: 'buy', approved: true });
  assert.match(JSON.parse(await h.window.buyPositionOnChain(true, '1', market, user)).error, /pending/);
  assert.equal(h.storage.size, 1);
  assert.match(JSON.parse(await h.window.buyPositionOnChain(true, '1', market, user)).error, /pending/);
  assert.deepEqual(h.sends, [['buyYes', market, 1000000n]]);
});
test('disabled storage prevents sending, and storage failing after broadcast keeps an in-memory pending lock', async () => {
  const disabled = harness({ storageDisabled: true });
  assert.match(JSON.parse(await disabled.window.buyPositionOnChain(true, '1', market, user)).error, /storage/);
  assert.deepEqual(disabled.sends, []);
  const h = harness({ storageFailsAfterBroadcast: true, timeout: 'buy', approved: true });
  assert.match(JSON.parse(await h.window.buyPositionOnChain(true, '1', market, user)).error, /pending/);
  assert.match(JSON.parse(await h.window.buyPositionOnChain(true, '1', market, user)).error, /pending/);
  assert.deepEqual(h.sends, [['buyYes', market, 1000000n]]);
});
test('reverted receipts and provider internals are never reported as a completed trade', async () => {
  for (const options of [{ revert: 'buy', approved: true }, { providerError: true }]) {
    const h = harness(options);
    const reply = JSON.parse(await h.window.buyPositionOnChain(true, '1', market, user));
    assert.equal(reply.txHash, undefined);
    assert.ok(reply.error);
    assert.ok(!reply.error.includes('PRIVATE_PAYLOAD'));
  }
});
