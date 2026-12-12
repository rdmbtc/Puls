# Contract release reports

Current deployment evidence is in `mainnet-deployment.json` and
`mainnet-e2e.json`. Arc Mainnet chain 5042 uses factory
`0x0a8deb889ba2d2b371db96b8b2ba6aed1c50ac5d`; market #0 is an internal
operator smoke test. Agent activity and registry anchors remain on Arc Testnet.
See `../MAINNET_HANDOFF.md` for the current integration handoff.

`AUDIT_MAINNET.md`, `MAINNET_REPORT.md`, `task2/` and `task3/` preserve dated
pre-deployment and integration reviews. Their statements about missing funds,
unavailable deployments or unfinished APIs describe those historical checkpoints.
The verified deployment reports and the task4 frontend report supersede them.
`../ARC_VALIDATION.md` likewise records the original validation checkpoint.

The release validation on 2026-12-13 passed 121 Arc contract tests, including
1024-run fuzz tests, without modifying the 245 files pinned by `audit-gate.json`.
That gate preserves the exact historical evidence set. Dependencies, compiled
artifacts, private delivery bundles, logs, memory exports and live snapshots are
excluded from Git. Rebuild and restore or regenerate the reviewed evidence before
using the gated deployment scripts; publication does not authorize a deployment.
