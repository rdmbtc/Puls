const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const source = fs.readFileSync(require('node:path').join(__dirname, '../web/browser_wallet.js'), 'utf8');
const address = '0x1111111111111111111111111111111111111111';
function harness(options = {}) {
  let chain = options.chain ?? 5042002;
  let accounts = [address];
  const calls = [], listeners = new Map();
  const ethereum = { on: (event, callback) => listeners.set(event, callback), request: async request => {
    calls.push(request);
    if (request.method === 'eth_chainId') return '0x' + chain.toString(16);
    if (['eth_accounts', 'eth_requestAccounts'].includes(request.method)) return accounts;
    if (request.method === 'wallet_switchEthereumChain') {
      if (options.decline) throw { code: 4001 };
      if (options.unknown) throw { code: 4902 };
      chain = Number(BigInt(request.params[0].chainId));
      return null;
    }
    if (request.method === 'wallet_addEthereumChain') {
      if (!options.stayWrong) chain = Number(BigInt(request.params[0].chainId));
      return null;
    }
    if (request.method === 'eth_call') return '0x12d687';
    throw new Error('Unexpected request');
  } };
  class BrowserProvider { async getSigner() { return { getAddress: async () => accounts[0] }; } }
  const window = { ethereum, ethers: { BrowserProvider } };
  vm.runInNewContext(source, { window, ethers: window.ethers });
  return { window, calls, listeners, setChain: value => chain = value,
    setAccounts: value => accounts = value };
}
for (const chainId of [5042, 5042002]) {
  test(`connect verifies Arc ${chainId} and balance reads that same chain`, async () => {
    const { window, calls } = harness({ chain: 1 });
    assert.equal(JSON.parse(await window.connectBrowserWallet(chainId)).address, address);
    const result = JSON.parse(await window.getBrowserWalletSnapshot(chainId));
    assert.equal(result.chainId, chainId);
    assert.equal(result.balance, '1234567');
    assert.ok(calls.some(call => call.method === 'wallet_switchEthereumChain' && Number(BigInt(call.params[0].chainId)) === chainId));
  });
}
test('declined or incomplete network switches never report a connected wallet', async () => {
  for (const options of [{ decline: true }, { unknown: true, stayWrong: true }]) {
    const { window } = harness(options);
    const result = JSON.parse(await window.connectBrowserWallet(5042));
    assert.ok(result.error);
    assert.equal(window.getBrowserWalletAddress(), '');
  }
});
test('unknown Arc Mainnet is added with the official RPC and verified afterwards', async () => {
  const { window, calls } = harness({ unknown: true });
  assert.equal(JSON.parse(await window.connectBrowserWallet(5042)).chainId, 5042);
  const added = calls.find(call => call.method === 'wallet_addEthereumChain').params[0];
  assert.equal(added.rpcUrls[0], 'https://rpc.mainnet.arc.io');
  assert.equal(added.nativeCurrency.decimals, 18);
});
test('switching chains externally clears balance availability and never prompts during polling', async () => {
  const { window, calls, setChain } = harness();
  await window.connectBrowserWallet(5042002);
  setChain(5042);
  const count = calls.length;
  const result = JSON.parse(await window.getBrowserWalletSnapshot(5042002));
  assert.ok(result.error);
  assert.equal(result.balance, undefined);
  assert.deepEqual(calls.slice(count).map(call => call.method), ['eth_accounts', 'eth_chainId']);
});
test('account removal and disconnect clear shared signer state without duplicate listeners', async () => {
  const { window, listeners, setAccounts } = harness();
  await window.connectBrowserWallet();
  await window.connectBrowserWallet();
  assert.equal(listeners.size, 3);
  setAccounts([]);
  listeners.get('accountsChanged')([]);
  assert.equal(window.getBrowserWalletAddress(), '');
  assert.equal(window._walletSigner, null);
  assert.deepEqual(JSON.parse(await window.getBrowserWalletSnapshot(5042002)), {});
  window.disconnectBrowserWallet();
  assert.equal(window._walletProvider, null);
});
