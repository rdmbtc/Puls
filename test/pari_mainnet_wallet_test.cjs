const test = require('node:test');
const assert = require('node:assert/strict');
const vm = require('node:vm');
const fs = require('node:fs');
const source = fs.readFileSync(require('node:path').join(__dirname, '../web/pari_wallet.js'), 'utf8');
const mainnet = '0x0a8deb889ba2d2b371db96b8b2ba6aed1c50ac5d';
const testnet = '0xa7d3cdf467d1593206458a3cec725a3368312bee';
const user = '0x1111111111111111111111111111111111111111';
const usdc = '0x3600000000000000000000000000000000000000';
const config = JSON.stringify({ chainId: 5042, trustedFactory: mainnet, factory: mainnet, usdc, feeBps: 200, maxFeeBps: 500, expectedAddress: user });
function harness(options = {}) {
  const calls = [], storage = new Map();
  const state = { chain: 5042 };
  class JsonRpcProvider {
    constructor(url) { calls.push(['rpc', url]); }
    async getNetwork() { return { chainId: options.wrongRpc ? 5042002n : 5042n }; }
    async getCode() { return options.missingCode ? '0x' : '0x1234'; }
    destroy() {}
  }
  class BrowserProvider {
    async getSigner() { return { getAddress: async () => user }; }
    async getFeeData() { return { gasPrice: 1n }; }
  }
  class Contract {
    constructor(address) { this.address = address; }
    async usdc() { return options.wrongCollateral ? user : usdc; }
    async feeBps() { return 200n; }
    async MAX_FEE() { return 500n; }
    async marketCount() { return 2n; }
    async getMarket(id) {
      calls.push(['market', this.address, id]);
      return { resolved: !!options.claim, deadline: 4102444800n, claimsClosed: false, poolYes: 1000000n, poolNo: 2000000n };
    }
    async multiplierBps() { return 29600n; }
    async previewClaim() { return 2960000n; }
    async claimed() { return false; }
    async isBlacklisted() { return false; }
    async allowance() { return 0n; }
    async approve(spender, amount) { calls.push(['approve', spender, amount]); return this.tx(); }
    async bet(...args) { calls.push(['bet', this.address, ...args]); return this.tx(); }
    async claim(...args) { calls.push(['claim', this.address, ...args]); return this.tx(); }
    tx() { return { hash: '0x' + 'a'.repeat(64), wait: async () => ({ status: 1 }) }; }
  }
  const window = { ethereum: {
    on() {},
    request: async request => {
      if (request.method === 'eth_chainId') return '0x' + state.chain.toString(16);
      if (request.method === 'wallet_switchEthereumChain') { state.chain = Number(BigInt(request.params[0].chainId)); return null; }
      if (['eth_requestAccounts', 'eth_accounts'].includes(request.method)) return [user];
      throw new Error('Unexpected request');
    },
  }, ethers: { JsonRpcProvider, BrowserProvider, Contract }, localStorage: {
    getItem: key => storage.get(key) ?? null,
    setItem: (key, value) => storage.set(key, value),
    removeItem: key => storage.delete(key),
  } };
  vm.runInNewContext(source, { window, ethers: window.ethers, AbortSignal, fetch: async url => {
    calls.push(['api', url]);
    if (options.offline) throw new Error('Backend offline');
    return { ok: true, json: async () => ({ ok: true, enabled: true, mode: 'pari-mutuel', factory: testnet, chainId: 5042002, usdc, feeBps: 200, maxFeeBps: 500, marketCount: 3 }) };
  } });
  return { window, calls };
}
test('Mainnet connect validates the pinned on-chain factory when API serves Testnet', async () => {
  const { window, calls } = harness();
  const result = JSON.parse(await window.pulsPariConnect(config));
  assert.equal(result.address, user);
  assert.ok(calls.some(call => call[0] === 'rpc' && call[1] === 'https://rpc.mainnet.arc.io'));
  assert.ok(calls.filter(call => call[0] === 'api').every(call => call[1].includes('chainId=5042&factory=' + mainnet)));
});
test('Mainnet bet never reads a Testnet numeric market ID or approves its factory', async () => {
  const { window, calls } = harness();
  const result = JSON.parse(await window.pulsPariBet(config, '1', true, '1000000'));
  assert.equal(result.error, undefined);
  assert.deepEqual(calls.find(call => call[0] === 'approve'), ['approve', mainnet, 1000000n]);
  assert.equal(calls.find(call => call[0] === 'bet')[1], mainnet);
  assert.ok(calls.filter(call => call[0] === 'market').every(call => call[1] === mainnet && call[2] === '1'));
});
test('Mainnet claims use on-chain identity and preview when API is offline', async () => {
  const { window, calls } = harness({ offline: true, claim: true });
  const result = JSON.parse(await window.pulsPariClaim(config, '1'));
  assert.equal(result.error, undefined);
  assert.equal(calls.find(call => call[0] === 'claim')[1], mainnet);
  assert.equal(calls.filter(call => call[0] === 'approve').length, 0);
});
test('wrong RPC chain, absent deployment and wrong USDC cannot send approvals or bets', async () => {
  for (const options of [{ wrongRpc: true }, { missingCode: true }, { wrongCollateral: true }]) {
    const { window, calls } = harness(options);
    assert.ok(JSON.parse(await window.pulsPariBet(config, '1', true, '1000000')).error);
    assert.equal(calls.filter(call => ['approve', 'bet'].includes(call[0])).length, 0);
  }
});
