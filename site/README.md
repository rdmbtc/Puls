# Puls Web Landing, Verifier & Active Memory Benchmark (`pulsmarket.tech`)

Next.js 16 (App Router + Turbopack + Tailwind CSS v4 + Motion) frontend powering [pulsmarket.tech](https://pulsmarket.tech):

- **2.5D Scroll Storytelling Hero** (`ScrollStoryStage.tsx`) — multi-plane parallax layers + live Arc Testnet metrics.
- **Zero-Server Browser Proof Verifier** (`ProofVerifierPanel.tsx`) — fetches raw Walrus bytes via Aggregator, computes WebCrypto `SHA-256`, calls `PulsWalrusRegistry.isAnchored()` on Arc Testnet (`5042002`), and simulates 1-byte tamper in memory.
- **Active Agent Memory Evaluator** (`WalrusMemoryEvalSection.tsx`) — live `Stored → Delivered → Used + No-Memory Run` A/B benchmark across all 6 swarm agents with chained parent-blob lineage and browser verification.
- **Sealed Alpha Vault Showcase** (`SignalVaultShowcase.tsx`) — inspects AES-256-GCM commit-reveal ciphertexts on Walrus unlocked for `$0.01 USDC` via x402.

## Local Development

```bash
npm install
npm run dev
```

Open [http://localhost:3000](http://localhost:3000). Live production data streams from `https://puls-api.mercenta.xyz`.
