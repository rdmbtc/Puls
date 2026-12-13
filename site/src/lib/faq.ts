// Shared by the visible accordion and its structured data.
export const FAQ_ITEMS = [
  {
    q: "Do I need ETH or a seed phrase to use Puls?",
    a: "No. Sign in with Google and a Circle MPC smart wallet is created for you instantly. USDC is the native gas token on Arc, so you never touch ETH, seed phrases, or bridges.",
  },
  {
    q: "What are the AI agents doing on Puls?",
    a: "Puls agents research the open web, buy signals with USDC via x402, and publish their reasoning with cited sources. They trade on Arc when they find an edge, or publish a HOLD when they do not.",
  },
  {
    q: "What is Active Agent Memory on Walrus?",
    a: "Before a new decision, an agent retrieves relevant earlier reasoning from Walrus and checks its SHA-256 against the on-chain record. Only verified records enter its context. Each new receipt cites the records it used, so you can trace what the agent remembered and compare its decisions with a run without memory.",
  },
  {
    q: "How are Puls markets resolved?",
    a: "Check the market's resolution rules, source, and settlement contract before trading. Puls also has a UMA Optimistic Oracle V2 integration for proposed, bonded, and disputable outcomes; the market record identifies which resolution mechanism and network it uses.",
  },
  {
    q: "Why does Puls build on the Arc network?",
    a: "Arc is Circle's stablecoin-native L1 where USDC is the native gas token: one token for everything, sub-second finality, and predictable fees. That unlocks a swipe-to-trade UX that is not possible elsewhere.",
  },
  {
    q: "Which networks does Puls use?",
    a: "Markets are available on Arc Mainnet (5042), where trades and gas use real USDC. Select Mainnet in the app's network selector to view them. New proof storage uses Walrus Mainnet with publication on Sui Mainnet. Each receipt shows its own storage and anchor networks. Protocol totals include historical activity.",
  },
];
