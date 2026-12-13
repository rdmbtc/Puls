(function () {
  'use strict';
  const chains = {
    5042002: { name: 'Arc Testnet', rpc: 'https://rpc.testnet.arc.io', explorer: 'https://testnet.arcscan.app' },
    5042: { name: 'Arc Mainnet', rpc: 'https://rpc.mainnet.arc.io', explorer: 'https://arcscan.app' },
  };
  const USDC = '0x3600000000000000000000000000000000000000';
  let listening = false;
  function clear() {
    window._walletAddress = null;
    window._walletProvider = null;
    window._walletSigner = null;
  }
  function listen() {
    if (listening || !window.ethereum?.on) return;
    listening = true;
    window.ethereum.on('accountsChanged', accounts => {
      // An account change invalidates the cached signer immediately.
      window._walletAddress = accounts[0] || null;
      window._walletProvider = null;
      window._walletSigner = null;
      window._onWalletChanged?.(window._walletAddress);
    });
    window.ethereum.on('chainChanged', () => {
      window._walletProvider = null;
      window._walletSigner = null;
    });
    window.ethereum.on('disconnect', clear);
  }
  function errorText(error) {
    if (Number(error.code) === 4001 || error.code === 'ACTION_REJECTED') return 'Wallet request declined. You can try again.';
    return error.message || 'Wallet unavailable. Reconnect to try again.';
  }
  window.connectBrowserWallet = async function (chainId = 5042002) {
    try {
      const chain = chains[chainId];
      if (!chain) throw new Error('Select Arc Mainnet or Arc Testnet.');
      if (!window.ethereum || !window.ethers) throw new Error('Open PULS in a browser with a wallet extension, such as MetaMask.');
      const accounts = await window.ethereum.request({ method: 'eth_requestAccounts' });
      if (!accounts[0]) throw new Error('No wallet account selected.');
      const hex = '0x' + chainId.toString(16);
      if (Number(BigInt(await window.ethereum.request({ method: 'eth_chainId' }))) !== chainId) {
        try {
          await window.ethereum.request({ method: 'wallet_switchEthereumChain', params: [{ chainId: hex }] });
        } catch (error) {
          if (Number(error.code) !== 4902) throw error;
          await window.ethereum.request({ method: 'wallet_addEthereumChain', params: [{
            chainId: hex, chainName: chain.name,
            nativeCurrency: { name: 'USDC', symbol: 'USDC', decimals: 18 },
            rpcUrls: [chain.rpc], blockExplorerUrls: [chain.explorer],
          }] });
        }
      }
      if (Number(BigInt(await window.ethereum.request({ method: 'eth_chainId' }))) !== chainId) {
        throw new Error('Switch your wallet to ' + chain.name + ' to continue.');
      }
      const provider = new ethers.BrowserProvider(window.ethereum);
      const signer = await provider.getSigner();
      const address = await signer.getAddress();
      window._walletAddress = address;
      window._walletProvider = provider;
      window._walletSigner = signer;
      listen();
      return JSON.stringify({ address, chainId });
    } catch (error) { return JSON.stringify({ error: errorText(error) }); }
  };
  window.disconnectBrowserWallet = function () {
    clear();
    return JSON.stringify({ success: true });
  };
  window.getBrowserWalletAddress = () => window._walletAddress || '';
  window.hasBrowserWallet = () => !!window.ethereum;
  window.getBrowserWalletSnapshot = async function (chainId) {
    let address, actual;
    try {
      if (!chains[chainId]) throw new Error('Unsupported Arc network.');
      if (!window.ethereum || !window._walletAddress) return JSON.stringify({});
      const accounts = await window.ethereum.request({ method: 'eth_accounts' });
      address = accounts[0];
      if (!address) { clear(); return JSON.stringify({}); }
      window._walletAddress = address;
      actual = Number(BigInt(await window.ethereum.request({ method: 'eth_chainId' })));
      if (actual !== chainId) throw new Error('Your wallet is on another network. Connect to ' + chains[chainId].name + '.');
      const padded = address.slice(2).toLowerCase().padStart(64, '0');
      const balance = await window.ethereum.request({ method: 'eth_call', params: [
        { to: USDC, data: '0x70a08231' + padded }, 'latest',
      ] });
      if (typeof balance !== 'string' || !/^0x[0-9a-f]+$/i.test(balance)) throw new Error('USDC balance unavailable. Try refreshing.');
      return JSON.stringify({ address, chainId: actual, balance: BigInt(balance).toString() });
    } catch (error) {
      return JSON.stringify({ address, chainId: actual, error: errorText(error) });
    }
  };
})();
