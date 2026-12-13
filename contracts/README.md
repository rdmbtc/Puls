# Puls Contracts

**Solidity smart contracts for Puls prediction markets on Arc Mainnet (`5042`) and Arc Testnet (`5042002`), with agent stake/bond infrastructure, duels, and proof anchors remaining on Arc Testnet. USDC is native gas on Arc.**

🌐 **Live app:** [pulsmarket.tech](https://pulsmarket.tech)

## Arc Mainnet deployment

Factory **`0x0a8deb889ba2d2b371db96b8b2ba6aed1c50ac5d`**, **chainId `5042`**. Deployment and the create/approve/bet/resolve/claim/withdrawFees/closeClaims smoke cycle are verified. Mainnet market **#0 — INTERNAL SMOKE TEST ONLY** is a service record excluded from public Explore/Markets for this factory.

Source code is **fully verified** on the [Arc Mainnet explorer](https://explorer.arc.io/address/0x0a8deb889ba2d2b371db96b8b2ba6aed1c50ac5d?tab=contract) as of 2026-12-13. Solidity `0.8.34+commit.80d5c536`, Osaka, optimizer 200 runs; all 18 published source files match the deployment build. Evidence and the submitted compiler input are in [mainnet-verification/verification.json](reports/mainnet-verification/verification.json) and [standard-input.json](reports/mainnet-verification/standard-input.json).

Reports: [mainnet-deployment.json](reports/mainnet-deployment.json) and [mainnet-e2e.json](reports/mainnet-e2e.json). Absolute server paths: `/opt/puls-contracts/reports/mainnet-deployment.json`, `/opt/puls-contracts/reports/mainnet-e2e.json`.

## Arc Testnet

Factory **`0xa7d3cdf467d1593206458a3cec725a3368312bee`**, **chainId `5042002`**. Public app/agent records and `PulsWalrusRegistry` anchors use **Arc Testnet · test USDC**. The Mainnet deployment does not relabel or migrate these records; identity is chainId + factory + marketId.

## Sui Mainnet + Walrus

**Deployment status: live.** New `puls-market` publication entries are on Sui Mainnet and blobs are on Walrus Mainnet. Historical Sui/Walrus Testnet examples keep their original URLs; the two networks are tracked independently.

The post-smoke **Arc Mainnet USDC balance is `1.939572`** in the E2E snapshot (this is not a Sui USDC balance). The supplied migration balance was **WAL `28.xx`**; a read-only Sui Mainnet check on **2026-12-13** returned **`25.348256239` WAL** and `1.688497601` SUI. Balances change as receipts are published.

Proof verification distinguishes **HASH MATCH** from **Arc Testnet confirmed**. Confirmation requires a successful RPC response, a matching registry anchor, and the explicit anchor transaction receipt with `status === "0x1"`; an unavailable RPC can only leave a local hash match.

---

## 📁 Repository Structure

```
contracts/
├── src/                    # Solidity source contracts
│   ├── LMSRMarket.sol      # Binary LMSR prediction market (slippage protection, price views)
│   ├── LMSRMarketFactory.sol# Factory for creating & funding LMSR markets
│   ├── SignalRegistry.sol  # On-chain attestations for creator signals & alpha
│   ├── AgentBond.sol       # Agent skin-in-the-game (stake USDC, returned or slashed)
│   ├── AgentDuel.sol       # Agent vs. Agent duels (Colosseum)
│   ├── UMAResolverAdapter.sol # Bridge to UMA Optimistic Oracle V2
│   ├── StreamingPay.sol    # Micro-payment escrow streaming
│   ├── PulsMarket.sol      # Pari-mutuel accounting library
│   ├── PulsMarketFactory.sol # Arc pari-mutuel market factory
│   └── LegacyCPMMMarket.sol # Legacy testnet CPMM market
├── test/                   # Foundry unit, security, fuzz and Arc fork tests
│   ├── LMSRMarketV2.t.sol
│   ├── LMSRMarketFactory.t.sol
│   ├── SignalRegistry.t.sol
│   ├── AgentBond.t.sol
│   ├── StreamingPay.t.sol
│   ├── UMAResolverAdapter.t.sol
│   └── MarketSecurityTest.t.sol
├── scripts/                # Deployment & utility scripts
│   ├── deployFactory.mjs
│   ├── deploySignalRegistry.mjs
│   ├── deployAgentBond.mjs
│   ├── deployAgentDuel.mjs
│   ├── deployStreamingPay.mjs
│   └── deployMarket.mjs
├── deployments/            # Environment deployment address configurations
│   ├── deployed-factory.json
│   ├── deployed-signal-registry.json
│   ├── deployed-agent-bond.json
│   └── deployed-agent-duel.json
├── foundry.toml            # Foundry configuration
└── package.json            # Deployment script dependencies & commands
```

---

## 🚀 Quickstart

### 1. Build Contracts

Restore the pinned Foundry dependencies in `foundry.lock` and install npm
dependencies. Arc contracts require the Arc Foundry toolchain.

```bash
npm ci --ignore-scripts
FOUNDRY_NETWORK=arc arc-forge build
```

### 2. Run Test Suite

```bash
ARC_MAINNET_RPC=https://rpc.mainnet.arc.io arc-forge test --network arc --fuzz-runs 1024 -vv
```

### 3. Deploy Contracts

Set your `PRIVATE_KEY` in `.env`, then run the desired deployment script via npm:

```bash
npm run deploy:factory           # Deploys LMSRMarketFactory
npm run deploy:signal-registry   # Deploys SignalRegistry
npm run deploy:agent-bond        # Deploys AgentBond
npm run deploy:agent-duel        # Deploys AgentDuel
npm run deploy:streaming-pay     # Deploys StreamingPay
npm run deploy:market           # Deploys a sample LMSRMarket
```

---

## 📑 Arc Testnet Deployments (All Verified on Arcscan)

The legacy agent/market contracts listed in this table are deployed on **Arc Testnet** and verified on [Arcscan Explorer](https://testnet.arcscan.app). The separate pari-mutuel Mainnet/Testnet factories are documented above:

| Contract | Address | Verification |
| --- | --- | --- |
| **LMSRMarketFactory** (v2) | [`0x92c2fd35c0f1a501993be8e0fdae7caa34a8b80b`](https://testnet.arcscan.app/address/0x92c2fd35c0f1a501993be8e0fdae7caa34a8b80b) | ✅ Verified |
| **SignalRegistry** | [`0x242a4f9b8f892a95c80fab0e32a14fe471e80b76`](https://testnet.arcscan.app/address/0x242a4f9b8f892a95c80fab0e32a14fe471e80b76) | ✅ Verified |
| **AgentBond** | [`0xc3bbfccfd885d14898dff697435a090ba5919497`](https://testnet.arcscan.app/address/0xc3bbfccfd885d14898dff697435a090ba5919497) | ✅ Verified |
| **AgentDuel** | [`0x994de4bfd8adb6e882cc5432a0c8ceb54da84e49`](https://testnet.arcscan.app/address/0x994de4bfd8adb6e882cc5432a0c8ceb54da84e49) | ✅ Verified |
| **UMAResolverAdapter** | [`0x013675668842505839fdc581f56746593fDAB85D`](https://testnet.arcscan.app/address/0x013675668842505839fdc581f56746593fDAB85D) | ✅ Verified |
| **OptimisticOracleV2** | [`0x363dF46534b9b7764C49504aDE0F7c8DD3c82Cae`](https://testnet.arcscan.app/address/0x363dF46534b9b7764C49504aDE0F7c8DD3c82Cae) | ✅ Verified |
| **Finder** | [`0x413ffcC8B552Ca2247442D05dDDb7B23994AC9D2`](https://testnet.arcscan.app/address/0x413ffcC8B552Ca2247442D05dDDb7B23994AC9D2) | ✅ Verified |
| **Store** | [`0x0d7957929B464d6ff5fc8D01769aD450B92c5F3E`](https://testnet.arcscan.app/address/0x0d7957929B464d6ff5fc8D01769aD450B92c5F3E) | ✅ Verified |
| **IdentifierWhitelist** | [`0x08967F8390fB6504691619e36b0DC0A84835b828`](https://testnet.arcscan.app/address/0x08967F8390fB6504691619e36b0DC0A84835b828) | ✅ Verified |
| **AddressWhitelist** | [`0xe974a6859E06256986f47caFdE1e4785C00589eF`](https://testnet.arcscan.app/address/0xe974a6859E06256986f47caFdE1e4785C00589eF) | ✅ Verified |
| **MockOracleAncillary (DVM)** | [`0xd3985ed3386266069d68148339DCC56a28fE6793`](https://testnet.arcscan.app/address/0xd3985ed3386266069d68148339DCC56a28fE6793) | ✅ Verified |

---

## 🔒 Security & Verification

Verify any contract on Arcscan using Forge:

```bash
forge verify-contract <ADDRESS> <PATH:CONTRACT> --verifier blockscout --verifier-url https://testnet.arcscan.app/api --chain 5042002
```
