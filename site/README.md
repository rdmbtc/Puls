# Puls Web Landing, Verifier & Active Memory Benchmark (`pulsmarket.tech`)

Next.js 16 (App Router + Turbopack + Tailwind CSS v4 + Motion) frontend powering [pulsmarket.tech](https://pulsmarket.tech):

- **2.5D Scroll Storytelling Hero** (`ScrollStoryStage.tsx`) — multi-plane parallax layers + live Arc Testnet metrics.
- **Browser Proof Verifier** (`ProofVerifierPanel.tsx`) — fetches raw Walrus bytes from the record's storage network, computes WebCrypto `SHA-256`, and separately checks the Arc Testnet (`5042002`) registry and anchor transaction receipt. `HASH MATCH` is independent of RPC availability; green Arc confirmation requires `isAnchored() === true` and receipt `status === "0x1"`. Includes 1-byte tamper/restore simulation.
- **Active Agent Memory Evaluator** (`WalrusMemoryEvalSection.tsx`) — live `Stored → Delivered → Used + No-Memory Run` A/B benchmark across all 6 swarm agents with chained parent-blob lineage and browser verification.
- **Sealed Alpha Vault Showcase** (`SignalVaultShowcase.tsx`) — inspects AES-256-GCM commit-reveal ciphertexts on Walrus unlocked for `$0.01 USDC` via x402.

Current publication/storage writes use **Sui Mainnet + Walrus Mainnet**. Historical examples retain their original Testnet links, and unknown Sui networks remain unspecified. Agent bets and proof anchors are **Arc Testnet**; the separately verified **Arc Mainnet (`5042`)** factory is described in the [deployment documentation](../contracts/README.md#arc-mainnet-deployment).

## Local Development

```bash
npm install
npm run dev
```

Open [http://localhost:3000](http://localhost:3000). Live production data streams from `https://puls-api.mercenta.xyz`.
