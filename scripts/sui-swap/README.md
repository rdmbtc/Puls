# Sui swap utilities

Source for the server utilities installed at `/opt/puls-swap`. Install the
pinned dependencies with `npm ci --ignore-scripts` before use.

The Cetus dependency on Hermes is overridden with the local
`vendor/hermes-client` adapter. Upstream Hermes 3.1.0 requires Zod 3, which is
affected by GHSA-mrhx-c7xc-m3w5 and cannot be upgraded to Zod 4 without breaking
its API. The adapter implements only the hex price-update API used by Cetus
1.7.9, limits responses to 1 MiB, and validates binary updates before use.
Review that API surface whenever updating Cetus. Node 24 is recommended.

Run `npm test` and `npm audit` to check the adapter and dependency tree without
using a wallet or sending transactions.

`swap.js` supports quote, transaction build, and explicit swap commands:

```sh
node swap.js quote 0.5
node swap.js build 0.5
node swap.js swap 0.5 --slippage 1.5
```

`send-sui.mjs` simulates a transfer unless `--execute` is supplied:

```sh
node send-sui.mjs <recipient-address> <amount-sui>
```

Signing keys are read from `/opt/puls-backend/.env` (`MORSE_PRIVATE_KEY`).
Keep that file on the server and outside Git. Never paste key values into source
or command arguments. Source publication and syntax checks do not execute swaps
or transfers. The scripts enforce source-wallet and gas-reserve checks.
