# Server end-to-end utilities

These scripts are installed at `/opt/puls-e2e` and use contract artifacts and
public reports from `/opt/puls-contracts`. Install dependencies with
`npm ci --ignore-scripts` in this directory.

- `deploy-testnet.mjs`: deploy and seed a testnet factory.
- `e2e-testnet.mjs`: execute testnet lifecycle checks.
- `mainnet-smoke.mjs`: execute an operator-funded mainnet smoke cycle. It refuses
  to overwrite an existing execution report. Do not rerun the completed market #0.
- `verify-mainnet-smoke.mjs`: verify completed execution with read-only RPC calls;
  it updates the verification section in the existing public report.
- `test_pari_api.sh`: check the running local API responses.
- `testnet-factory.json`: public testnet deployment metadata.

Signing utilities read credentials from `/opt/puls-backend/.env`, which must
remain outside Git. RPC endpoints in the published source contain no access
tokens. Publishing these files does not run any transaction scripts.
