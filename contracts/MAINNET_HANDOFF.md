# Puls mainnet handoff — 2026-12-13

Source repository: https://github.com/rdmbtc/Puls. Backend source is maintained
separately at https://github.com/rdmbtc/puls_backend.

## Verified deployment

- Arc Mainnet chain ID: `5042`.
- PulsMarketFactory: `0x0a8deb889ba2d2b371db96b8b2ba6aed1c50ac5d`.
- USDC: `0x3600000000000000000000000000000000000000` (6 ERC-20 decimals).
- Deployment and completed market #0 settlement are recorded in
  `reports/mainnet-deployment.json` and `reports/mainnet-e2e.json`.
- Market #0 is an internal operator smoke test, excluded from public discovery.
- Agent economy and registry anchors remain on Arc Testnet (`5042002`).
  Sui publication and Walrus blob networks are identified independently.

## Contract and frontend integration

`PulsMarketFactory.sol` holds all pari-mutuel markets. `PulsMarket.sol` is its
internal accounting library. `LegacyCPMMMarket.sol` and LMSR contracts retain
the legacy testnet behavior. Never use a legacy ABI for the mainnet factory.

Market identity is `(chainId, trusted factory address, marketId)`. The client
checks this identity before using factory `bet` and `claim` calls. Pari-mutuel
markets have no secondary sell operation. Preview responses expose claim state
with `claimed` and `canClaim`.

Commission comes from the losing pool. With 1 USDC YES and 2 USDC NO, a 2% fee
gives current multipliers of 2.96 YES and 1.49 NO; later bets change these values.
One-sided pools refund stakes without a fee. Settlement uses 6-decimal amounts;
Arc native gas uses 18 decimals. Claims remain available while betting is paused.

## Build and validation

Use the pinned Arc toolchain and dependency revisions in `foundry.lock`:

```sh
cd contracts
npm ci --ignore-scripts
FOUNDRY_NETWORK=arc arc-forge build
ARC_MAINNET_RPC=https://rpc.mainnet.arc.io arc-forge test --network arc --fuzz-runs 1024 -vv
node scripts/exportAbi.mjs
```

The source release includes ABI files, deployment scripts, tests and verified
public deployment reports. It excludes dependency/build directories, runtime
storage, credentials, memory exports and private delivery archives.

Deployment scripts retain their audit and funds gates. A new checkout must
rebuild artifacts and restore or regenerate the exact reviewed audit evidence
before any broadcast. This Git publication does not deploy contracts, run swap
transactions or repeat the completed smoke test.

Server utility sources are in `scripts/sui-swap/` and `test/e2e/`. They use
server paths documented in their READMEs. Environment files stay outside Git.

## Operational limits

The resolver selects outcomes and may delay resolution. The owner can pause
bets/resolutions and adjust future market fees within contract limits. Claims
have no expiry; unclaimed or blocked winners prevent dust closure. Circle's
USDC restrictions may block transfers. No independent external audit is implied.
