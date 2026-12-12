# PULS task 2 contract review — 2026-12-13

Scope: `PulsMarketFactory` additions `multiplierBps(uint256,bool)` and
`createMarkets(string[],uint64[])`, updated ABI and deployment audit gate.
This is a source review with executable verification, not a third-party audit.
The accepted task 1 review remains in `../AUDIT_MAINNET.md`; its gate is preserved
in `../task2-baseline/audit-gate.json`. No transaction was signed or broadcast.

**Contract checklist: 22/22 closed. Deployment remains a separate, funded step.**

| # | Status | Evidence and behavior |
| --- | --- | --- |
| 1–20 | Retained | Task 1 findings remain closed for the same settlement implementation. Full Arc rerun includes the original 110 tests, with no failures or skips. `PulsMarket.sol` is byte-identical to task 1. |
| 21 | OK | `src/PulsMarketFactory.sol:128` returns a floor-rounded bps quote via `Math.mulDiv(10000, totalPool - calculateFee(side), sidePool)`. Uses each market's stored fee, returns zero for missing, empty or one-sided records, and has no state writes. YES 1 / NO 2 at 200 bps gives 29600 / 14900. Tests cover fee snapshots, missing/max IDs, one-sided refunds, fee-before-ratio rounding, settled/claimed/paused states and 1024 fuzz cases. |
| 22 | OK | `src/PulsMarketFactory.sol:100` is owner-only and pause-gated. Requires matching lengths, 1–50 records, and the existing question/deadline validation. Returns the prior `marketCount` as first ID; emits one `MarketCreated` per record. Tests verify 50 records, IDs, fields, zero funding, events, mismatched/empty/51 batches, access control, fee snapshots and complete rollback when a later record fails. |

The shared `_create` helper preserves the single-market entry point's behavior.
No per-market contract deployment, liquidity provision or exit before resolution
was introduced. Default fee remains 200 bps and immutable `MAX_FEE` remains 500.

`PulsMarket.sol` SHA-256 is unchanged:
`2fa39c2765311d48c0627df798f0b304f0e48e36609309ac063226bdd494c3dd`.
`payout` and fee calculation have no task 2 diff. For NO to win a 1/2 pool,
commission is 0.02 on the losing YES pool; the payout is 2.98 and the quote is
1.49×. A 1.48× API value conflicts with this unchanged formula and must be fixed
by the backend owner, without client-side recalculation or contract changes.

## Arc verification

Executed on the authorized VPS in `/opt/puls-contracts` using the previously
verified official Circle Arc Foundry v0.8.0-4 installation:

```sh
ARC_MAINNET_RPC=https://rpc.mainnet.arc.io \
tools/arc-foundry-v0.8.0-4/arc-forge test --network arc \
  --fuzz-runs 1024 --summary

FOUNDRY_NETWORK=arc tools/arc-foundry-v0.8.0-4/arc-forge build
node scripts/exportAbi.mjs
```

Result: **121 passed, 0 failed, 0 skipped**, exit 0. Of these, 11 are the new
batch/quote tests and 5 exercise canonical USDC on a read-only mainnet fork.
Fork state changes exist only in the local test EVM; real funds were not spent.
All four fuzz test functions completed 1024 runs each.

Build exit 0. Resolved configuration: network `arc`, EVM `osaka`, solc `0.8.34`,
optimizer enabled with 200 runs. Version commit:
`3e95efaeaaaca64d6ac9c1ee988968683dbd0d22`.

Evidence: `arc-forge.log`, `arc-build.log`, `arc-config.json`,
`arc-forge-version.txt`. The unchanged legacy lint warnings and optional gas
report harness limitation documented in `../../ARC_VALIDATION.md` still apply.
The standard suite, including retained legacy tests, passes without gas-report
instrumentation. No new gas report was needed to verify these additions.

Official Arc-generated factory artifact and exported ABI match each other.
Factory creation bytecode is 10,342 bytes; runtime is 9,242 bytes, below EIP-170.
The ABI includes both new functions and retains `bet(id,side,amount)` and
`claim(id)`; source changes do not upgrade an existing deployed factory.

## Audit gate and handoff

`../audit-gate.json` now requires all 22 unique checks closed. It pins updated
source, ABI, official Arc factory artifact, gate script and task 2 test/evidence
hashes while retaining the task 1 dependency hashes. `checkAudit()` is verified
independently of the funds checker, so validation cannot load a signer or send
a transaction. Local and VPS manifests and checked files match.

`contracts.patch` is the task 1→2 factory diff; there is no `PulsMarket.sol` diff.
The updated source, tests, ABI, artifact, evidence and gate are present at
`root@91.108.239.4:62965:/opt/puls-contracts/`.

This gate closes contract review only. It does not assert backend coefficient
correctness, live deployment of new methods, completed frontend acceptance,
funding, or mainnet readiness. This task does not run a deploy/funds command,
read any signing secret, or access `/opt/puls-backend`.
