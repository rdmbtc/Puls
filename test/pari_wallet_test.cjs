const test = require('node:test');
const assert = require('node:assert/strict');
const vm = require('node:vm');
const fs = require('node:fs');
const source = fs.readFileSync(require('node:path').join(__dirname, '../web/pari_wallet.js'), 'utf8');
const factory = '0xa7d3cdf467d1593206458a3cec725a3368312bee';
const user = '0x1111111111111111111111111111111111111111';
const config = JSON.stringify({ chainId: 5042002, factory, trustedFactory: factory,
  usdc: '0x3600000000000000000000000000000000000000', maxFeeBps: 500, feeBps: 200 });
function harness(options = {}) {
  const calls = [];
  let changed = false;
  let now = 1800000000000;
  let marketReads = 0;
  const requests = [];
  const listeners = new Map();
  class DeviceDate extends Date {
    static now() { return now; }
  }
  const tx = (name) => ({ hash: options.validHashes ? '0x' + 'a'.repeat(64) : `0x${name}`, wait: async () => {
    if (options.waitFor) await options.waitFor;
    if (options.timeout === name) throw Object.assign(new Error('timeout'), { code: 'TIMEOUT' });
    if (options.confirmationError === name) throw new Error('rpc disconnected');
    if (options.changeAccount && name === 'approval') changed = true;
    if (options.expireAfterApproval && name === 'approval') now = 1900000000000;
    return { status: 1 };
  } });
  class BrowserProvider {
    async getSigner() { return { getAddress: async () => options.account ?? user }; }
    async getFeeData() {
      if (options.expireWhileFees) now = 1900000000000;
      return { gasPrice: 1n, maxFeePerGas: 1n };
    }
  }
  class Contract {
    constructor(address) { this.address = address; }
    async isBlacklisted() { return !!options.blocked; }
    async allowance() { return options.approved ? 1000000000000n : 0n; }
    async approve(...args) { calls.push(['approve', ...args]); return tx('approval'); }
    async bet(...args) { calls.push(['bet', ...args]); return tx('bet'); }
    async claim(...args) { calls.push(['claim', ...args]); return tx('claim'); }
  }
  const storage = new Map();
  const window = { confirm: text => {
    calls.push(['confirm', text]);
    if (options.expireWhileConfirming) now = 1900000000000;
    return options.confirm ?? true;
  }, localStorage: {
    getItem: key => storage.get(key) ?? null,
    setItem: (key, value) => storage.set(key, value),
    removeItem: key => storage.delete(key),
  }, ethers: { BrowserProvider, Contract }, ethereum: { on: (event, listener) => {
    const registered = listeners.get(event) ?? [];
    registered.push(listener);
    listeners.set(event, registered);
  }, request: async ({ method }) => {
    if (options.providerError) throw new Error('SECRET_PROVIDER_PAYLOAD');
    if (method === 'eth_chainId') return options.wrongChain ? '0x1' : '0x4cef52';
    if (method === 'wallet_switchEthereumChain') return null;
    if (method === 'eth_requestAccounts' || method === 'eth_accounts') return [changed ? factory : user];
    throw new Error('Unexpected wallet method');
  } } };
  const context = { window, ethers: window.ethers, Date: DeviceDate, AbortSignal, fetch: async (url, init) => ({ ok: true, json: async () => {
    requests.push(url);
    if (init?.method === 'POST') {
      calls.push(['receipt', url, JSON.parse(init.body)]);
      if (options.rpcError) throw new Error('unavailable');
      return { result: options.receiptStatus == null ? null : {
        transactionHash: JSON.parse(init.body).params[0], status: options.receiptStatus,
      } };
    }
    const identity = { ok: true, mode: 'pari-mutuel', factory: options.evilFactory ? user : factory };
    if (url.split('?')[0].endsWith('status')) return { ...identity, enabled: true };
    if (url.includes('/markets/')) {
      const snapshot = options.markets?.[Math.min(marketReads++, options.markets.length - 1)] ?? {};
      return { ok: true, market: {
        id: options.wrongMarket ? 1 : 0, resolved: false, deadline: options.expired ? 1700000000 : 1850000000,
        oneSided: false, multiplierYes: '2.96', multiplierNo: '1.49', ...snapshot,
      } };
    }
    if (url.includes('/preview/')) return {
      ok: true, marketId: options.wrongPreview ? 1 : 0, user,
      onChain: '2.96', claimed: false, canClaim: true, ...options.preview,
    };
    return { ...identity, usdc: '0x3600000000000000000000000000000000000000', feeBps: 200, maxFeeBps: 500, marketCount: 1 };
  } }) };
  vm.runInNewContext(source, context);
  return { window, calls, storage, requests, listeners };
}

test('pari connect replaces the shared cached wallet address with the connected account', async () => {
  const { window } = harness();
  window._walletAddress = factory;
  const result = JSON.parse(await window.pulsPariConnect(config));
  assert.equal(result.address, user);
  assert.equal(window._walletAddress, user);
  assert.equal(await window._walletSigner.getAddress(), user);
});

test('pari account changes and disconnect update shared identity without duplicate listeners', async () => {
  const options = {};
  const { window, listeners } = harness(options);
  const changes = [];
  window._onWalletChanged = address => changes.push(address);
  await window.pulsPariConnect(config);
  await window.pulsPariConnect(config);
  assert.equal(listeners.get('accountsChanged').length, 1);

  options.account = factory;
  await listeners.get('accountsChanged')[0]([factory]);
  assert.equal(window._walletAddress, factory);
  assert.equal(await window._walletSigner.getAddress(), factory);
  await listeners.get('accountsChanged')[0]([]);
  assert.equal(window._walletAddress, null);
  assert.equal(window._walletSigner, null);
  assert.deepEqual(changes, [factory, null]);
});

test('pari connect supports wallets without an account event API', async () => {
  const { window } = harness();
  delete window.ethereum.on;
  const result = JSON.parse(await window.pulsPariConnect(config));
  assert.equal(result.address, user);
  assert.equal(window._walletAddress, user);
});
test('approves exact micro-USDC then invokes mapping factory bet(id,side,amount)', async () => {
  const { window, calls } = harness();
  const result = JSON.parse(await window.pulsPariBet(config, '0', true, '1234567'));
  assert.equal(result.txHash, '0xbet');
  assert.equal(calls[0][0], 'approve');
  assert.equal(calls[0][1], factory);
  assert.equal(calls[0][2], 1234567n);
  assert.equal(calls[1][0], 'bet');
  assert.deepEqual(calls[1].slice(1, 4), [0n, true, 1234567n]);
  assert.ok(calls.every(call => call.at(-1).maxFeePerGas >= 20000000000n));
  assert.equal(window.pulsPariSell, undefined);
});
test('rejects forged API factory and wrong chain before approval', async () => {
  for (const options of [{ evilFactory: true }, { wrongChain: true }, { blocked: true }]) {
    const { window, calls } = harness(options);
    const result = JSON.parse(await window.pulsPariBet(config, '0', false, '1000000'));
    assert.ok(result.error);
    assert.equal(calls.length, 0);
  }
});

test('historical factories cannot be reconfigured as trusted approval spenders', async () => {
  for (const historical of ['0x6de2a2af6a3523fe09348e400e6524b9bd94b7ec', '0x92c2fd35c0f1a501993be8e0fdae7caa34a8b80b']) {
    const { window, calls, requests } = harness();
    const stale = JSON.stringify({ ...JSON.parse(config), factory: historical, trustedFactory: historical });
    const result = JSON.parse(await window.pulsPariBet(stale, '0', true, '1000000'));
    assert.match(result.error, /Untrusted/);
    assert.equal(calls.length, 0);
    assert.equal(requests.length, 0);
  }
});
test('rejects stale account after approval and never leaks provider error', async () => {
  const changed = harness({ changeAccount: true });
  const result = JSON.parse(await changed.window.pulsPariBet(config, '0', true, '1000000'));
  assert.match(result.error, /account changed/);
  assert.equal(changed.calls.length, 1);
  const provider = harness({ providerError: true });
  const hidden = await provider.window.pulsPariClaim(config, '0');
  assert.ok(!hidden.includes('SECRET_PROVIDER_PAYLOAD'));
});
test('claims through factory with marketId and no token approval', async () => {
  const { window, calls } = harness();
  const result = JSON.parse(await window.pulsPariClaim(config, '0'));
  assert.equal(result.txHash, '0xclaim');
  assert.equal(calls.length, 1);
  assert.equal(calls[0][0], 'claim');
  assert.equal(calls[0][1], 0n);
});

test('approval timeout never sends a bet and unresolved confirmations remain pending', async () => {
  const approval = harness({ timeout: 'approval' });
  const waiting = JSON.parse(await approval.window.pulsPariBet(config, '0', true, '1000000'));
  assert.equal(waiting.pending, true);
  assert.equal(waiting.approvalTxHash, '0xapproval');
  assert.equal(waiting.txHash, undefined);
  assert.equal(approval.calls.length, 1);
  for (const options of [{ timeout: 'claim' }, { confirmationError: 'claim' }]) {
    const { window } = harness(options);
    const result = JSON.parse(await window.pulsPariClaim(config, '0'));
    assert.equal(result.pending, true);
    assert.equal(result.txHash, '0xclaim');
  }
});

test('receipts use pinned public RPC and unlock only on a mined status', async () => {
  const hash = '0x' + 'a'.repeat(64);
  for (const options of [{}, { rpcError: true }, { receiptStatus: '0x1' }, { receiptStatus: '0x0' }]) {
    const { window, calls } = harness(options);
    const result = JSON.parse(await window.pulsPariReceipt(config, hash));
    assert.equal(calls[0][1], 'https://rpc.testnet.arc.io');
    assert.equal(calls[0][2].method, 'eth_getTransactionReceipt');
    assert.equal(result.pending, options.receiptStatus == null);
    if (options.receiptStatus === '0x0') assert.match(result.error, /reverted/);
    if (options.receiptStatus === '0x1') assert.equal(result.error, undefined);
  }
});

test('connected account identity is rechecked before a write', async () => {
  const { window, calls } = harness();
  const changed = JSON.stringify({ ...JSON.parse(config), expectedAddress: factory });
  const result = JSON.parse(await window.pulsPariClaim(changed, '0'));
  assert.match(result.error, /account changed/);
  assert.equal(calls.length, 0);
});

test('broadcast persists pending before wait and another call sends nothing', async () => {
  let release;
  const waitFor = new Promise(resolve => { release = resolve; });
  const { window, calls, storage } = harness({ validHashes: true, waitFor });
  const first = window.pulsPariClaim(config, '0');
  await new Promise(resolve => setImmediate(resolve));
  const key = `pari_claim_5042002_${factory}_0_${user}_pending`;
  assert.equal(JSON.parse(storage.get(key)).kind, 'claim');
  const second = JSON.parse(await window.pulsPariClaim(config, '0'));
  assert.equal(second.pending, true);
  assert.equal(calls.filter(call => call[0] === 'claim').length, 1);
  release();
  await first;
  assert.equal(storage.get(key), undefined);
  assert.equal(storage.get(key.slice(0, -8)), 'confirmed');
});

test('device deadline blocks sends before approval and after a delayed approval', async () => {
  for (const options of [{ expired: true }, { expireWhileFees: true }, { expireAfterApproval: true }]) {
    const { window, calls } = harness(options);
    const result = JSON.parse(await window.pulsPariBet(config, '0', true, '1000000'));
    assert.match(result.error, /Betting has closed/);
    assert.equal(calls.filter(call => call[0] === 'bet').length, 0);
    assert.equal(calls.filter(call => call[0] === 'approve').length, options.expireAfterApproval ? 1 : 0);
  }
});

test('a market snapshot with another ID never triggers a write', async () => {
  const { window, calls } = harness({ wrongMarket: true });
  const result = JSON.parse(await window.pulsPariBet(config, '0', false, '1000000'));
  assert.match(result.error, /snapshot/);
  assert.equal(calls.length, 0);
});

test('claim rechecks canClaim, claimed, amount and identity before paying gas', async () => {
  for (const options of [
    { preview: { canClaim: false } }, { preview: { canClaim: undefined } },
    { preview: { claimed: true } }, { preview: { onChain: '0.000000' } },
    { wrongPreview: true }, { preview: { user: factory } },
  ]) {
    const { window, calls, requests } = harness(options);
    const result = JSON.parse(await window.pulsPariClaim(config, '0'));
    assert.ok(result.error);
    assert.equal(calls.length, 0);
    assert.ok(requests.some(url => url.includes('/preview/0?user=' + user + '&chainId=5042002&factory=' + factory)));
  }
});

test('post-approval multiplier drop over five percent asks again and cancellation sends no bet', async () => {
  const { window, calls } = harness({ confirm: false, markets: [
    { multiplierYes: '2.96' }, { multiplierYes: '2.81' },
  ] });
  const result = JSON.parse(await window.pulsPariBet(config, '0', true, '1000000'));
  assert.match(result.error, /cancelled/);
  assert.deepEqual(calls.map(call => call[0]), ['approve', 'confirm']);
  assert.equal(calls[1][1], 'The payout multiplier changed from ×2.96 to ×2.81. Continue?');
});

test('accepted quote refreshes again and never submits after the confirmation expires', async () => {
  const { window, calls } = harness({ confirm: true, expireWhileConfirming: true, markets: [
    { multiplierYes: '2.96' }, { multiplierYes: '2.81' },
  ] });
  const result = JSON.parse(await window.pulsPariBet(config, '0', true, '1000000'));
  assert.match(result.error, /Betting has closed/);
  assert.equal(calls.filter(call => call[0] === 'bet').length, 0);
});

test('exactly five percent does not prompt and contract bps odds are compared exactly', async () => {
  for (const markets of [
    [{ multiplierYes: '2.96' }, { multiplierYes: '2.812' }],
    [{ multiplierYesBps: '30000' }, { multiplierYesBps: '28500' }],
  ]) {
    const { window, calls } = harness({ approved: true, markets });
    const result = JSON.parse(await window.pulsPariBet(config, '0', true, '1000000'));
    assert.equal(result.error, undefined);
    assert.deepEqual(calls.map(call => call[0]), ['bet']);
  }
});

test('accepted post-approval quote sends with refreshed API odds and no client pool formula', async () => {
  const { window, calls, requests } = harness({ markets: [
    { multiplierNo: '1.49' }, { multiplierNo: '1.40' },
  ] });
  const result = JSON.parse(await window.pulsPariBet(config, '0', false, '1000000'));
  assert.equal(result.error, undefined);
  assert.deepEqual(calls.map(call => call[0]), ['approve', 'confirm', 'bet']);
  assert.equal(requests.filter(url => url.split('?')[0].endsWith('/markets/0')).length, 3);
});

test('the accepted UI multiplier remains the baseline across initial bridge refresh and approval', async () => {
  const { window, calls } = harness({ confirm: false, markets: [
    { multiplierYes: '2.85' }, { multiplierYes: '2.80' },
  ] });
  const accepted = JSON.stringify({ ...JSON.parse(config), expectedMultiplier: '2.96' });
  const result = JSON.parse(await window.pulsPariBet(accepted, '0', true, '1000000'));
  assert.match(result.error, /cancelled/);
  assert.equal(calls.find(call => call[0] === 'confirm')[1], 'The payout multiplier changed from ×2.96 to ×2.80. Continue?');
  assert.equal(calls.filter(call => call[0] === 'bet').length, 0);
});

test('an initial drop from the accepted UI quote asks before spending approval gas', async () => {
  const { window, calls } = harness({ confirm: false, markets: [{ multiplierYes: '2.80' }] });
  const accepted = JSON.stringify({ ...JSON.parse(config), expectedMultiplier: '2.96' });
  const result = JSON.parse(await window.pulsPariBet(accepted, '0', true, '1000000'));
  assert.match(result.error, /cancelled/);
  assert.deepEqual(calls.map(call => call[0]), ['confirm']);
});

test('a pool becoming one-sided after approval requires a refund confirmation and cancellation sends no bet', async () => {
  const { window, calls } = harness({ confirm: false, markets: [
    { multiplierYes: '2.96' }, { oneSided: true, multiplierYes: null, multiplierNo: null },
  ] });
  const result = JSON.parse(await window.pulsPariBet(config, '0', true, '1000000'));
  assert.match(result.error, /cancelled/);
  assert.deepEqual(calls.map(call => call[0]), ['approve', 'confirm']);
  assert.equal(calls[1][1], 'The pool is now one-sided. All stakes will be refunded 1:1 at settlement, with no fee. Continue?');
  assert.ok(!calls[1][1].includes('×'));
});

test('accepting a one-sided refund rechecks the snapshot and submits once without a multiplier', async () => {
  const { window, calls, requests } = harness({ markets: [
    { multiplierYes: '2.96' }, { oneSided: true, multiplierYes: null, multiplierNo: null },
  ] });
  const result = JSON.parse(await window.pulsPariBet(config, '0', true, '1000000'));
  assert.equal(result.error, undefined);
  assert.deepEqual(calls.map(call => call[0]), ['approve', 'confirm', 'bet']);
  assert.equal(requests.filter(url => url.split('?')[0].endsWith('/markets/0')).length, 3);
});

test('a one-sided confirmation that crosses the device deadline never sends a bet', async () => {
  const { window, calls } = harness({ expireWhileConfirming: true, markets: [
    { multiplierYes: '2.96' }, { oneSided: true, multiplierYes: null, multiplierNo: null },
  ] });
  const result = JSON.parse(await window.pulsPariBet(config, '0', true, '1000000'));
  assert.match(result.error, /Betting has closed/);
  assert.deepEqual(calls.map(call => call[0]), ['approve', 'confirm']);
});
