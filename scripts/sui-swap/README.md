# Sui swap utilities

Source for the server utilities installed at `/opt/puls-swap`. Install the
pinned dependencies with `npm ci --ignore-scripts` before use.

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
