# Arc validation evidence — 2026-12-12

All RPC observations below were read-only calls executed from the authorized VPS.
No transaction was signed or broadcast. `/opt/puls-backend` was not accessed.

## Toolchain

Official installation instructions:
https://docs.arc.io/arc/tutorials/install-arc-foundry.md

Official repository and release:

- https://github.com/circlefin/arc-foundry
- https://github.com/circlefin/arc-foundry/releases/tag/v0.8.0-4
- https://github.com/circlefin/arc-foundry/releases/download/v0.8.0-4/arc-foundry-v0.8.0-4-x86_64-unknown-linux-gnu.tar.gz

Archive SHA-256, verified with `sha256sum -c archive.sha256`:

```text
78330505af7dc0d2c9b55fc1aed00d9d063581bb57054949d31ef1c1b4bdbc5e
archive.tar.gz: OK
```

Scoped installation on the VPS:
`/opt/puls-contracts/tools/arc-foundry-v0.8.0-4/`.
The official archive contains binaries named `forge`, `cast`, and `anvil`;
these were renamed `arc-forge`, `arc-cast`, and `arc-anvil` in that directory.
No global Foundry installation was overwritten.

```text
forge Version: 1.7.1-dev
Commit SHA: 3e95efaeaaaca64d6ac9c1ee988968683dbd0d22
Build Timestamp: 2026-11-02T15:38:59.688300050Z (1793633939)
Build Profile: release
```

The binary alone does not select Arc execution. Use `--network arc` or an Arc
profile with `network = "arc"`. Confirm with:

```sh
/opt/puls-contracts/tools/arc-foundry-v0.8.0-4/arc-forge config --json --network arc
```

Observed resolved configuration: `"network": "arc"`, `"evm_version": "osaka"`.
`evm_version` selects compiler bytecode; Arc network selection separately selects
Arc runtime rules. An upstream `forge` run cannot close the Arc audit item.

## Mainnet RPC observations

RPC: `https://rpc.mainnet.arc.io`; block observed: `36002916` (`0x2255c64`).

| Method / target | Result |
| --- | --- |
| `eth_chainId` | `0x13b2` = **5042** |
| `eth_gasPrice` | `0x5d21dba00` = **25,000,000,000**, 25 gwei |
| `eth_getCode(0x92c2fd35c0f1a501993be8e0fdae7caa34a8b80b)` | `0x` |
| Native `eth_getBalance(0xD138925168aD03fEe0Cca73cD949F1077C82c093)` | `1265492500047543` = **0.001265492500047543 USDC**, 18 decimals |
| ERC-20 `balanceOf` for the same address | `1265` = **0.001265 USDC**, 6 decimals |
| ERC-20 `decimals()` | **6** |
| `eth_getCode(USDC)` | **1798 bytes**, nonempty on mainnet and testnet |

USDC ERC-20 interface: `0x3600000000000000000000000000000000000000`.
The interface address has deployed bytecode despite its protocol-backed native
balance operations, so the factory constructor's `code.length > 0` check passes.
Native and ERC-20 USDC are two interfaces to the **same balance**, not two assets
that may be added together. ERC-20 balance truncates the native balance to 6 dp.

RPC examples (JSON-RPC method parameters):

```json
{"method":"eth_chainId","params":[]}
{"method":"eth_call","params":[{"to":"0x3600000000000000000000000000000000000000","data":"0x313ce567"},"latest"]}
{"method":"eth_call","params":[{"to":"0x3600000000000000000000000000000000000000","data":"0xfe575a87000000000000000000000000d138925168ad03fee0cca73cd949f1077c82c093"},"latest"]}
```

`isBlacklisted(address)` selector **0xfe575a87** returned a 32-byte ABI **false**
for the deployer on both mainnet and testnet. `isBlocklisted(address)` selector
**0x8e204c43** reverted on both networks. The supported spelling for the
contract's fail-closed preflight is therefore `isBlacklisted`.
Testnet `eth_chainId` was `0x4cef52` = 5042002 and `decimals()` was 6.

## Arc behavior and limits

Canonical runtime reference:
https://docs.arc.io/arc/references/evm-differences.md

- Arc's EVM baseline is Osaka. `PREVRANDAO` returns zero; it is not randomness.
- Native USDC has 18 dp; ERC-20 amounts have 6 dp. Contract pools and payouts
  use only ERC-20 units and never `msg.value` or native balances.
- `maxFeePerGas` must be at least **20 gwei**. Below-floor transactions may be
  silently dropped with no receipt. A floor is not a substitute for using the
  latest RPC fee estimate when the base fee is higher.
- A nonzero native-value transfer to `address(0)` reverts. Zero-value calls to
  zero are a distinct case. USDC recipients must be checked before transfers.
- Check `isBlacklisted` before attempting a USDC transfer. A runtime state
  change between preflight and execution remains possible; safe transfers
  must revert atomically and leave the user's claim available for retry.

The introductory instructions in Arc docs say blocklist reverts consume gas
without a receipt. The detailed canonical EVM reference says an **included**
transaction that reverts on a runtime blocklist check still consumes gas.
https://docs.arc.io/integrate/infrastructure/compliance.md distinguishes sender
rejection before inclusion (no gas/no receipt) from included runtime transfer
reverts (gas consumed, failed receipt). Do not assume a receipt always arrives,
or treat a missing receipt as proof of success. No live blocked-address transfer
was attempted to resolve this documentation inconsistency.

## MegaMemory MCP configuration

The existing VPS installation was configured only at the known entry:
`/root/.config/opencode/opencode.json`,
`mcp.megamemory.env.MEGAMEMORY_DB_PATH = "/opt/puls-memory/.megamemory/knowledge.db"`.
No other MCP settings or credentials were printed or changed.

## Execution results

The following read-only mainnet-fork run completed successfully on the VPS:

```sh
cd /opt/puls-contracts
ARC_MAINNET_RPC=https://rpc.mainnet.arc.io \
tools/arc-foundry-v0.8.0-4/arc-forge test --network arc \
  --match-contract PulsArcForkTest --summary -vvv
```

Output saved to `/opt/puls-contracts/reports/arc-fork.log`: **5 passed, 0 failed,
0 skipped**, process exit **0**. Solc 0.8.34 compiled the fork test successfully.

| Fork test | Result |
| --- | --- |
| Canonical factory construction, USDC metadata/blocklist and native/ERC-20 balance consistency | PASS |
| Native nonzero transfer to `address(0)` rejects and preserves source balance | PASS |
| One-sided losing-side refund, zero fee, claim while paused | PASS |
| YES 1 USDC vs NO 2 USDC, NO wins: payout 2.98, fee 0.02 | PASS |
| YES 1 USDC vs NO 2 USDC, YES wins: payout 2.96, fee 0.04 | PASS |

`vm.createSelectFork` reads real mainnet state, then `vm.deal` supplies synthetic
native USDC balances only inside the local Arc EVM. The actual canonical ERC-20
USDC interface processes local approvals, stakes and claims. No mock token is
used in these five tests; no real funds are spent and no transaction is broadcast.
When `ARC_MAINNET_RPC` is unset, these five tests explicitly skip; a skip does not
count as Arc validation.

The full contract-suite results and exact package integrity hashes belong to the
final audit report. Fork success alone is not a deployment authorization.

The final complete suite was subsequently run with:

```sh
ARC_MAINNET_RPC=https://rpc.mainnet.arc.io \
tools/arc-foundry-v0.8.0-4/arc-forge test --network arc \
  --fuzz-runs 1024 --summary
```

Result: **110 passed, 0 failed, 0 skipped**, exit **0**, including the 28 new
pari-mutuel tests, 5 mainnet-fork tests, and the retained legacy suite. All three
fuzz test functions completed 1024 runs each. Log:
`/opt/puls-contracts/reports/arc-full-suite.log`.

An optional whole-suite `--gas-report` run produced **107 passed, 3 failed**:
the three retained CPMM tests predict a CREATE nonce for constructor allowance,
and gas-report instrumentation changes that behavior. The failure trace is
preserved in `reports/arc-gas-report-suite.log`. The same final sources pass all
110 tests without this optional instrumentation. The dedicated factory/fork
gas-report run passes all 5 tests and is saved as `reports/arc-factory-gas.log`.
These legacy harness instrumentation failures are not hidden as a clean run.

Actual canonical-USDC fork gas report (local execution, not a live fee quote):

| Operation | Gas |
| --- | --- |
| Factory deployment | 2,013,343 |
| `createMarket` | 98,890–121,214 |
| `bet` | 142,105–142,130 |
| `claim` | 138,319–141,403 |
| `resolveMarket` | 69,104–87,307 |

Question length and storage warmth affect gas; transactions may add intrinsic
costs and calldata. Use live `eth_estimateGas` before signing. The plan's 90k bet
and 70k claim figures are lower than these measured guarded implementations.
The mapping-based creation is below the plan's 180k creation budget in these
examples, without per-market deployment or owner-funded liquidity.

Build command for this release (`build` does not accept the `--network` flag):

```sh
FOUNDRY_NETWORK=arc tools/arc-foundry-v0.8.0-4/arc-forge build
```

Exit **0**; resolved config reports network `arc`, EVM `osaka`, Solc `0.8.34`,
optimizer enabled with 200 runs. Log: `reports/arc-build.log`. Lint warnings in
retained legacy contracts do not certify them for mainnet deployment.

Arc-generated artifacts (SHA-256):

| Path | SHA-256 |
| --- | --- |
| `out/PulsMarketFactory.sol/PulsMarketFactory.json` | `ab029403baa4aa827e9d17efbb3ef29ed653552e5c5b053faccbce8701e3bdb7` |
| `abi/PulsMarketFactory.json` | `47345a054dfd3a88dd0a2e5379736a1c0e268daef1b70a6cd78567a3e93b1134` |
| `out/PulsMarket.sol/PulsMarket.json` | `8f40ac13f131b02621fc43e9d9c45fa5b2974ffd89beb92bdd4eeb7e3b4c5480` |
| `abi/PulsMarket.json` | `37517e5f3dc66819f61f5a7bb8ace1921282415f10551d2defa5c3eb0985b570` |

Factory creation bytecode is 9667 bytes and runtime bytecode is 8567 bytes.
`PulsMarket` is an internal math/storage library, not a per-market deployment.
