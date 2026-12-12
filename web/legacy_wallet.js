(function () {
  'use strict';
  // Address-based prediction markets are the original Arc Testnet product.
  // Pari markets keep their independent (chain, factory, numeric ID) bridge.
  const CHAIN = 5042002;
  const RPC = 'https://rpc.testnet.arc.io';
  const FACTORY = '0x92c2fd35c0f1a501993be8e0fdae7caa34a8b80b';
  const USDC = '0x3600000000000000000000000000000000000000';
  const MARKET_ABI = [
    'function buyYes(uint256 amount)', 'function buyNo(uint256 amount)',
    'function sellYes(uint256 shares)', 'function sellNo(uint256 shares)',
    'function claim()',
  ];
  const TOKEN_ABI = [
    'function allowance(address owner,address spender) view returns (uint256)',
    'function approve(address spender,uint256 amount) returns (bool)',
  ];
  class LegacyError extends Error {}
  const active = new Set();
  const pendingMemory = new Map();
  function remember(key, pending) {
    pendingMemory.set(key, pending);
    try { window.localStorage.setItem(key, JSON.stringify(pending)); } catch (_) {}
  }
  function forget(key) {
    pendingMemory.delete(key);
    try { window.localStorage.removeItem(key); } catch (_) {}
  }
  function requireStorage(key) {
    try {
      const probe = key + '_probe';
      window.localStorage.setItem(probe, '1');
      window.localStorage.removeItem(probe);
    } catch (_) {
      throw new LegacyError('Enable browser storage before trading so pending transactions can be tracked.');
    }
  }
  function address(value) {
    if (typeof value !== 'string' || !/^0x[0-9a-fA-F]{40}$/.test(value) || /^0x0{40}$/i.test(value)) {
      throw new LegacyError('Invalid testnet market or wallet address.');
    }
    return value.toLowerCase();
  }
  function amount(value) {
    if (typeof value !== 'string' || !/^(0|[1-9][0-9]*)(\.[0-9]{1,6})?$/.test(value)) {
      throw new LegacyError('Enter a positive amount with up to six decimals.');
    }
    const [whole, fraction = ''] = value.split('.');
    const result = BigInt(whole + fraction.padEnd(6, '0'));
    if (result <= 0n || result >= (1n << 256n)) throw new LegacyError('Invalid transaction amount.');
    return result;
  }
  async function verifyMarket(market) {
    const provider = new ethers.JsonRpcProvider(RPC, CHAIN, { staticNetwork: false });
    try {
      const network = await provider.getNetwork();
      if (Number(network.chainId) !== CHAIN) throw new LegacyError('Market verification is on the wrong network.');
      const factory = new ethers.Contract(FACTORY, ['function allMarkets() view returns (address[])'], provider);
      const markets = await factory.allMarkets();
      if (!markets.some(candidate => address(candidate) === market)) {
        throw new LegacyError('Market does not belong to the PULS testnet factory.');
      }
    } finally { provider.destroy(); }
  }
  async function ensureWallet(expected) {
    if (Number(BigInt(await window.ethereum.request({ method: 'eth_chainId' }))) !== CHAIN) {
      throw new LegacyError('Switch your wallet to Arc Testnet before trading this market.');
    }
    const accounts = await window.ethereum.request({ method: 'eth_accounts' });
    if (!accounts[0] || address(accounts[0]) !== expected) {
      throw new LegacyError('Wallet account changed. Reconnect before retrying.');
    }
  }
  function safeError(error) {
    if (error instanceof LegacyError) return error.message;
    if (error.code === 4001 || error.code === 'ACTION_REJECTED') return 'Wallet request declined.';
    return 'Wallet transaction failed. Check your network, balance, and pending transactions.';
  }
  async function confirmed(tx, key, kind) {
    remember(key, { hash: tx.hash, kind });
    let receipt;
    let hash = tx.hash;
    try {
      receipt = await tx.wait(1, 120000);
    } catch (error) {
      if (error.code === 'TRANSACTION_REPLACED' && error.receipt) {
        forget(key);
        if (error.cancelled) throw new LegacyError('Transaction was cancelled in your wallet.');
        receipt = error.receipt;
        hash = error.replacement?.hash ?? receipt.hash;
      } else {
      // Preserve the broadcast hash on transport failure, preventing a second send.
        throw new LegacyError('Transaction confirmation is pending. Check your wallet before retrying.');
      }
    }
    if (!receipt) throw new LegacyError('Transaction confirmation is pending. Check your wallet before retrying.');
    forget(key);
    if (receipt.status !== 1) throw new LegacyError('Transaction reverted. Refresh the market before retrying.');
    return hash;
  }
  async function transact(kind, isYes, value, suppliedMarket, suppliedWallet) {
    let key;
    let ownsLock = false;
    try {
      const marketAddress = address(suppliedMarket);
      const expected = address(suppliedWallet || window._walletAddress);
      const units = kind === 'claim' ? null : amount(value);
      if (kind !== 'claim' && typeof isYes !== 'boolean') throw new LegacyError('Invalid market side.');
      if (!window.ethereum || !window.ethers) throw new LegacyError('Connect an external browser wallet.');
      key = `puls_legacy_${CHAIN}_${marketAddress}_${expected}_pending`;
      if (active.has(key)) throw new LegacyError('A transaction is already in progress for this market.');
      active.add(key);
      ownsLock = true;
      requireStorage(key);
      await verifyMarket(marketAddress);
      await ensureWallet(expected);
      // Never reuse the signer cached by a mainnet pari connection.
      const provider = new ethers.BrowserProvider(window.ethereum);
      const signer = await provider.getSigner();
      if (address(await signer.getAddress()) !== expected) throw new LegacyError('Wallet account changed. Reconnect before retrying.');
      const saved = pendingMemory.get(key) ?? JSON.parse(window.localStorage.getItem(key) || 'null');
      if (saved) {
        const pending = saved;
        const receipt = await provider.getTransactionReceipt(pending.hash);
        if (!receipt) throw new LegacyError('A previous transaction is still pending. Check your wallet before retrying.');
        forget(key);
        if (receipt.status === 1 && pending.kind !== 'approval') throw new LegacyError('The previous transaction confirmed. Refresh your positions before trading again.');
        if (receipt.status !== 1) throw new LegacyError('The previous transaction reverted. Refresh before retrying.');
      }
      if (kind === 'buy') {
        const token = new ethers.Contract(USDC, TOKEN_ABI, signer);
        const allowance = await token.allowance(expected, marketAddress);
        if (allowance < units) {
          await ensureWallet(expected);
          const approval = await token.approve(marketAddress, units);
          await confirmed(approval, key, 'approval');
        }
      }
      await ensureWallet(expected);
      const market = new ethers.Contract(marketAddress, MARKET_ABI, signer);
      const method = kind === 'claim' ? 'claim' : kind === 'buy' ? (isYes ? 'buyYes' : 'buyNo') : (isYes ? 'sellYes' : 'sellNo');
      const tx = kind === 'claim' ? await market[method]() : await market[method](units);
      const txHash = await confirmed(tx, key, kind);
      return JSON.stringify({ txHash });
    } catch (error) {
      return JSON.stringify({ error: safeError(error) });
    } finally {
      if (ownsLock) active.delete(key);
    }
  }
  window.buyPositionOnChain = (isYes, value, market, expected) => transact('buy', isYes, value, market, expected);
  window.sellPositionOnChain = (isYes, value, market, expected) => transact('sell', isYes, value, market, expected);
  window.claimOnChain = (market, expected) => transact('claim', null, null, market, expected);
})();
