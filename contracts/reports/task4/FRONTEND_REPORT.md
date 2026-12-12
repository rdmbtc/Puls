# Submission frontend and network documentation update

Source of truth: local repository, landing under `site/`, Flutter under `lib/` + `web/`. The server path `/opt/puls-contracts/frontend/` contains historical handoff copies, not a runnable Next.js/Flutter checkout. Updated source bundle: `/opt/puls-contracts/frontend/task4/`; contracts README: `/opt/puls-contracts/README.md`. No live site deployment was performed.

## Behavior

- `HASH MATCH` is a local comparison, independent of Arc availability. Green Arc confirmation requires hash equality, a positive registry lookup, Arc Testnet chainId `5042002`, and the recorded anchor transaction receipt with exact status `0x1`, matching transaction hash and registry recipient. RPC errors, wrong chain, missing/pending/reverted receipts, and hash mismatches never confirm. Tamper/restore rerun the same checks. Stale async results are bound to the original request/record and cannot confirm a newly selected proof.
- Current publication/storage is Sui Mainnet + Walrus Mainnet; agent trades and proof anchors remain Arc Testnet. Historical examples retain their actual Testnet links. Sui and Walrus network metadata is independent. Live API currently omits `suiNetwork` on some records; those records show the Sui network as unspecified instead of inventing an explorer link.
- Mainnet smoke market #0 is excluded from public lists only for chainId `5042` + factory `0x0a8deb889ba2d2b371db96b8b2ba6aed1c50ac5d`. The `INTERNAL SMOKE TEST ONLY` marker is excluded on all deployments. The separate Testnet market #0 and direct detail/claim access remain available.
- README documents Mainnet/Testnet deployments, report links, and the post-smoke Arc USDC snapshot `1.939572`. Supplied `28.xx` WAL is identified as historical; read-only Sui Mainnet check on 2026-12-13 returned `25.348256239` WAL.

## Validation

- `flutter analyze --no-pub`: 0 errors, 11 warnings, 268 informational notices; same baseline and final warning set. Analyzer exit 1 reflects existing warnings. Unrelated warnings were not changed.
- Flutter targeted tests: 43 executions passed across `pari_api_test`, `walrus_network_test`, `signal_commitment_test`, `proof_view_walrus_test`, `pari_task3_test`, `design_system_test`.
- `node --test src/components/walrus-crypto.test.mjs src/components/ProofVerifierPanel.test.mjs src/components/WalrusMemoryEvalSection.test.mjs src/lib/proof-network.test.mjs`: 15 passed, 0 failed. Component-level race regressions verify that an old restore or fetch failure cannot overwrite a newer receipt result, including Memory Eval refresh/run transitions.
- TypeScript and targeted ESLint: passed.
- `npm run build` in `site/`: passed.
- `flutter build web --wasm --release --no-pub`: passed (733.4 seconds), JavaScript + WASM artifacts built under `build/web/`.
- Live RPC read-only check: chain `0x4cef52` (5042002); actual recorded registry anchor receipt returned status `0x1`, matching registry recipient.
- `git diff --check` for touched paths: passed.

## Changed source files

- `README.md`
- `contracts/README.md`
- `site/README.md`
- `site/src/components/ProofVerifierPanel.tsx`
- `site/src/components/walrus-crypto.ts`
- `site/src/components/walrus-crypto.test.mjs`
- `site/src/components/ProofVerifierPanel.test.mjs`
- `site/src/components/WalrusMemoryEvalSection.test.mjs`
- `site/src/lib/puls-data.ts`
- `site/src/lib/proof-network.test.mjs`
- `site/src/components/FaqSection.tsx`
- `site/src/components/ScrollStoryStage.tsx`
- `site/src/components/SignalVaultShowcase.tsx`
- `site/src/components/WalrusMemoryEvalSection.tsx`
- `site/src/app/api/walrus/blob/[blobId]/route.ts`
- `api/walrus/blob/[blobId].js`
- `lib/data/pari/pari_config.dart`
- `lib/data/pari/pari_models.dart`
- `lib/data/pari/pari_api_client.dart`
- `lib/core/services/walrus_proof_service.dart`
- `lib/core/services/walrus_sha256_web.dart`
- `lib/core/services/walrus_sha256_stub.dart`
- `lib/core/services/signal_commitment.dart`
- `lib/core/widgets/walrus_proof_badge.dart`
- `lib/data/models/creator_signal.dart`
- `lib/features/agent/walrus_proofs_feed.dart`
- `lib/features/agent/swarm_view.dart`
- `lib/features/home/agent_demo_bet_banner.dart`
- `web/index.html`
- `test/pari_api_test.dart`
- `test/walrus_network_test.dart`
- `test/signal_commitment_test.dart`
- `test/design_system_test.dart`

Deployment reports copied from the server for local README links: `contracts/reports/mainnet-deployment.json`, `contracts/reports/mainnet-e2e.json` (existing verified server data; no new transactions).

This report: `contracts/reports/task4/FRONTEND_REPORT.md`.
