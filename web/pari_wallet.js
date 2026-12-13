(function () {
  'use strict';
  const USDC = '0x3600000000000000000000000000000000000000';
  const LEGACY_FACTORY = '0x92c2fd35c0f1a501993be8e0fdae7caa34a8b80b';
  const HISTORICAL_PARI_FACTORY = '0x6de2a2af6a3523fe09348e400e6524b9bd94b7ec';
  const API = 'https://puls-api.mercenta.xyz/api/pari/';
  const DEPLOYMENTS = { 5042002: '0xa7d3cdf467d1593206458a3cec725a3368312bee', 5042: '0x0a8deb889ba2d2b371db96b8b2ba6aed1c50ac5d' };
  class PariError extends Error {}
  const FACTORY_ABI = [
    'function bet(uint256 marketId, bool side, uint256 amount)',
    'function claim(uint256 marketId) returns (uint256)',
    'function usdc() view returns (address)',
    'function feeBps() view returns (uint16)',
    'function MAX_FEE() view returns (uint256)',
    'function marketCount() view returns (uint256)',
    'function getMarket(uint256 marketId) view returns (tuple(string question,uint64 deadline,uint16 feeBps,bool resolved,bool outcome,bool claimsClosed,uint256 poolYes,uint256 poolNo,uint256 totalClaimed,uint256 eligibleClaims,uint256 processedClaims,uint256 feeAmount,bool feeClaimed))',
    'function multiplierBps(uint256 marketId,bool side) view returns (uint256)',
    'function previewClaim(uint256 marketId,address user) view returns (uint256)',
    'function stakesYes(uint256 marketId,address user) view returns (uint256)',
    'function stakesNo(uint256 marketId,address user) view returns (uint256)',
    'function claimed(uint256 marketId,address user) view returns (bool)',
  ];
  const TOKEN_ABI = [
    'function allowance(address owner,address spender) view returns (uint256)',
    'function approve(address spender,uint256 amount) returns (bool)',
    'function isBlacklisted(address account) view returns (bool)',
  ];
  const uint256 = (value) => {
    if (typeof value !== 'string' || !/^(0|[1-9][0-9]*)$/.test(value)) throw new PariError('Invalid integer amount or market ID.');
    const parsed = BigInt(value);
    if (parsed >= (1n << 256n)) throw new PariError('Amount or market ID exceeds uint256.');
    return parsed;
  };
  function identity(configJson) {
    const c = JSON.parse(configJson);
    if (![5042002, 5042].includes(c.chainId) || !/^0x[0-9a-fA-F]{40}$/.test(c.trustedFactory) ||
        c.factory.toLowerCase() !== c.trustedFactory.toLowerCase() ||
        [LEGACY_FACTORY, HISTORICAL_PARI_FACTORY].includes(c.factory.toLowerCase()) || /^0x0{40}$/i.test(c.factory) ||
        c.usdc.toLowerCase() !== USDC || c.maxFeeBps !== 500 || c.feeBps > 500) {
      throw new PariError('Untrusted pari-mutuel deployment.');
    }
    return c;
  }
  async function api(path, c) {
    const response = await fetch(API + path + (path.includes('?') ? '&' : '?') + 'chainId=' + c.chainId + '&factory=' + c.trustedFactory, { headers: { Accept: 'application/json' }, signal: AbortSignal.timeout(20000) });
    if (!response.ok) throw new PariError('Pari API unavailable.');
    const data = await response.json();
    if (data.ok !== true) throw new PariError('Invalid pari API response.');
    return data;
  }
  async function rpcRead(c, read) {
    if (c.trustedFactory.toLowerCase() !== DEPLOYMENTS[c.chainId]) throw new PariError('Untrusted pari-mutuel deployment.');
    const provider = new ethers.JsonRpcProvider(c.chainId === 5042002 ? 'https://rpc.testnet.arc.io' : 'https://rpc.mainnet.arc.io');
    try {
      if (Number((await provider.getNetwork()).chainId) !== c.chainId || await provider.getCode(c.factory) === '0x') throw new PariError('Factory network unavailable.');
      const contract = new ethers.Contract(c.factory, FACTORY_ABI, provider);
      if ((await contract.usdc()).toLowerCase() !== USDC) throw new PariError('Factory collateral does not match Arc USDC.');
      return await read(contract);
    } finally { provider.destroy(); }
  }
  async function onChainFactory(c) {
    return rpcRead(c, async factory => {
      const [fee, max, count] = await Promise.all([factory.feeBps(), factory.MAX_FEE(), factory.marketCount()]);
      if (Number(max) !== 500 || fee > 500n) throw new PariError('Pari factory unavailable.');
      return { marketCount: count.toString() };
    });
  }
  async function readMarket(c, marketId) {
    if (c.rpcReads) return rpcRead(c, async factory => {
      const [m, yes, no] = await Promise.all([factory.getMarket(marketId), factory.multiplierBps(marketId, true), factory.multiplierBps(marketId, false)]);
      return { id: marketId, resolved: m.resolved, oneSided: m.poolYes === 0n || m.poolNo === 0n,
        deadline: Number(m.deadline), multiplierYesBps: yes.toString(), multiplierNoBps: no.toString() };
    });
    return (await api('markets/' + marketId, c)).market;
  }
  async function validateApi(c, marketId) {
    let status, factory;
    try {
      [status, factory] = await Promise.all([api('status', c), api('factory', c)]);
      // Existing backend deployment can serve Testnet only. Never use its
      // numeric IDs for Mainnet; fall back to the pinned on-chain factory.
      if (c.chainId === 5042 && [status, factory].some(data => data.factory?.toLowerCase() !== c.trustedFactory.toLowerCase() || Number(data.chainId ?? 5042) !== c.chainId)) throw new PariError('Read selected factory on chain.');
    } catch (error) {
      if (c.chainId !== 5042) throw error;
      c.rpcReads = true;
      factory = await onChainFactory(c);
      if (marketId != null && uint256(marketId) >= uint256(String(factory.marketCount))) throw new PariError('Market does not belong to this factory.');
      return;
    }
    for (const data of [status, factory]) {
      if (data.mode !== 'pari-mutuel' || typeof data.factory !== 'string' ||
          data.factory.toLowerCase() !== c.trustedFactory.toLowerCase() ||
          (data.chainId != null && Number(data.chainId) !== c.chainId)) throw new PariError('Pari API deployment changed. Reload markets.');
    }
    if (!status.enabled || factory.usdc?.toLowerCase() !== USDC || factory.maxFeeBps !== 500 ||
        factory.feeBps < 0 || factory.feeBps > 500) throw new PariError('Pari factory unavailable.');
    if (marketId != null && uint256(marketId) >= uint256(String(factory.marketCount))) throw new PariError('Market does not belong to this factory.');
  }
  async function betMarket(c, marketId) {
    const market = await readMarket(c, marketId);
    if (!market || uint256(String(market.id)) !== uint256(marketId) ||
        typeof market.resolved !== 'boolean' || typeof market.oneSided !== 'boolean' ||
        !Number.isSafeInteger(market.deadline) || market.deadline <= 0) {
      throw new PariError('Invalid market snapshot. Refresh before betting.');
    }
    ensureDeadline(market);
    return market;
  }
  function ensureDeadline(market) {
    // Check the device clock immediately before every send, including after
    // an approval receipt or a wallet/network prompt has taken time.
    if (market.resolved || Date.now() >= market.deadline * 1000) {
      throw new PariError('Betting has closed. Refresh the market for the latest status.');
    }
  }
  function apiMultiplier(market, side) {
    if (market.oneSided) return null;
    const key = side ? 'multiplierYes' : 'multiplierNo';
    const bps = market[key + 'Bps'];
    if (bps != null) {
      const raw = uint256(String(bps)).toString().padStart(5, '0');
      return raw.slice(0, -4) + '.' + raw.slice(-4);
    }
    const value = String(market[key]);
    if (!/^\d+(\.\d+)?$/.test(value)) throw new PariError('Market multiplier unavailable. Refresh before betting.');
    return value;
  }
  function droppedOverFivePercent(before, after) {
    if (before == null || after == null) return false;
    const fraction = value => {
      const [whole, decimal = ''] = value.split('.');
      return [BigInt(whole + decimal), 10n ** BigInt(decimal.length)];
    };
    const [b, bs] = fraction(before), [a, as] = fraction(after);
    // Compare the two API values exactly; never derive odds from pool sizes.
    return a * bs * 100n < b * as * 95n;
  }
  function multiplierLabel(value) {
    const [whole, fraction = ''] = value.split('.');
    return whole + '.' + fraction.padEnd(2, '0').slice(0, 2);
  }
  async function confirmBetMarket(c, marketId, side, current, expectedMultiplier) {
    let accepted = expectedMultiplier ?? apiMultiplier(current, side);
    if (accepted != null && !/^\d+(\.\d+)?$/.test(accepted)) {
      throw new PariError('Invalid multiplier confirmation. Refresh the market.');
    }
    for (;;) {
      ensureDeadline(current);
      const latest = apiMultiplier(current, side);
      const becameOneSided = accepted != null && latest == null;
      if (!becameOneSided && !droppedOverFivePercent(accepted, latest)) return { market: current, acceptedMultiplier: accepted };
      const text = becameOneSided
        ? 'The pool is now one-sided. All stakes will be refunded 1:1 at settlement, with no fee. Continue?'
        : `The payout multiplier changed from ×${multiplierLabel(accepted)} to ×${multiplierLabel(latest)}. Continue?`;
      if (typeof window.confirm !== 'function' || !window.confirm(text)) {
        throw new PariError('Bet cancelled because the payout multiplier changed.');
      }
      // Approval can take minutes. Ask again if the quote falls further while
      // the confirmation is open, and check the deadline on the new snapshot.
      accepted = latest;
      current = await betMarket(c, marketId);
    }
  }
  async function claimPreview(c, marketId, address) {
    const preview = c.rpcReads ? await rpcRead(c, async factory => {
      const [amount, claimed, market] = await Promise.all([factory.previewClaim(marketId, address), factory.claimed(marketId, address), factory.getMarket(marketId)]);
      return { marketId, user: address, previewClaimMicro: amount.toString(), claimed,
        canClaim: market.resolved && !market.claimsClosed && !claimed && amount > 0n };
    }) : await api('preview/' + marketId + '?user=' + encodeURIComponent(address), c);
    if (uint256(String(preview.marketId)) !== uint256(marketId) ||
        typeof preview.user !== 'string' || preview.user.toLowerCase() !== address.toLowerCase()) {
      throw new PariError('Claim preview identity changed. Refresh before claiming.');
    }
    const amount = String(preview.previewClaimMicro ?? preview.onChain);
    if (preview.canClaim !== true || preview.claimed !== false ||
        !/^\d+(\.\d+)?$/.test(amount) || !/[1-9]/.test(amount)) {
      throw new PariError(preview.claimed === true ? 'This payout has already been claimed.' : 'This payout is currently unavailable. Refresh the market.');
    }
  }
  async function signerFor(c) {
    if (!window.ethereum || !window.ethers) throw new PariError('Connect an external browser wallet.');
    const expected = '0x' + c.chainId.toString(16);
    if (Number(BigInt(await window.ethereum.request({ method: 'eth_chainId' }))) !== c.chainId) {
      try {
        await window.ethereum.request({ method: 'wallet_switchEthereumChain', params: [{ chainId: expected }] });
      } catch (e) {
        if (Number(e.code) !== 4902) throw e;
        const testnet = c.chainId === 5042002;
        await window.ethereum.request({ method: 'wallet_addEthereumChain', params: [{
          chainId: expected, chainName: testnet ? 'Arc Testnet' : 'Arc Mainnet',
          nativeCurrency: { name: 'USDC', symbol: 'USDC', decimals: 18 },
          rpcUrls: [testnet ? 'https://rpc.testnet.arc.io' : 'https://rpc.mainnet.arc.io'],
          blockExplorerUrls: [testnet ? 'https://explorer.testnet.arc.io' : 'https://explorer.arc.io'],
        }] });
      }
    }
    if (Number(BigInt(await window.ethereum.request({ method: 'eth_chainId' }))) !== c.chainId) throw new PariError('Switch your wallet to the configured Arc network.');
    await window.ethereum.request({ method: 'eth_requestAccounts' });
    const provider = new ethers.BrowserProvider(window.ethereum);
    const signer = await provider.getSigner();
    const address = await signer.getAddress();
    if (c.expectedAddress && c.expectedAddress.toLowerCase() !== address.toLowerCase()) throw new PariError('Wallet account changed. Reconnect before retrying.');
    return { provider, signer, address };
  }
  async function fees(provider) {
    const current = await provider.getFeeData();
    const suggested = current.maxFeePerGas ?? current.gasPrice ?? 25000000000n;
    const maxFeePerGas = suggested > 50000000000n ? suggested : 50000000000n;
    return { maxFeePerGas, maxPriorityFeePerGas: 1000000000n };
  }
  async function ensureChain(c, address) {
    if (Number(BigInt(await window.ethereum.request({ method: 'eth_chainId' }))) !== c.chainId) throw new PariError('Wallet network changed. Reload and retry.');
    if (address) {
      const accounts = await window.ethereum.request({ method: 'eth_accounts' });
      if (!accounts[0] || accounts[0].toLowerCase() !== address.toLowerCase()) throw new PariError('Wallet account changed. Reconnect before retrying.');
    }
  }
  async function receiptResult(tx, address) {
    try {
      const receipt = await tx.wait(1, 120000);
      if (!receipt || receipt.status !== 1) return { address, txHash: tx.hash, pending: false, error: 'Transaction reverted. Refresh the market before retrying.' };
      return { address, txHash: tx.hash, pending: false };
    } catch (e) {
      if (e.code === 'TIMEOUT') return { address, txHash: tx.hash, pending: true };
      // A transport failure says nothing about whether the transaction mined.
      // Keep writes locked until the public receipt resolves its status.
      return { address, txHash: tx.hash, pending: true, error: 'Transaction confirmation unavailable. Checking its receipt.' };
    }
  }
  function pendingKey(c, marketId, address) {
    return `pari_claim_${c.chainId}_${c.factory}_${marketId}_${address}_pending`.toLowerCase();
  }
  function savedPending(c, marketId, address) {
    const saved = window.localStorage?.getItem(pendingKey(c, marketId, address));
    if (!saved) return null;
    try {
      const data = JSON.parse(saved);
      if (!/^0x[0-9a-fA-F]{64}$/.test(data.hash)) return null;
      return { address, pending: true, ...(data.kind === 'approval' ? { approvalTxHash: data.hash } : { txHash: data.hash }) };
    } catch (_) { return null; }
  }
  async function trackReceipt(c, marketId, tx, address, kind) {
    const key = pendingKey(c, marketId, address);
    // Persist at broadcast time, before waiting, so navigation or reload cannot
    // expose another send while the original transaction is still mining.
    window.localStorage?.setItem(key, JSON.stringify({ hash: tx.hash, kind }));
    const result = await receiptResult(tx, address);
    if (!result.pending) {
      if (!result.error && kind === 'claim') window.localStorage?.setItem(key.slice(0, -8), 'confirmed');
      window.localStorage?.removeItem(key);
    }
    return result;
  }
  function safeError(error) {
    if (error.code === 4001 || error.code === 'ACTION_REJECTED') return 'Wallet request declined.';
    // Only errors created in this bridge are displayed verbatim. Provider errors
    // may contain serialized signing requests and are never logged or returned.
    if (error instanceof PariError) return error.message;
    return 'Wallet transaction failed. Refresh the market and check your network and balance.';
  }
  const watchedWallets = new WeakSet();
  function rememberWallet(provider, signer, address) {
    window._walletProvider = provider;
    window._walletSigner = signer;
    window._walletAddress = address;
    const ethereum = window.ethereum;
    if (typeof ethereum.on === 'function' && !watchedWallets.has(ethereum)) {
      ethereum.on('accountsChanged', async accounts => {
        if (window.ethereum !== ethereum) return;
        window._walletAddress = accounts.length > 0 ? accounts[0] : null;
        window._walletSigner = null;
        if (window._walletAddress) {
          try {
            const nextSigner = await window._walletProvider.getSigner();
            if ((await nextSigner.getAddress()).toLowerCase() === window._walletAddress?.toLowerCase()) {
              window._walletSigner = nextSigner;
            }
          } catch (_) {}
        }
        if (typeof window._onWalletChanged === 'function') window._onWalletChanged(window._walletAddress);
      });
      watchedWallets.add(ethereum);
    }
  }
  window.pulsPariConnect = async function (configJson) {
    try {
      const c = identity(configJson);
      await validateApi(c);
      const { provider, signer, address } = await signerFor(c);
      rememberWallet(provider, signer, address);
      return JSON.stringify({ address });
    } catch (e) { return JSON.stringify({ error: safeError(e) }); }
  };
  window.pulsPariBet = async function (configJson, marketId, side, amountUnits) {
    let approvalHash;
    try {
      const c = identity(configJson), id = uint256(marketId), amount = uint256(amountUnits);
      if (typeof side !== 'boolean' || amount === 0n) throw new PariError('Enter a positive USDC stake.');
      await validateApi(c, marketId);
      const initial = await confirmBetMarket(c, marketId, side, await betMarket(c, marketId), c.expectedMultiplier);
      const { provider, signer, address } = await signerFor(c);
      const existing = savedPending(c, marketId, address);
      if (existing) return JSON.stringify(existing);
      const token = new ethers.Contract(USDC, TOKEN_ABI, signer);
      if (await token.isBlacklisted(address) || await token.isBlacklisted(c.factory)) throw new PariError('Wallet or factory is blocked for USDC transfers.');
      if (await token.allowance(address, c.factory) < amount) {
        const approvalFees = await fees(provider);
        await ensureChain(c, address);
        ensureDeadline(initial.market);
        const approval = await token.approve(c.factory, amount, approvalFees);
        approvalHash = approval.hash;
        const approved = await trackReceipt(c, marketId, approval, address, 'approval');
        if (approved.pending || approved.error) return JSON.stringify({ ...approved, approvalTxHash: approvalHash, txHash: undefined });
      }
      // Revalidate public identity after approval; it may take minutes.
      await validateApi(c, marketId);
      const betFees = await fees(provider);
      const latest = await confirmBetMarket(c, marketId, side, await betMarket(c, marketId), initial.acceptedMultiplier);
      await ensureChain(c, address);
      const factory = new ethers.Contract(c.factory, FACTORY_ABI, signer);
      ensureDeadline(latest.market);
      const tx = await factory.bet(id, side, amount, betFees);
      return JSON.stringify({ ...await trackReceipt(c, marketId, tx, address, 'bet'), approvalTxHash: approvalHash });
    } catch (e) { return JSON.stringify({ error: safeError(e), approvalTxHash: approvalHash }); }
  };
  window.pulsPariClaim = async function (configJson, marketId) {
    try {
      const c = identity(configJson), id = uint256(marketId);
      await validateApi(c, marketId);
      const { provider, signer, address } = await signerFor(c);
      const existing = savedPending(c, marketId, address);
      if (existing) return JSON.stringify(existing);
      const token = new ethers.Contract(USDC, TOKEN_ABI, signer);
      if (await token.isBlacklisted(address) || await token.isBlacklisted(c.factory)) throw new PariError('Wallet or factory is blocked for USDC transfers.');
      const claimFees = await fees(provider);
      await claimPreview(c, marketId, address);
      await ensureChain(c, address);
      const factory = new ethers.Contract(c.factory, FACTORY_ABI, signer);
      const tx = await factory.claim(id, claimFees);
      return JSON.stringify(await trackReceipt(c, marketId, tx, address, 'claim'));
    } catch (e) { return JSON.stringify({ error: safeError(e) }); }
  };
  window.pulsPariReceipt = async function (configJson, txHash) {
    try {
      const c = identity(configJson);
      if (!/^0x[0-9a-fA-F]{64}$/.test(txHash)) throw new PariError('Invalid transaction hash.');
      const rpcUrl = c.chainId === 5042002 ? 'https://rpc.testnet.arc.io' : 'https://rpc.mainnet.arc.io';
      const response = await fetch(rpcUrl, {
        method: 'POST', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'eth_getTransactionReceipt', params: [txHash] }),
        signal: AbortSignal.timeout(20000),
      });
      if (!response.ok) throw new PariError('Receipt unavailable.');
      const data = await response.json();
      if (data.error || !Object.hasOwn(data, 'result')) throw new PariError('Receipt unavailable.');
      if (data.result == null) return JSON.stringify({ txHash, pending: true });
      if (data.result.transactionHash?.toLowerCase() !== txHash.toLowerCase() ||
          !['0x0', '0x1'].includes(data.result.status)) throw new PariError('Invalid transaction receipt.');
      return JSON.stringify({ txHash, pending: false,
        ...(data.result.status === '0x0' ? { error: 'Transaction reverted. Refresh the market before retrying.' } : {}) });
    } catch (_) { return JSON.stringify({ txHash, pending: true, error: 'Receipt unavailable. Waiting for confirmation.' }); }
  };
})();
