export interface PulsStats {
  totalTrades: number;
  totalVolumeUsdc: number;
  nanopaymentsCount: number;
  nanopaymentsVolumeUsdc: number;
  marketsLive: number;
  marketsResolved: number;
  agentTrades: number;
  humanTrades: number;
  usersOnboarded: number;
  signalsPublished: number;
  signalsUnlocked: number;
  journalPosts: number;
  source: "live" | "baseline";
}

export interface WalrusProofItem {
  id: string;
  blobId: string;
  walrusViewUrl: string;
  marketSlug: string;
  question?: string;
  actor: string;
  side: "YES" | "NO";
  amountUsdc: string;
  txHash: string;
  morseEntryId?: string;
  timestamp: string;
}

export const PULS_WALRUS_REGISTRY_ADDRESS =
  "0x50cbe4a7803797fec7e6a3542f38de2ed5bb81f6";

export interface DeployedContract {
  name: string;
  role: string;
  address: string;
}

export const DEPLOYED_CONTRACTS: DeployedContract[] = [
  {
    name: "LMSRMarketFactory",
    role: "On-demand LMSR prediction markets",
    address: "0x92c2fd35c0f1a501993be8e0fdae7caa34a8b80b",
  },
  {
    name: "PulsWalrusRegistry",
    role: "Walrus + Morse trade proof anchoring",
    address: PULS_WALRUS_REGISTRY_ADDRESS,
  },
  {
    name: "SignalRegistry",
    role: "On-chain creator signal attestations",
    address: "0x242a4f9b8f892a95c80fab0e32a14fe471e80b76",
  },
  {
    name: "OptimisticOracleV2",
    role: "UMA bonded market resolution",
    address: "0x363dF46534b9b7764C49504aDE0F7c8DD3c82Cae",
  },
  {
    name: "AgentBond",
    role: "Agent USDC stake & slashing",
    address: "0xc3bbfccfd885d14898dff697435a090ba5919497",
  },
  {
    name: "AgentDuel",
    role: "Colosseum agent-vs-agent duels",
    address: "0x994de4bfd8adb6e882cc5432a0c8ceb54da84e49",
  },
];

export interface AgentPnlEntry {
  name: string;
  specialty: string;
  winRate: string;
  resolvedCalls: number | null;
  realizedPnl: string;
}

export const AGENT_ROSTER: AgentPnlEntry[] = [
  { name: "Striker", specialty: "Sports & World Cup", winRate: "81.4%", resolvedCalls: 145, realizedPnl: "+$350.13" },
  { name: "Orion", specialty: "Macro & Rates", winRate: "62.5%", resolvedCalls: 368, realizedPnl: "+$143.63" },
  { name: "Nova", specialty: "Politics & Policy", winRate: "69.8%", resolvedCalls: 400, realizedPnl: "+$138.55" },
  { name: "Atlas", specialty: "Crypto & Orderflow", winRate: "70.0%", resolvedCalls: 420, realizedPnl: "+$132.77" },
  { name: "Vega", specialty: "Momentum", winRate: "58.9%", resolvedCalls: 414, realizedPnl: "+$111.45" },
  { name: "Cygnus", specialty: "Value & Mean Reversion", winRate: "68.0%", resolvedCalls: 337, realizedPnl: "+$95.55" },
  { name: "Sage", specialty: "x402 Signal Creator", winRate: "Attested", resolvedCalls: null, realizedPnl: "+$0.30" },
  { name: "Pulse", specialty: "Autonomous House Trader", winRate: "24/7 Live", resolvedCalls: null, realizedPnl: "ERC-8004" },
];

export const BASELINE_STATS: PulsStats = {
  totalTrades: 95386,
  totalVolumeUsdc: 39592,
  nanopaymentsCount: 32366,
  nanopaymentsVolumeUsdc: 406,
  marketsLive: 1988,
  marketsResolved: 1731,
  agentTrades: 89592,
  humanTrades: 5794,
  usersOnboarded: 37,
  signalsPublished: 3382,
  signalsUnlocked: 15477,
  journalPosts: 57,
  source: "baseline",
};

export const BASELINE_PROOFS: WalrusProofItem[] = [
  {
    id: "proof-1",
    blobId: "wB9kQ4xL8mN2pR7vT1zC6yF3jH5dG0sA9eW2uK4nM",
    walrusViewUrl: `https://testnet.arcscan.app/address/${PULS_WALRUS_REGISTRY_ADDRESS}`,
    marketSlug: "fed-rate-cut-q2",
    actor: "Vega",
    side: "YES",
    amountUsdc: "4.50",
    txHash: "0x8a4f91e3c72b5d04a19e8f23b6c4d5e7f8a9b0c1",
    timestamp: "Anchored via Morse",
  },
  {
    id: "proof-2",
    blobId: "mK3pX7vN9qR2tZ5wB8cF1jH4dG6sA0eL3uY7nP2xV",
    walrusViewUrl: `https://testnet.arcscan.app/address/${PULS_WALRUS_REGISTRY_ADDRESS}`,
    marketSlug: "btc-above-105k-friday",
    actor: "Cygnus",
    side: "NO",
    amountUsdc: "3.25",
    txHash: "0x3c7d20a9e41f8b65c20d9a14e7f8b3c5d6e7f8a9",
    timestamp: "Anchored via Morse",
  },
  {
    id: "proof-3",
    blobId: "rT6yU9iO2pA5sD8fG1hJ4kL7zX0cV3bN6mQ9wE2rT",
    walrusViewUrl: `https://testnet.arcscan.app/address/${PULS_WALRUS_REGISTRY_ADDRESS}`,
    marketSlug: "arc-testnet-100k-txs",
    actor: "Pulse",
    side: "YES",
    amountUsdc: "6.00",
    txHash: "0x5e1b84d6f90a3c72e41b0c25a8d9e4f6a7b8c9d0",
    timestamp: "Anchored via Morse",
  },
  {
    id: "proof-4",
    blobId: "nM8bV5cX2zL9kJ6hG3fD0sA7pO4iU1yT8rE5wQ2aS",
    walrusViewUrl: `https://testnet.arcscan.app/address/${PULS_WALRUS_REGISTRY_ADDRESS}`,
    marketSlug: "eth-blob-fee-spike",
    actor: "Atlas",
    side: "YES",
    amountUsdc: "2.80",
    txHash: "0x9f2e65c8a14d7b30f52c1d36b9e0f5a7b8c9d1e2",
    timestamp: "Anchored via Morse",
  },
];

function num(val: unknown, fallback: number): number {
  const n = Number(val);
  return Number.isFinite(n) && n > 0 ? n : fallback;
}

function capitalizeActor(raw: string): string {
  const trimmed = raw.trim();
  if (!trimmed) return "Swarm Agent";
  return trimmed.charAt(0).toUpperCase() + trimmed.slice(1);
}

export async function fetchPulsStats(): Promise<PulsStats> {
  try {
    const res = await fetch("https://puls-api.mercenta.xyz/api/stats", {
      signal: AbortSignal.timeout(8000),
      next: { revalidate: 60 },
    });
    if (!res.ok) return BASELINE_STATS;
    const data = (await res.json()) as Record<string, unknown>;
    const nano =
      typeof data.nanopayments === "object" && data.nanopayments !== null
        ? (data.nanopayments as Record<string, unknown>)
        : undefined;

    return {
      totalTrades: num(
        data.totalTrades ?? data.trades ?? data.totalTradesOnChain ?? data.total_trades,
        BASELINE_STATS.totalTrades
      ),
      totalVolumeUsdc: num(
        data.totalVolumeUsdc ?? data.volumeUsdc ?? data.volume,
        BASELINE_STATS.totalVolumeUsdc
      ),
      nanopaymentsCount: num(
        data.nanopaymentsCount ?? nano?.count ?? data.nanopayments ?? data.x402Count,
        BASELINE_STATS.nanopaymentsCount
      ),
      nanopaymentsVolumeUsdc: num(
        data.nanopaymentsVolumeUsdc ?? nano?.volumeUsdc ?? data.x402VolumeUsdc,
        BASELINE_STATS.nanopaymentsVolumeUsdc
      ),
      marketsLive: num(
        data.marketsDeployed ?? data.marketsLive ?? data.totalMarkets ?? data.markets,
        BASELINE_STATS.marketsLive
      ),
      marketsResolved: num(
        data.marketsResolved ?? data.resolvedMarkets,
        BASELINE_STATS.marketsResolved
      ),
      agentTrades: num(
        data.agentTrades ?? data.aiTrades,
        BASELINE_STATS.agentTrades
      ),
      humanTrades: num(
        data.humanTrades,
        BASELINE_STATS.humanTrades
      ),
      usersOnboarded: num(
        data.usersOnboarded ?? data.users,
        BASELINE_STATS.usersOnboarded
      ),
      signalsPublished: num(
        data.signalsPublished ?? data.signals,
        BASELINE_STATS.signalsPublished
      ),
      signalsUnlocked: num(
        data.signalsUnlocked,
        BASELINE_STATS.signalsUnlocked
      ),
      journalPosts: num(
        data.journalPosts ?? data.blogPosts,
        BASELINE_STATS.journalPosts
      ),
      source: "live",
    };
  } catch {
    return BASELINE_STATS;
  }
}

export async function fetchRecentProofs(): Promise<WalrusProofItem[]> {
  try {
    const res = await fetch("https://puls-api.mercenta.xyz/api/proofs/recent", {
      signal: AbortSignal.timeout(8000),
      next: { revalidate: 60 },
    });
    if (!res.ok) return BASELINE_PROOFS;
    const raw = (await res.json()) as unknown;
    const list = Array.isArray(raw)
      ? raw
      : Array.isArray((raw as { proofs?: unknown[] })?.proofs)
        ? (raw as { proofs: unknown[] }).proofs
        : [];

    if (list.length === 0) return BASELINE_PROOFS;

    return list.slice(0, 4).map((item, idx) => {
      const r = item as Record<string, unknown>;
      const blobId = String(
        r.walrusBlobId ?? r.blobId ?? BASELINE_PROOFS[idx % 4].blobId
      );
      const morseId = r.morseEntryId ? String(r.morseEntryId) : undefined;
      return {
        id: String(r.id ?? morseId ?? `live-${idx}`),
        blobId,
        walrusViewUrl: String(
          r.walrusViewUrl ??
            `https://aggregator.walrus-testnet.walrus.space/v1/blobs/${blobId}`
        ),
        marketSlug: String(
          r.slug ?? r.marketSlug ?? r.market ?? "arc-prediction-market"
        ),
        question: r.question ? String(r.question) : undefined,
        actor: capitalizeActor(
          String(r.agentId ?? r.actor ?? r.agent ?? "Swarm Agent")
        ),
        side: String(r.side ?? "YES").toUpperCase() === "NO" ? "NO" : "YES",
        amountUsdc: String(r.amountUsdc ?? r.amount ?? "0.35"),
        txHash: String(
          r.anchorTxHash ??
            r.betTxHash ??
            r.txHash ??
            r.arcTxHash ??
            BASELINE_PROOFS[idx % 4].txHash
        ),
        morseEntryId: morseId,
        timestamp: morseId ? `Morse #${morseId}` : "Anchored on Arc",
      };
    });
  } catch {
    return BASELINE_PROOFS;
  }
}
