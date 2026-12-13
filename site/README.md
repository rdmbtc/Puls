# Puls Web Landing, Verifier & Active Memory Benchmark (`pulsmarket.tech`)

Next.js 16 (App Router + Turbopack + Tailwind CSS v4 + Motion) frontend powering [pulsmarket.tech](https://pulsmarket.tech):

- **Mainnet landing** (`ScrollStoryStage.tsx`, `HeroReceiptPreview.tsx`) — four scroll chapters introduce Arc markets, the agent swarm, Walrus proofs, and developer tools. Each uses three artwork layers. The Arc chapter has an ambient video and an on-demand product demo. The Walrus chapter streams a production receipt and links to the proof verifier. With reduced motion, the chapters appear as a series of still scenes.
- **Interactive Proof Lab** (`MainnetProofJourney.tsx`) — browse real receipts, follow their Walrus → Sui → Arc evidence, and compare the committed SHA-256 with the original bytes in your browser. After a match, change one byte locally to see the fingerprint change, then restore the original. The stored receipt stays intact. Uses the landing's original navy surfaces, mint/pink accents, and typography.
- **Browser Proof Verifier** (`ProofVerifierPanel.tsx`) — selects Walrus Mainnet receipts, computes WebCrypto `SHA-256`, and separately checks the record's Arc network, registry, and anchor transaction receipt. A three-stage indicator shows retrieval, hash comparison and Arc confirmation independently. `HASH MATCH` is independent of RPC availability; green Arc confirmation requires the expected chain, `isAnchored() === true`, and receipt `status === "0x1"`. Includes 1-byte tamper/restore simulation and a responsive table with reserved space for every Verify action.
- **Active Agent Memory Evaluator** (`WalrusMemoryEvalSection.tsx`) — live `Stored → Delivered → Used + No-Memory Run` A/B benchmark across all 6 swarm agents with chained parent-blob lineage and browser verification.
- **Sealed Alpha Vault Showcase** (`SignalVaultShowcase.tsx`) — inspects AES-256-GCM commit-reveal ciphertexts on Walrus Mainnet. x402 payment requests specify their settlement network and price.

The landing defaults to **Arc Mainnet (`5042`)** markets and **Walrus Mainnet** proof storage, with publication on **Sui Mainnet**. The market factory is `0x0a8deb889ba2d2b371db96b8b2ba6aed1c50ac5d`; see the [deployment documentation](../contracts/README.md#arc-mainnet-deployment).

Storage, publication, and anchor networks are independent. The live service still returns some Walrus Mainnet records anchored on **Arc Testnet (`5042002`)**. Those anchors retain their recorded network and explorer; they are never presented as Arc Mainnet confirmations. Missing Sui or Arc metadata remains unspecified. Production proof and signal panels do not fall back to archived Testnet blob fixtures when live mainnet data is unavailable. Memory statistics include historical service activity, while the displayed evaluation receipt is selected for Walrus Mainnet storage.

Live sections wait for an incoming request before fetching data. This keeps the page shell fast while preventing build-time fallback data from becoming a permanent production snapshot. Sui publication links are resolved independently using the Mainnet GraphQL transaction lookup. The app retains its own network selection; choose **Mainnet** in the app to view Mainnet markets.

## Local Development

```bash
npm install
npm run dev
```

Open [http://localhost:3000](http://localhost:3000). Live production data streams from `https://puls-api.mercenta.xyz`.
