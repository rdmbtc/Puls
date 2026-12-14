import * as React from "react";

export const PULS_API_BASE = "https://puls-api.mercenta.xyz";
export const WALRUS_AGGREGATOR_BASE =
  "https://aggregator.walrus-mainnet.walrus.space/v1/blobs";
export const WALRUS_TESTNET_AGGREGATOR_BASE =
  "https://aggregator.walrus-testnet.walrus.space/v1/blobs";
export const ARC_MAINNET_CHAIN_ID = 5042;
export const ARC_TESTNET_CHAIN_ID = 5042002;
export const ARC_MAINNET_FACTORY_ADDRESS = "0x0a8deb889ba2d2b371db96b8b2ba6aed1c50ac5d";
export const ARC_MAINNET_RPC = "https://rpc.mainnet.arc.io";
export const ARC_TESTNET_RPC = "https://rpc.testnet.arc.io";
export const ARCSCAN_BASE = "https://explorer.arc.io";
export const ARC_TESTNET_EXPLORER_BASE = "https://testnet.arcscan.app";
export const SUISCAN_MAINNET_BASE = "https://suiscan.xyz/mainnet";
export const PULS_WALRUS_REGISTRY_ADDRESS =
  "0x50cbe4a7803797fec7e6a3542f38de2ed5bb81f6";
const ARC_MAINNET_REGISTRY_ADDRESS = "0x70fb914d87d066908e7d3a968e6a420e65dca883";
export const MORSE_PUBLICATION_SLUG = "puls-market";

export type ProofNetwork = "mainnet" | "testnet";

export interface ProofNetworkMetadata {
  suiNetwork?: ProofNetwork;
  walrusNetwork?: ProofNetwork;
  suiscanTxUrl?: string;
  arcNetwork?: ProofNetwork;
  arcChainId?: 5042 | 5042002;
  registryAddress?: string;
  arcTxUrl?: string;
}

interface ProofNetworkRecord extends ProofNetworkMetadata {
  blobId?: string;
  walrusBlobId?: string;
  walrusViewUrl?: string;
  suiTxDigest?: string | null;
  anchorTxHash?: string | null;
  betTxHash?: string;
  txHash?: string;
}

function arcExplorerNetwork(value?: string): ProofNetwork | undefined {
  try {
    const url = new URL(value ?? "");
    if (url.protocol !== "https:" || url.username || url.password || url.search || url.hash) return undefined;
    if (!/^\/(?:tx\/0x[\da-fA-F]{64}|address\/0x[\da-fA-F]{40})\/?$/.test(url.pathname)) return undefined;
    if (url.host === "explorer.arc.io") return "mainnet";
    if (["testnet.arcscan.app", "explorer.testnet.arc.io"].includes(url.host)) return "testnet";
  } catch { /* An arbitrary explorer cannot establish chain identity. */ }
  return undefined;
}

export function getProofArcNetwork(record: ProofNetworkMetadata): ProofNetwork | undefined {
  const chain = record.arcChainId === 5042 ? "mainnet" : record.arcChainId === 5042002 ? "testnet" : undefined;
  const network = proofNetwork(record.arcNetwork);
  const explorer = arcExplorerNetwork(record.arcTxUrl);
  const recorded = [chain, network, explorer].filter((value): value is ProofNetwork => value === "mainnet" || value === "testnet");
  return new Set(recorded).size === 1 ? recorded[0] : undefined;
}

export function getProofArcNetworkLabel(record: ProofNetworkMetadata): string {
  const network = getProofArcNetwork(record);
  return network === "mainnet" ? "Arc Mainnet (5042)" : network === "testnet" ? "Arc Testnet (5042002)" : "Arc network not recorded";
}

export function getProofArcTxUrl(record: ProofNetworkRecord, transactionHash?: string | null): string | undefined {
  const hash = transactionHash ?? record.anchorTxHash ?? record.betTxHash ?? record.txHash;
  const network = getProofArcNetwork(record);
  if (!network || !hash || !/^0x[\da-fA-F]{64}$/.test(hash)) return undefined;
  return `${network === "mainnet" ? ARCSCAN_BASE : ARC_TESTNET_EXPLORER_BASE}/tx/${hash}`;
}

export function getProofArcVerificationContext(record: ProofNetworkMetadata): {
  chainId: 5042 | 5042002; rpcUrl: string; registryAddress: string;
} | undefined {
  const network = getProofArcNetwork(record);
  const registry = record.registryAddress;
  if (!network || !record.arcChainId || !registry || !/^0x(?!0{40}$)[\da-fA-F]{40}$/.test(registry) ||
      !matchesRegistry(registry, network)) return undefined;
  return {
    chainId: record.arcChainId,
    rpcUrl: network === "mainnet" ? ARC_MAINNET_RPC : ARC_TESTNET_RPC,
    registryAddress: registry,
  };
}

function proofNetwork(value: unknown): ProofNetwork | undefined {
  return value === "mainnet" || value === "testnet" ? value : undefined;
}

function matchesRegistry(address: string, network: ProofNetwork) {
  const foreign = network === "mainnet" ? PULS_WALRUS_REGISTRY_ADDRESS : ARC_MAINNET_REGISTRY_ADDRESS;
  return address.toLowerCase() !== foreign;
}

// Reject conflicting aliases before normalization can discard one of them.
function matchesArcScope(raw: Record<string, unknown>, network: ProofNetwork) {
  const chainId = network === "mainnet" ? ARC_MAINNET_CHAIN_ID : ARC_TESTNET_CHAIN_ID;
  for (const url of [raw.explorerUrl, raw.arcTxUrl, raw.arc_tx_url]) {
    const explorer = typeof url === "string" ? arcExplorerNetwork(url) : undefined;
    if (explorer && explorer !== network) return false;
  }
  for (const address of [raw.factoryAddress, raw.factory_address, raw.factory]) {
    if (address == null) continue;
    const mainnetFactory = String(address).toLowerCase() === ARC_MAINNET_FACTORY_ADDRESS;
    if (mainnetFactory !== (network === "mainnet")) return false;
  }
  return [raw.registryAddress, raw.registry_address].every((address) =>
      address == null || (typeof address === "string" && matchesRegistry(address, network))) &&
    [raw.arcChainId, raw.arc_chain_id, raw.chainId, raw.chain_id].every((id) =>
      id == null || id === chainId || id === String(chainId)) &&
    [raw.arcNetwork, raw.arc_network, raw.network].every((label) =>
      label == null || label === network);
}

function knownWalrusUrl(record: ProofNetworkRecord): URL | undefined {
  try {
    const url = new URL(record.walrusViewUrl ?? "");
    const blobId = record.blobId ?? record.walrusBlobId;
    if (url.protocol === "https:" && !url.search && !url.hash &&
        !url.username && !url.password &&
        ["aggregator.walrus-mainnet.walrus.space", "aggregator.walrus-testnet.walrus.space"].includes(url.host) &&
        (!blobId || url.pathname === `/v1/blobs/${encodeURIComponent(blobId)}`)) {
      return url;
    }
  } catch { /* Missing network metadata is kept unknown. */ }
  return undefined;
}

export function getProofStorageNetwork(record: ProofNetworkRecord): ProofNetwork | undefined {
  const url = knownWalrusUrl(record);
  if (url) return url.host === "aggregator.walrus-mainnet.walrus.space" ? "mainnet" : "testnet";
  return proofNetwork(record.walrusNetwork);
}

export function getProofWalrusUrl(record: ProofNetworkRecord): string {
  const recordedUrl = knownWalrusUrl(record);
  if (recordedUrl) return recordedUrl.href;
  const blobId = encodeURIComponent(record.blobId ?? record.walrusBlobId ?? "");
  const network = getProofStorageNetwork(record);
  if (!network) return `/api/walrus/blob/${blobId}`;
  const base = network === "mainnet" ? WALRUS_AGGREGATOR_BASE : WALRUS_TESTNET_AGGREGATOR_BASE;
  return `${base}/${blobId}`;
}

export function getProofSuiTxUrl(record: ProofNetworkRecord): string | undefined {
  const digest = record.suiTxDigest?.trim();
  if (!digest) return undefined;
  try {
    const url = new URL(record.suiscanTxUrl ?? "");
    const network = proofNetwork(url.pathname.split("/")[1]);
    if (url.protocol === "https:" && url.host === "suiscan.xyz" &&
        !url.search && !url.hash && !url.username && !url.password && network &&
        url.pathname === `/${network}/tx/${encodeURIComponent(digest)}` &&
        (!record.suiNetwork || record.suiNetwork === network)) return url.href;
  } catch { /* Construct an explorer URL only with a recorded Sui network. */ }
  const network = proofNetwork(record.suiNetwork);
  return network ? `https://suiscan.xyz/${network}/tx/${encodeURIComponent(digest)}` : undefined;
}

export function getProofNetworkLabel(record: ProofNetworkRecord): string {
  const suiUrl = getProofSuiTxUrl(record);
  const sui = proofNetwork(record.suiNetwork) ??
    (suiUrl ? proofNetwork(new URL(suiUrl).pathname.split("/")[1]) : undefined);
  const walrus = getProofStorageNetwork(record);
  const label = (network: ProofNetwork) => network === "mainnet" ? "Mainnet" : "Testnet";
  return `${sui ? `Sui ${label(sui)}` : "Sui network not recorded"} + ${walrus ? `Walrus ${label(walrus)}` : "Walrus network not recorded"}`;
}

function hasMainnetStorage(record: ProofNetworkRecord) {
  return getProofStorageNetwork(record) === "mainnet" &&
    record.walrusNetwork !== "testnet" && record.suiNetwork !== "testnet" &&
    !record.suiscanTxUrl?.startsWith("https://suiscan.xyz/testnet/") &&
    !record.walrusViewUrl?.startsWith(`${WALRUS_TESTNET_AGGREGATOR_BASE}/`);
}

function matchesStorageScope(raw: Record<string, unknown>) {
  return [raw.walrusNetwork, raw.walrus_network, raw.suiNetwork, raw.sui_network]
      .every((network) => network == null || network === "mainnet") &&
    [raw.walrusViewUrl, raw.walrus_view_url].every((url) =>
      typeof url !== "string" || !url.startsWith(`${WALRUS_TESTNET_AGGREGATOR_BASE}/`));
}

export function proofMatchesNetwork(record: ProofNetworkRecord, network: ProofNetwork) {
  return getProofArcNetwork(record) === network && hasMainnetStorage(record);
}

function mapProofNetworkMetadata(raw: Record<string, unknown>): ProofNetworkMetadata {
  const chainId = Number(raw.arcChainId ?? raw.arc_chain_id ?? raw.chainId ?? raw.chain_id);
  const registry = raw.registryAddress ?? raw.registry_address;
  const arcTxUrl = raw.arcTxUrl ?? raw.arc_tx_url;
  return {
    suiNetwork: proofNetwork(raw.suiNetwork ?? raw.sui_network),
    walrusNetwork: proofNetwork(raw.walrusNetwork ?? raw.walrus_network),
    suiscanTxUrl: typeof (raw.suiscanTxUrl ?? raw.suiscan_tx_url) === "string" ? String(raw.suiscanTxUrl ?? raw.suiscan_tx_url) : undefined,
    arcNetwork: proofNetwork(raw.arcNetwork ?? raw.arc_network ?? raw.network),
    arcChainId: chainId === 5042 || chainId === 5042002 ? chainId : undefined,
    registryAddress: typeof registry === "string" ? registry : undefined,
    arcTxUrl: typeof arcTxUrl === "string" ? arcTxUrl : undefined,
  };
}

function mergeProofMetadata(base: ProofNetworkMetadata, raw: Record<string, unknown>): ProofNetworkMetadata {
  return { ...base, ...Object.fromEntries(Object.entries(mapProofNetworkMetadata(raw)).filter(([, value]) => value !== undefined)) };
}

// Resolve missing publication identity independently of the storage URL. Sui's
// public JSON-RPC has retired; a GraphQL digest lookup identifies the actual chain.
async function resolveSuiMainnetMetadata<T extends ProofNetworkRecord>(records: T[]): Promise<T[]> {
  const missing = records.filter((r) => !r.suiNetwork && !getProofSuiTxUrl(r) && /^[1-9A-HJ-NP-Za-km-z]{32,64}$/.test(r.suiTxDigest ?? ""));
  if (!missing.length) return records;
  const digests = [...new Set(missing.map((r) => r.suiTxDigest!))].slice(0, 32);
  try {
    const query = `{ ${digests.map((digest, i) => `tx${i}: transaction(digest: ${JSON.stringify(digest)}) { digest }`).join(" ")} }`;
    const response = await fetch("https://graphql.mainnet.sui.io/graphql", {
      method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ query }),
      cache: "no-store", signal: AbortSignal.timeout(3500),
    });
    if (!response.ok) return records;
    const payload = await response.json() as { data?: Record<string, { digest?: string } | null> };
    const confirmed = new Set(digests.filter((digest, i) => payload.data?.[`tx${i}`]?.digest === digest));
    return records.map((record) => !record.suiNetwork && confirmed.has(record.suiTxDigest ?? "")
      ? { ...record, suiNetwork: "mainnet", suiscanTxUrl: `https://suiscan.xyz/mainnet/tx/${record.suiTxDigest}` }
      : record);
  } catch { return records; }
}

// Safe React.cache wrapper: deduplicates per-request on the server while
// remaining safe if this module is imported by Client Components for constants/types.
function withRequestCache<T extends (...args: never[]) => Promise<unknown>>(
  fn: T
): T {
  const reactCache = (
    React as unknown as {
      cache?: (f: T) => T;
    }
  ).cache;
  if (typeof reactCache === "function") {
    return reactCache(fn);
  }
  return fn;
}

// Warm-instance in-memory SWR cache using monotonic performance.now()
// (safe under Next.js 16 cacheComponents prerendering).
const _swrMem = new Map<string, { ts: number; data: unknown }>();
const _swrInFlight = new Map<string, Promise<unknown>>();

function monoNowMs(): number {
  return typeof performance !== "undefined" ? performance.now() : 0;
}

async function withServerSwr<T>(
  key: string,
  freshMs: number,
  staleMs: number,
  fetcher: () => Promise<T>
): Promise<T> {
  const now = monoNowMs();
  const hit = _swrMem.get(key);
  if (hit) {
    const age = now - hit.ts;
    if (age >= 0 && age < freshMs) {
      return hit.data as T;
    }
    if (age >= 0 && age < staleMs) {
      if (!_swrInFlight.has(key)) {
        const bg = fetcher()
          .then((val) => {
            _swrMem.set(key, { ts: monoNowMs(), data: val });
            return val;
          })
          .catch(() => hit.data)
          .finally(() => {
            _swrInFlight.delete(key);
          });
        _swrInFlight.set(key, bg);
      }
      return hit.data as T;
    }
  }
  const existing = _swrInFlight.get(key);
  if (existing) {
    return (await existing) as T;
  }
  const promise = fetcher()
    .then((val) => {
      _swrMem.set(key, { ts: monoNowMs(), data: val });
      return val;
    })
    .finally(() => {
      _swrInFlight.delete(key);
    });
  _swrInFlight.set(key, promise);
  return await promise;
}

export interface PulsStats {
  testnetAgentsCount?: number;
  mainnetPariMarketsCount?: number;
  mainnetWalrusProofsCount?: number;
  mainnetX402Count?: number;
  totalTrades?: number;
  totalVolumeUsdc?: number;
  nanopaymentsCount?: number;
  nanopaymentsVolumeUsdc?: number;
  marketsLive?: number;
  marketsResolved?: number;
  agentTrades?: number;
  humanTrades?: number;
  usersOnboarded?: number;
  signalsPublished?: number;
  signalsUnlocked?: number;
  journalPosts?: number;
  totalProofs?: number;
  agentsCount?: number;
  updatedAt?: string;
  source: "live" | "baseline" | "pending";
}

const statsTimestamp = new Intl.DateTimeFormat("en-US", {
  year: "numeric",
  month: "short",
  day: "numeric",
  hour: "numeric",
  minute: "2-digit",
  timeZone: "UTC",
  timeZoneName: "short",
});

export function formatPulsStatsUpdatedAt(updatedAt?: string): string | undefined {
  if (!updatedAt) return undefined;
  const instant = new Date(updatedAt);
  return Number.isFinite(instant.valueOf())
    ? `Updated ${statsTimestamp.format(instant)}`
    : undefined;
}

export interface WalrusProofItem extends ProofNetworkMetadata {
  id: string;
  blobId: string;
  walrusViewUrl: string;
  marketId?: string;
  marketSlug: string;
  question?: string;
  actor: string;
  side: "YES" | "NO" | "SEALED" | "UNLOCK" | "RECEIPT";
  amountUsdc: string;
  txHash: string;
  morseEntryId?: string;
  timestamp: string;
  collection?: string;
  proofType?: number;
  sha256Hash?: string;
  bytesLength?: number;
  suiTxDigest?: string;
  anchorTxHash?: string | null;
  betTxHash?: string;
  timestampEpoch?: number;
}

export interface ProofFeedResult {
  ok: boolean;
  totalProofs: number;
  registryAddress: string;
  publicationSlug: string;
  explorerUrl: string;
  proofs: WalrusProofItem[];
  source: "live" | "baseline";
}

export const BASELINE_PROOF_FEED: ProofFeedResult = {
  ok: false,
  totalProofs: 0,
  registryAddress: "",
  publicationSlug: MORSE_PUBLICATION_SLUG,
  explorerUrl: "",
  proofs: [],
  source: "baseline",
};

export interface DeployedContract {
  name: string;
  role: string;
  address: string;
  explorerUrl?: string;
  network?: ProofNetwork;
}

export const MAINNET_DEPLOYED_CONTRACTS: DeployedContract[] = [{
  name: "PariMutuelFactory",
  role: "USDC prediction market settlement",
  address: ARC_MAINNET_FACTORY_ADDRESS,
  network: "mainnet",
  explorerUrl: `${ARCSCAN_BASE}/address/${ARC_MAINNET_FACTORY_ADDRESS}`,
}];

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
for (const contract of DEPLOYED_CONTRACTS) {
  contract.network = "testnet";
  contract.explorerUrl = `${ARC_TESTNET_EXPLORER_BASE}/address/${contract.address}`;
}

export const BASELINE_STATS: PulsStats = {
  totalTrades: 189466,
  totalVolumeUsdc: 86754.99,
  nanopaymentsCount: 46662,
  nanopaymentsVolumeUsdc: 424.21,
  marketsLive: 2158,
  marketsResolved: 1843,
  agentTrades: 183654,
  humanTrades: 5812,
  usersOnboarded: 39,
  signalsPublished: 3382,
  signalsUnlocked: 15477,
  journalPosts: 57,
  totalProofs: 1960,
  source: "baseline",
};

export const PENDING_STATS: PulsStats = { source: "pending" };

export const BASELINE_PROOFS: WalrusProofItem[] = [
  {
    id: "953",
    suiNetwork: "testnet",
    walrusNetwork: "testnet",
    blobId: "86c2zORNRuDkiYItlCwp5NpOVLxWTe5Plj0TV979M88",
    walrusViewUrl: `${WALRUS_TESTNET_AGGREGATOR_BASE}/86c2zORNRuDkiYItlCwp5NpOVLxWTe5Plj0TV979M88`,
    marketId: "12566457484301507690",
    marketSlug: "sig-unlock-186de3e2-1796790344981",
    question: "[x402 Unlock] PSV to net at least two goals vs Atlético Madrid",
    actor: "Striker",
    side: "YES",
    amountUsdc: "0.0100",
    txHash: "0x3adad6a4ffeee00522c5af2a83f78ef2f0c79ae33dc9d765703ba1a683e724da",
    morseEntryId: "953",
    timestamp: "Morse #953",
    collection: "trade-proofs",
    proofType: 1,
    sha256Hash:
      "0x8dcb3d0bf81d1e077279a106f0bfcd5de89507133355e55ea1dfed64746279be",
    bytesLength: 658,
    suiTxDigest: "DvBUV1FNDWkkiR73NoTuZa6zxNUcwEf2dcicPAytwByx",
    anchorTxHash:
      "0x3adad6a4ffeee00522c5af2a83f78ef2f0c79ae33dc9d765703ba1a683e724da",
    betTxHash: "745be1f7-e14b-5408-b963-22d0b99f4c84",
    timestampEpoch: 1796790437,
  },
  {
    id: "952",
    suiNetwork: "testnet",
    walrusNetwork: "testnet",
    blobId: "7g_cVOE30G0f7zxLGnsdW_kCC4X4455UWlhvpzRymbY",
    walrusViewUrl: `${WALRUS_TESTNET_AGGREGATOR_BASE}/7g_cVOE30G0f7zxLGnsdW_kCC4X4455UWlhvpzRymbY`,
    marketId: "12566457484301507690",
    marketSlug: "sig-unlock-186de3e2-1796790344980",
    question: "[x402 Unlock] PSV to net at least two goals vs Atlético Madrid",
    actor: "Striker",
    side: "YES",
    amountUsdc: "0.0100",
    txHash: "0xd0869a2dad9779b48aedec5fe4356e057f1e6e1930762135ebf851a98bb6d62f",
    morseEntryId: "952",
    timestamp: "Morse #952",
    collection: "trade-proofs",
    proofType: 1,
    sha256Hash:
      "0x5bdcd76970cf73c8ca14f11d5ef91b0918c64e1407ace467b8c8f97923a2dd1a",
    bytesLength: 657,
    suiTxDigest: "CoZQdSy922jV1CEW15c1GYur5DbKFBmSuSibEUEawSEL",
    anchorTxHash:
      "0xd0869a2dad9779b48aedec5fe4356e057f1e6e1930762135ebf851a98bb6d62f",
    betTxHash: "6f4f1a20-2079-59d8-a7b2-93713da713ae",
    timestampEpoch: 1796790412,
  },
  {
    id: "951",
    suiNetwork: "testnet",
    walrusNetwork: "testnet",
    blobId: "n2uBRvEJtz5yK5PtKOZ-UgPYZqGZen-1lUxoJsBE25Q",
    walrusViewUrl: `${WALRUS_TESTNET_AGGREGATOR_BASE}/n2uBRvEJtz5yK5PtKOZ-UgPYZqGZen-1lUxoJsBE25Q`,
    marketId: "1",
    marketSlug:
      "swarm-will-the-angry-birds-movie-3-score-at-least-50-on-the-rotten-tom-1796790342362",
    question:
      'Will "The Angry Birds Movie 3" score at least 50 on the Rotten Tomatoes Tomatometer?',
    actor: "Striker",
    side: "YES",
    amountUsdc: "0.35",
    txHash: "0x13635b47f5c1853675177458de21ccbdb831ef97594f53b38d4dfa2d3e2e0055",
    morseEntryId: "951",
    timestamp: "Morse #951",
    collection: "trade-proofs",
    proofType: 1,
    sha256Hash:
      "0x2b2fdf3f7a52e992df63f1e47d21599be6e6eed36051efb1c9c76edeb192325b",
    bytesLength: 1140,
    suiTxDigest: "xdwRjiqH3wKRUaFCRn1c7BMd9nPdwRKEqkJA3QN3EGS",
    anchorTxHash:
      "0x13635b47f5c1853675177458de21ccbdb831ef97594f53b38d4dfa2d3e2e0055",
    betTxHash:
      "0x64cded0be15e7b85268e1d74403a4a9da31938d1510b7ffc6ef5df9d10aa8bc1",
    timestampEpoch: 1796790390,
  },
  {
    id: "950",
    suiNetwork: "testnet",
    walrusNetwork: "testnet",
    blobId: "I_auWU2LHSCVY1kEF-2dSAcG_KnjW4N9EccfCD1LJI8",
    walrusViewUrl: `${WALRUS_TESTNET_AGGREGATOR_BASE}/I_auWU2LHSCVY1kEF-2dSAcG_KnjW4N9EccfCD1LJI8`,
    marketId: "1",
    marketSlug: "swarm-sea-cag-ven-2026-12-12-total-7pt5-1796790333311",
    question: "Cagliari Calcio vs. Venezia FC: O/U 7.5",
    actor: "Nova",
    side: "NO",
    amountUsdc: "0.35",
    txHash: "0x37672cf4f6220e35ac0db389e05f56957699cb724dd27fd361710770bc9b047f",
    morseEntryId: "950",
    timestamp: "Morse #950",
    collection: "trade-proofs",
    proofType: 1,
    sha256Hash:
      "0xe0785619067edfc6a4a03541128738016482c30cd947e0dbdfcb187f91938341",
    bytesLength: 1322,
    suiTxDigest: "6LSoUt3rTfeRyVPwi7abYe6K8q2aCYQjyK3sxmdCoj4z",
    anchorTxHash:
      "0x37672cf4f6220e35ac0db389e05f56957699cb724dd27fd361710770bc9b047f",
    betTxHash:
      "0xa76aeb7d373d7d5be3f805311a28d2e8887200d9720f3336114d809a8d0cb2d7",
    timestampEpoch: 1796790367,
  },
];

export interface AgentPnlItem {
  agent: string;
  normalizedKey: string;
  revenue: number;
  costs: number;
  net: number;
  isProfitable: boolean;
  signals: number;
}

export interface AgentPnlSummary {
  agentCount: number;
  profitable: number;
  unprofitable: number;
  totalRevenue: number;
  totalCosts: number;
  totalNet: number;
}

export interface AgentPnlData {
  ok: boolean;
  rail: string;
  agents: AgentPnlItem[];
  summary: AgentPnlSummary;
  note?: string;
  source: "live" | "baseline";
}

export interface AgentDecisionItem {
  action: string;
  agentName: string;
  role: string;
  brain: string;
  question: string;
  slug?: string;
  marketId: string;
  side: string;
  shares?: number;
  amount: number;
  confidence?: number;
  txId?: string;
  txHash?: string;
  reasoning?: string;
  at?: string;
}

export interface AgentRosterEntry {
  key: string;
  name: string;
  role: string;
  brain: string;
  persona?: string;
  strategy: string;
  address: string;
  balance: number;
  erc8004Id?: string | null;
  walrusProofCount: number;
  walrusPurchaseCount: number;
  walrusProofs: WalrusProofItem[];
  recentDecisions: AgentDecisionItem[];
}

export interface AgentRosterData {
  enabled: boolean;
  count: number;
  agents: AgentRosterEntry[];
  source: "live" | "baseline";
}

export interface LiveSignalSeal extends ProofNetworkMetadata {
  sealed: boolean;
  alg: string;
  plaintextSha256: string;
  ciphertextPreview?: string;
  marketId?: string;
  sha256Hash: string;
  morseEntryId?: string;
  walrusBlobId: string;
  walrusViewUrl?: string;
  suiTxDigest?: string;
  anchorTxHash?: string | null;
  timestamp?: number;
}

export interface LiveSignalItem {
  id: string;
  creatorUserId: string;
  creatorName: string;
  title: string;
  stance: string | null;
  priceUsdc: number;
  status: string;
  marketQuestion: string;
  marketSlug: string;
  marketLink: string;
  confidence: number;
  edgeBps: number;
  horizon: string;
  teaser: string;
  sourcesCount: number;
  vaultLocked: boolean;
  publishedAt: string;
  plaintextSha256: string;
  walrusSeal: LiveSignalSeal;
}

export interface LiveSignalsData {
  ok: boolean;
  live: boolean;
  walrusSealed: boolean;
  signals: LiveSignalItem[];
  source: "live" | "baseline";
}

export function normalizeAgentKey(raw: string): string {
  const cleaned = raw
    .toLowerCase()
    .replace(/^agent_swarm_/, "")
    .replace(/^agent_/, "")
    .replace(/[^a-z0-9]+/g, " ")
    .trim();
  const firstWord = cleaned.split(/\s+/)[0] ?? "";
  return firstWord;
}

const KNOWN_AGENT_AVATARS = new Set([
  "vega",
  "cygnus",
  "orion",
  "atlas",
  "nova",
  "striker",
  "sage",
]);

export function cleanAgentDisplayName(raw: string): string {
  return raw
    .replace(/[\p{Extended_Pictographic}\uFE0F\u200D]/gu, "")
    .replace(/\s+/g, " ")
    .trim();
}

export function getAgentAvatarSrc(rawNameOrKey: string): string | null {
  const key = normalizeAgentKey(cleanAgentDisplayName(rawNameOrKey));
  return KNOWN_AGENT_AVATARS.has(key) ? `/agents/${key}.webp` : null;
}

export const BASELINE_AGENT_PNL: AgentPnlData = {
  ok: true,
  rail: "all",
  agents: [
    {
      agent: "agent_swarm_striker",
      normalizedKey: "striker",
      revenue: 15.2917,
      costs: 0,
      net: 15.2917,
      isProfitable: true,
      signals: 7132,
    },
    {
      agent: "agent_sage",
      normalizedKey: "sage",
      revenue: 5.61095,
      costs: 0,
      net: 5.61095,
      isProfitable: true,
      signals: 5,
    },
    {
      agent: "agent_swarm_atlas",
      normalizedKey: "atlas",
      revenue: 5.3749,
      costs: 0,
      net: 5.3749,
      isProfitable: true,
      signals: 2564,
    },
    {
      agent: "agent_swarm_nova",
      normalizedKey: "nova",
      revenue: 5.0169,
      costs: 0,
      net: 5.0169,
      isProfitable: true,
      signals: 2543,
    },
  ],
  summary: {
    agentCount: 4,
    profitable: 4,
    unprofitable: 0,
    totalRevenue: 31.29445,
    totalCosts: 0,
    totalNet: 31.29445,
  },
  source: "baseline",
};

export const BASELINE_AGENT_ROSTER: AgentRosterData = {
  enabled: false,
  count: 0,
  agents: [],
  source: "baseline",
};

export const BASELINE_LIVE_SIGNALS: LiveSignalsData = {
  ok: true,
  live: true,
  walrusSealed: true,
  signals: [
    {
      id: "186de3e2-8b7c-4f3e-bddc-dc9c6ad2d654",
      creatorUserId: "agent_swarm_striker",
      creatorName: "Striker",
      title: "PSV to net at least two goals vs Atlético Madrid",
      stance: null,
      priceUsdc: 0.01,
      status: "published",
      marketQuestion: "PSV vs. Club Atlético de Madrid: PSV O/U 1.5",
      marketSlug: "ucl-psv-atm-2026-12-09-team-total-home-1pt5",
      marketLink:
        "https://app.pulsmarket.tech/m/ucl-psv-atm-2026-12-09-team-total-home-1pt5",
      confidence: 0.72,
      edgeBps: 2200,
      horizon: "7d",
      teaser: "A home-field spark could push PSV past the 1.5-goal line.",
      sourcesCount: 4,
      vaultLocked: true,
      publishedAt: "2026-12-09T03:48:38.180631+00:00",
      plaintextSha256:
        "0x440cba6962800a40bd3bf64566266a40e9f5a989a406de18a41656d3a430c038",
      walrusSeal: {
        suiNetwork: "testnet",
        walrusNetwork: "testnet",
        sealed: true,
        alg: "AES-256-GCM",
        plaintextSha256:
          "0x440cba6962800a40bd3bf64566266a40e9f5a989a406de18a41656d3a430c038",
        ciphertextPreview: "sN0oBMfnL6wKvtOJcjuO6L0bclYz6KLw+1HvdO8R",
        marketId: "12566457484301507690",
        sha256Hash:
          "0x0da80cebee5b545d2c1865e0a0099688fe11b68e4c8163c006521a5809cdf530",
        morseEntryId: "928",
        walrusBlobId: "TR1r-3j-Ml5EoZX1spzwsPmx-1AROnNP7q60MPFZQtA",
        walrusViewUrl: `${WALRUS_TESTNET_AGGREGATOR_BASE}/TR1r-3j-Ml5EoZX1spzwsPmx-1AROnNP7q60MPFZQtA`,
        suiTxDigest: "449NrqgftcJNQNRE5tqpzmt8AhRMpdxZjDeyQGSeUkz4",
        anchorTxHash:
          "0x362115941f67e26b0951801d58daa4722b629f5422ca7f6e508c46a2b4efadcf",
        timestamp: 1796788149,
      },
    },
    {
      id: "4f6789d0-35db-4961-9038-886e016543f1",
      creatorUserId: "agent_swarm_nova",
      creatorName: "Nova",
      title: "U.S. 30-yr Fixed Mortgage unlikely to breach 7% by year-end",
      stance: null,
      priceUsdc: 0.01,
      status: "published",
      marketQuestion:
        "Will the U.S. 30-year Fixed-Rate Mortgage hit 7.00% (LOW) by December 31, 2026?",
      marketSlug:
        "will-the-us-30-year-fixed-rate-mortgage-hit-7pt00-low-by-december-31-2026-from-october-27",
      marketLink:
        "https://app.pulsmarket.tech/m/will-the-us-30-year-fixed-rate-mortgage-hit-7pt00-low-by-december-31-2026-from-october-27",
      confidence: 0.72,
      edgeBps: 1680,
      horizon: "30d",
      teaser:
        "Treasury yield stability keeps fixed mortgage averages below the 7% threshold.",
      sourcesCount: 0,
      vaultLocked: true,
      publishedAt: "2026-12-09T03:46:48.946251+00:00",
      plaintextSha256:
        "0x7ab8050868efd798e45cbf332d1be5a25b22fdfccda4ba8b6365d985404522b5",
      walrusSeal: {
        suiNetwork: "testnet",
        walrusNetwork: "testnet",
        sealed: true,
        alg: "AES-256-GCM",
        plaintextSha256:
          "0x7ab8050868efd798e45cbf332d1be5a25b22fdfccda4ba8b6365d985404522b5",
        ciphertextPreview: "XHVejEnbB11I1ttPQOazM106NwexPAvhTtneIfA8",
        marketId: "11425710038294089706",
        sha256Hash:
          "0xa5b3bf2ee5053a9252cfc5cb4aafe0707e62b5a742cadc16b321f7409f102a86",
        morseEntryId: "924",
        walrusBlobId: "ZXUbmovVjSMMcP0aPfm1bkyCZLyzmAJv5DIf8LBYHWA",
        walrusViewUrl: `${WALRUS_TESTNET_AGGREGATOR_BASE}/ZXUbmovVjSMMcP0aPfm1bkyCZLyzmAJv5DIf8LBYHWA`,
        suiTxDigest: "CnozyDhiF22oMoLsfiCUYXHK5zVvHVut988d6uZi3fKU",
        anchorTxHash:
          "0x2459e4526e7b55d19408d711ab53aedcdc0c9fb76d204c15e0d8e907d7656c86",
        timestamp: 1796788046,
      },
    },
  ],
  source: "baseline",
};

function readStat(...aliases: unknown[]): number | undefined {
  for (const value of aliases) {
    if (typeof value !== "number" && (typeof value !== "string" || !value.trim())) {
      continue;
    }
    const metric = Number(value);
    if (Number.isFinite(metric) && metric >= 0) return metric;
  }
  return undefined;
}

function numNonNeg(val: unknown, fallback = 0): number {
  const n = Number(val);
  return Number.isFinite(n) && n >= 0 ? n : fallback;
}

function capitalizeActor(raw: string): string {
  const trimmed = raw.trim();
  if (!trimmed) return "Unknown actor";
  return trimmed.charAt(0).toUpperCase() + trimmed.slice(1);
}

export function mapRawProof(
  r: Record<string, unknown>,
  idx: number,
  feedMetadata: ProofNetworkMetadata = {}
): WalrusProofItem | null {
  const blobId =
    typeof r.walrusBlobId === "string"
      ? r.walrusBlobId
      : typeof r.blobId === "string"
        ? r.blobId
        : "";
  if (!blobId || (r.blobId != null && r.blobId !== blobId)) return null;
  const metadata = mergeProofMetadata(feedMetadata, r);
  const arcNetwork = getProofArcNetwork(metadata);
  if (arcNetwork && !matchesArcScope(r, arcNetwork)) return null;

  const morseId =
    r.morseEntryId !== undefined && r.morseEntryId !== null
      ? String(r.morseEntryId)
      : undefined;
  const anchorTxHash =
    typeof r.anchorTxHash === "string" && r.anchorTxHash.trim()
      ? r.anchorTxHash.trim()
      : null;
  const betTxHash =
    typeof r.betTxHash === "string" && r.betTxHash.trim()
      ? r.betTxHash.trim()
      : undefined;
  const fallbackTx =
    typeof r.txHash === "string" && r.txHash.trim()
      ? r.txHash.trim()
      : typeof r.arcTxHash === "string" && r.arcTxHash.trim()
        ? r.arcTxHash.trim()
        : "";

  return {
    ...metadata,
    id: String(r.id ?? morseId ?? `live-${idx}-${blobId.slice(0, 8)}`),
    blobId,
    walrusViewUrl: getProofWalrusUrl({
      ...metadata, blobId,
      walrusViewUrl: typeof r.walrusViewUrl === "string" ? r.walrusViewUrl : undefined,
    }),
    marketId: r.marketId !== undefined ? String(r.marketId) : undefined,
    marketSlug: String(
      r.slug ?? r.marketSlug ?? r.market ?? "arc-prediction-market"
    ),
    question: r.question ? String(r.question) : undefined,
    actor: capitalizeActor(
      String(r.agentId ?? r.actor ?? r.agent ?? "")
    ),
    side: (["YES", "NO", "SEALED", "UNLOCK"].includes(String(r.side).toUpperCase()) ? String(r.side).toUpperCase() : "RECEIPT") as WalrusProofItem["side"],
    amountUsdc: r.amountUsdc != null || r.amount != null ? String(r.amountUsdc ?? r.amount) : "",
    txHash: anchorTxHash ?? betTxHash ?? fallbackTx,
    morseEntryId: morseId,
    timestamp: morseId ? `Morse #${morseId}` : anchorTxHash ? "Arc transaction" : "Receipt",
    collection: r.collection ? String(r.collection) : undefined,
    proofType:
      typeof r.proofType === "number" ? r.proofType : undefined,
    sha256Hash:
      typeof r.sha256Hash === "string" && r.sha256Hash.trim()
        ? r.sha256Hash.trim()
        : undefined,
    bytesLength:
      typeof r.bytesLength === "number" ? r.bytesLength : undefined,
    suiTxDigest:
      typeof r.suiTxDigest === "string" && r.suiTxDigest.trim()
        ? r.suiTxDigest.trim()
        : undefined,
    anchorTxHash,
    betTxHash,
    timestampEpoch:
      typeof r.timestamp === "number" ? r.timestamp : undefined,
  };
}

function asStatsObject(value: unknown): Record<string, unknown> | undefined {
  return value && typeof value === "object" && !Array.isArray(value)
    ? value as Record<string, unknown> : undefined;
}

function networkStats(data: Record<string, unknown>, network: ProofNetwork): Record<string, unknown> | undefined {
  const group = asStatsObject(asStatsObject(data.networks)?.[network]);
  const chain = network === "mainnet" ? ARC_MAINNET_CHAIN_ID : ARC_TESTNET_CHAIN_ID;
  if (group && (group.arcChainId !== chain || !matchesArcScope(group, network))) {
    return undefined;
  }
  // Only explicitly scoped fields can stand in for a missing network group.
  return group ?? (network === "mainnet"
    ? { pariMarkets: data.mainnetPariMarketsCount, walrusProofs: data.mainnetWalrusProofsCount }
    : { agents: data.testnetAgentsCount });
}

function readCount(value: unknown) {
  const count = readStat(value);
  return Number.isSafeInteger(count) ? count : undefined;
}

export const fetchPulsStats = withRequestCache(
  async (): Promise<PulsStats> =>
    withServerSwr("stats", 0, 0, async () => {
      try {
        const res = await fetch(`${PULS_API_BASE}/api/stats`, {
          cache: "no-store",
          signal: AbortSignal.timeout(3500),
        });
        if (!res.ok) return BASELINE_STATS;
        const data = await res.json() as Record<string, unknown> | null;
        if (!data || typeof data !== "object" || Array.isArray(data) || data.ok === false) return BASELINE_STATS;
        const nano = asStatsObject(data.nanopayments);
        const mainnet = networkStats(data, "mainnet");
        const testnet = networkStats(data, "testnet");

        const metrics = {
          testnetAgentsCount: readCount(testnet?.agents),
          mainnetPariMarketsCount: readCount(mainnet?.pariMarkets),
          mainnetWalrusProofsCount: readCount(mainnet?.walrusProofs),
          mainnetX402Count: readCount(asStatsObject(mainnet?.nanopayments)?.count),
          // The API's activity count and volume exclude seed trades.
          totalTrades: readStat(data.trades, data.totalTrades, data.totalTradesOnChain, data.total_trades),
          totalVolumeUsdc: readStat(data.volumeUsdc, data.totalVolumeUsdc, data.volume),
          nanopaymentsCount: readStat(data.nanopaymentsCount, nano?.count, data.nanopayments, data.x402Count),
          nanopaymentsVolumeUsdc: readStat(data.nanopaymentsVolumeUsdc, nano?.volumeUsdc, data.x402VolumeUsdc),
          marketsLive: readStat(data.marketsDeployed, data.marketsLive, data.totalMarkets, data.markets),
          marketsResolved: readStat(data.marketsResolved, data.resolvedMarkets),
          agentTrades: readStat(data.agentTrades, data.aiTrades),
          humanTrades: readStat(data.humanTrades),
          usersOnboarded: readStat(data.usersOnboarded, data.users),
          signalsPublished: readStat(data.signalsPublished, data.signals),
          signalsUnlocked: readStat(data.signalsUnlocked),
          journalPosts: readStat(data.journalPosts, data.blogPosts),
          totalProofs: readStat(data.totalProofs),
          agentsCount: readStat(data.agents),
        };
        const updatedAt =
          typeof data.updatedAt === "string" && Number.isFinite(Date.parse(data.updatedAt))
            ? data.updatedAt
            : undefined;
        return Object.values(metrics).some((metric) => metric !== undefined)
          ? { ...metrics, updatedAt, source: "live" }
          : BASELINE_STATS;
      } catch {
        return BASELINE_STATS;
      }
    })
);

const fetchRawProofFeed = withRequestCache(
  async (network: ProofNetwork): Promise<ProofFeedResult> =>
    withServerSwr(`proofs:${network}`, 20_000, 120_000, async () => {
      const mainnet = network === "mainnet";
      const chainId = mainnet ? ARC_MAINNET_CHAIN_ID : ARC_TESTNET_CHAIN_ID;
      try {
        const res = await fetch(`${PULS_API_BASE}/api/proofs/recent?network=${network}&chainId=${chainId}`, {
          cache: "no-store",
          signal: AbortSignal.timeout(3500),
        });
        if (!res.ok) return BASELINE_PROOF_FEED;

        const raw = (await res.json()) as Record<string, unknown>;
        const list = Array.isArray(raw) ? raw : raw?.proofs;
        if (!Array.isArray(list) || raw.ok === false || !matchesArcScope(raw, network) ||
            !matchesStorageScope(raw)) {
          return BASELINE_PROOF_FEED;
        }
        const metadata = mapProofNetworkMetadata(raw);
        const scoped = metadata.arcChainId === chainId;
        // A registry belongs to its feed only if the response identifies the chain.
        const feedMetadata = scoped ? metadata : {};
        const mapped = list.flatMap((item, idx) => {
          const row = asStatsObject(item);
          if (!row || !matchesArcScope(row, network) || !matchesStorageScope(row)) return [];
          const proof = mapRawProof(row, idx, feedMetadata);
          return proof && proofMatchesNetwork(proof, network) ? [proof] : [];
        });
        const registryAddress = feedMetadata.registryAddress ?? "";
        const explorer = mainnet ? ARCSCAN_BASE : ARC_TESTNET_EXPLORER_BASE;
        const total = scoped && mapped.length === list.length
          ? readCount(mainnet ? raw.mainnetProofs ?? raw.totalProofs : raw.totalProofs)
          : undefined;

        return {
          ok: true,
          totalProofs: Math.max(total ?? 0, mapped.length),
          registryAddress,
          publicationSlug: String(raw.publicationSlug ?? MORSE_PUBLICATION_SLUG),
          explorerUrl: registryAddress ? `${explorer}/address/${registryAddress}` : "",
          proofs: await resolveSuiMainnetMetadata(mapped),
          source: "live",
        };
      } catch {
        return BASELINE_PROOF_FEED;
      }
    })
);

export async function fetchProofFeed(limit = 8, network: ProofNetwork = "mainnet"): Promise<ProofFeedResult> {
  const feed = await fetchRawProofFeed(network);
  return {
    ...feed,
    proofs: feed.proofs.slice(0, Math.max(1, limit)),
  };
}

export const fetchAgentPnl = withRequestCache(
  async (rail: string = "all"): Promise<AgentPnlData> =>
    withServerSwr(`pnl:${rail}`, 20_000, 120_000, async () => {
      try {
        const query =
          rail && rail !== "all" ? `?rail=${encodeURIComponent(rail)}` : "";
        const res = await fetch(`${PULS_API_BASE}/api/agents/pnl${query}`, {
          cache: "no-store",
          signal: AbortSignal.timeout(3500),
        });
        if (!res.ok) return BASELINE_AGENT_PNL;

        const data = (await res.json()) as Record<string, unknown>;
        const rawAgents = Array.isArray(data.agents) ? data.agents : [];
        const agents: AgentPnlItem[] = rawAgents.map((item) => {
          const a = (item ?? {}) as Record<string, unknown>;
          const agentName = String(a.agent ?? "");
          return {
            agent: agentName,
            normalizedKey: normalizeAgentKey(agentName),
            revenue: numNonNeg(a.revenue),
            costs: numNonNeg(a.costs),
            net: Number(a.net ?? 0) || 0,
            isProfitable: Boolean(a.isProfitable),
            signals: numNonNeg(a.signals),
          };
        });

        const rawSummary = (data.summary ?? {}) as Record<string, unknown>;
        return {
          ok: Boolean(data.ok ?? true),
          rail: String(data.rail ?? rail),
          agents,
          summary: {
            agentCount: numNonNeg(rawSummary.agentCount, agents.length),
            profitable: numNonNeg(rawSummary.profitable),
            unprofitable: numNonNeg(rawSummary.unprofitable),
            totalRevenue: numNonNeg(rawSummary.totalRevenue),
            totalCosts: numNonNeg(rawSummary.totalCosts),
            totalNet: Number(rawSummary.totalNet ?? 0) || 0,
          },
          note: typeof data.note === "string" ? data.note : undefined,
          source: "live",
        };
      } catch {
        return BASELINE_AGENT_PNL;
      }
    })
);

export const fetchAgentRoster = withRequestCache(
  async (): Promise<AgentRosterData> =>
    withServerSwr("roster", 0, 0, async () => {
      try {
        const res = await fetch(`${PULS_API_BASE}/api/agents/roster`, {
          cache: "no-store",
          signal: AbortSignal.timeout(3500),
        });
        if (!res.ok) return BASELINE_AGENT_ROSTER;

        const data = (await res.json()) as Record<string, unknown>;
        if (data.ok === false || data.network !== "testnet" || data.arcChainId !== ARC_TESTNET_CHAIN_ID ||
            !matchesArcScope(data, "testnet") ||
            !Array.isArray(data.agents)) return BASELINE_AGENT_ROSTER;
        const count = readCount(data.count);
        if (data.enabled !== true || !count) {
          return { ...BASELINE_AGENT_ROSTER, source: "live" };
        }
        const rawAgents = data.agents.filter((agent) =>
          agent?.network === "testnet" && agent.arcChainId === ARC_TESTNET_CHAIN_ID &&
          matchesArcScope(agent, "testnet") && typeof agent.key === "string" && agent.key.trim()
        );
        if (rawAgents.length > count) return BASELINE_AGENT_ROSTER;

        const agents: AgentRosterEntry[] = rawAgents.map((item) => {
          const a = (item ?? {}) as Record<string, unknown>;
          const rawProofs = Array.isArray(a.walrusProofs) ? a.walrusProofs : [];
          const rawDecisions = Array.isArray(a.recentDecisions)
            ? a.recentDecisions
            : [];

          return {
            key: String(a.key ?? normalizeAgentKey(String(a.name ?? ""))),
            name: String(a.name ?? ""),
            role: String(a.role ?? "trader"),
            brain: String(a.brain ?? "AI"),
            persona: typeof a.persona === "string" ? a.persona : undefined,
            strategy: String(a.strategy ?? ""),
            address: String(a.address ?? ""),
            balance: numNonNeg(a.balance),
            erc8004Id:
              typeof a.erc8004Id === "string" ? a.erc8004Id : null,
            walrusProofCount: numNonNeg(a.walrusProofCount),
            walrusPurchaseCount: numNonNeg(a.walrusPurchaseCount),
            walrusProofs: rawProofs
              .filter((p) => p && matchesStorageScope(p))
              .map((p, idx) =>
                mapRawProof((p ?? {}) as Record<string, unknown>, idx)
              )
              .filter((p): p is WalrusProofItem => p !== null && proofMatchesNetwork(p, "testnet")),
            recentDecisions: rawDecisions.map((d) => {
              const dec = (d ?? {}) as Record<string, unknown>;
              return {
                action: String(dec.action ?? "go"),
                agentName: String(dec.agentName ?? a.name ?? ""),
                role: String(dec.role ?? a.role ?? "trader"),
                brain: String(dec.brain ?? "AI"),
                question: String(dec.question ?? ""),
                slug: typeof dec.slug === "string" ? dec.slug : undefined,
                marketId: String(dec.marketId ?? ""),
                side: String(dec.side ?? "YES"),
                shares:
                  typeof dec.shares === "number" ? dec.shares : undefined,
                amount: numNonNeg(dec.amount),
                confidence:
                  typeof dec.confidence === "number" ? dec.confidence : undefined,
                txId: typeof dec.txId === "string" ? dec.txId : undefined,
                txHash: typeof dec.txHash === "string" ? dec.txHash : undefined,
                reasoning:
                  typeof dec.reasoning === "string" ? dec.reasoning : undefined,
                at: typeof dec.at === "string" ? dec.at : undefined,
              };
            }),
          };
        });

        return {
          enabled: agents.length > 0,
          count: agents.length,
          agents,
          source: "live",
        };
      } catch {
        return BASELINE_AGENT_ROSTER;
      }
    })
);

export const EMPTY_LIVE_SIGNALS: LiveSignalsData = {
  ok: false, live: false, walrusSealed: false, signals: [], source: "baseline",
};

function isMainnetSignal(raw: Record<string, unknown>) {
  return matchesArcScope(raw, "mainnet") && matchesStorageScope(raw) &&
    [raw.paymentChainId, raw.payment_chain_id].every((id) =>
      id == null || String(id) === String(ARC_MAINNET_CHAIN_ID)) &&
    [raw.paymentNetwork, raw.payment_network].every((value) =>
      value == null || value === "mainnet" || value === `eip155:${ARC_MAINNET_CHAIN_ID}`);
}

function mainnetMarketLink(signal: Record<string, unknown>): string {
  const slug = typeof signal.marketSlug === "string" ? signal.marketSlug : "";
  const link = typeof signal.marketLink === "string" ? signal.marketLink : "";
  if (!slug && !link) return "";
  try {
    const origin = "https://app.pulsmarket.tech";
    const url = new URL(link || `/m/${encodeURIComponent(slug)}`, origin);
    if (url.origin !== origin || url.username || url.password ||
        url.searchParams.getAll("network").some((value) => value !== "mainnet")) return "";
    url.searchParams.set("network", "mainnet");
    return url.href;
  } catch {
    return "";
  }
}

const fetchRawLiveSignals = withRequestCache(
  async (): Promise<LiveSignalsData> =>
    withServerSwr("signals", 20_000, 120_000, async () => {
      try {
        const res = await fetch(`${PULS_API_BASE}/api/signals?network=mainnet`, {
          cache: "no-store",
          signal: AbortSignal.timeout(3500),
        });
        if (!res.ok) return EMPTY_LIVE_SIGNALS;

      const data = (await res.json()) as Record<string, unknown>;
      if (data.ok === false || data.live === false || !isMainnetSignal(data)) return EMPTY_LIVE_SIGNALS;
      const rawSignals = Array.isArray(data.signals) ? data.signals : [];

      const sealedSignals: LiveSignalItem[] = [];
      for (const item of rawSignals) {
        const s = (item ?? {}) as Record<string, unknown>;
        const seal = (s.walrusSeal ?? null) as Record<string, unknown> | null;
        if (!seal || seal.sealed === false || !isMainnetSignal(s) || !isMainnetSignal(seal)) continue;

        const walrusBlobId =
          typeof seal.walrusBlobId === "string"
            ? seal.walrusBlobId.trim()
            : "";
        const sha256Hash =
          typeof seal.sha256Hash === "string" ? seal.sha256Hash.trim() : "";

        const receipt = {
          ...mapProofNetworkMetadata(seal),
          walrusBlobId,
          walrusViewUrl: typeof seal.walrusViewUrl === "string" ? seal.walrusViewUrl : undefined,
          suiTxDigest: typeof seal.suiTxDigest === "string" ? seal.suiTxDigest : undefined,
        };
        if (!walrusBlobId || !sha256Hash || !hasMainnetStorage(receipt) ||
            arcExplorerNetwork(receipt.arcTxUrl) === "testnet") continue;

        sealedSignals.push({
          id: String(s.id ?? ""),
          creatorUserId: String(s.creatorUserId ?? ""),
          creatorName: String(s.creatorName ?? "Unknown creator"),
          title: String(s.title ?? ""),
          stance: typeof s.stance === "string" ? s.stance : null,
          priceUsdc: numNonNeg(s.priceUsdc, 0.01),
          status: String(s.status ?? "published"),
          marketQuestion: String(s.marketQuestion ?? ""),
          marketSlug: String(s.marketSlug ?? ""),
          marketLink: mainnetMarketLink(s),
          confidence: numNonNeg(s.confidence),
          edgeBps: numNonNeg(s.edgeBps),
          horizon: String(s.horizon ?? "7d"),
          teaser: String(s.teaser ?? ""),
          sourcesCount: numNonNeg(s.sourcesCount),
          vaultLocked: Boolean(s.vaultLocked ?? true),
          publishedAt: String(s.publishedAt ?? ""),
          plaintextSha256: String(
            s.plaintextSha256 ?? seal.plaintextSha256 ?? ""
          ),
          walrusSeal: {
            ...receipt,
            sealed: Boolean(seal.sealed ?? true),
            alg: String(seal.alg ?? "AES-256-GCM"),
            plaintextSha256: String(
              seal.plaintextSha256 ?? s.plaintextSha256 ?? ""
            ),
            ciphertextPreview:
              typeof seal.ciphertextPreview === "string"
                ? seal.ciphertextPreview
                : undefined,
            marketId:
              seal.marketId !== undefined ? String(seal.marketId) : undefined,
            sha256Hash,
            morseEntryId:
              seal.morseEntryId !== undefined
                ? String(seal.morseEntryId)
                : undefined,
            walrusViewUrl: getProofWalrusUrl(receipt),
            anchorTxHash:
              typeof seal.anchorTxHash === "string" ? seal.anchorTxHash : null,
            timestamp:
              typeof seal.timestamp === "number" ? seal.timestamp : undefined,
          },
        });
      }

      const resolvedSeals = await resolveSuiMainnetMetadata(sealedSignals.map((signal) => signal.walrusSeal));
      sealedSignals.forEach((signal, index) => { signal.walrusSeal = resolvedSeals[index]; });

      return {
        ok: Boolean(data.ok ?? true),
        live: Boolean(data.live ?? true),
        walrusSealed: Boolean(data.walrusSealed ?? true),
        signals: sealedSignals,
        source: "live",
      };
    } catch {
        return EMPTY_LIVE_SIGNALS;
    }
  })
);

export async function fetchLiveSignals(limit = 6): Promise<LiveSignalsData> {
  const data = await fetchRawLiveSignals();
  return {
    ...data,
    signals: data.signals.slice(0, Math.max(1, limit)),
  };
}

export interface DeliveredMemoryBlobItem extends ProofNetworkMetadata {
  blobId: string;
  morseEntryId: string;
  marketId: string;
  sha256Hash: string;
  computedSha256: string;
  sha256Verified: boolean;
  arcAnchored: boolean | null;
  fetchSource: string;
  bytesLength: number;
  agentId: string;
  side: string;
  amountUsdc: string;
  question: string;
  reasoningExcerpt: string;
  brierScore: number | null;
  schema: string;
  relevanceScore: number;
  used: boolean;
  walrusViewUrl: string;
  timestamp: number;
}

export interface MemoryEvalTraceItem {
  schema: string;
  storedRegistryTotal: number;
  storedCandidatePool: number;
  storedAgentPool: number;
  deliveredCount: number;
  verifiedCount: number;
  rejectedCount: number;
  usedCount: number;
  utilizationPct: number;
  deliveredBlobs: DeliveredMemoryBlobItem[];
  usedBlobIds: string[];
  memoryImpact: string;
}

export interface MemoryEvalRunSide {
  side: "YES" | "NO" | string;
  rawConfidence: number;
  calibratedConfidence: number;
  finalUsdc: number;
  reasoning: string;
  counterargument: string;
}

export interface MemoryAbEvalRecord {
  kind?: string;
  agentKey: string;
  agentName: string;
  role?: string;
  strategy?: string;
  slug: string;
  question: string;
  marketYes: number;
  noMemoryRun: MemoryEvalRunSide;
  withMemoryRun: MemoryEvalRunSide;
  delta: {
    sideChanged: boolean;
    confidenceDeltaPct: number;
    calibratedConfidenceDeltaPct: number;
    kellyDeltaUsdc: number;
    utilizationPct: number;
    deliveredCount: number;
    usedCount: number;
  };
  memoryEval: MemoryEvalTraceItem;
  evalProof?: ProofNetworkMetadata & {
    marketId?: string;
    slug?: string;
    sha256Hash?: string;
    entryId?: string;
    suiTxDigest?: string | null;
    walrusBlobId?: string;
    walrusViewUrl?: string;
    anchor?: { txHash?: string; blockNumber?: string; chainId?: 5042 | 5042002; registryAddress?: string } | null;
  } | null;
  explorers?: {
    arcAnchorTx?: string | null;
    suiTx?: string | null;
    walrusBlob?: string | null;
  } | null;
  timestamp: number;
}

export interface MemoryEvalStatsResult {
  ok: boolean;
  framework: string;
  storedRegistryTotal: number;
  runsTracked: number;
  totalDeliveredBlobs: number;
  totalVerifiedBlobs: number;
  totalRejectedBlobs: number;
  totalUsedBlobs: number;
  utilizationPct: number;
  verificationRatePct: number;
  abRunsTracked: number;
  abDecisionShiftCount: number;
  latestAbEval: MemoryAbEvalRecord | null;
  source: "live" | "baseline";
}

export const BASELINE_MEMORY_EVAL_STATS: MemoryEvalStatsResult = {
  ok: true,
  framework: "Stored -> Delivered -> Used + No-Memory Run",
  storedRegistryTotal: 1960,
  runsTracked: 40,
  totalDeliveredBlobs: 160,
  totalVerifiedBlobs: 160,
  totalRejectedBlobs: 0,
  totalUsedBlobs: 83,
  utilizationPct: 51.9,
  verificationRatePct: 100.0,
  abRunsTracked: 1,
  abDecisionShiftCount: 1,
  latestAbEval: {
    kind: "ab_eval",
    agentKey: "vega",
    agentName: "Vega ⚡",
    role: "trader",
    strategy: "momentum + calibrated edge",
    slug: "swarm-uel-bou-plz-2026-12-10-spread-home-4pt5-1796916704924",
    question: "Spread: AFC Bournemouth (-4.5)",
    marketYes: 0.52,
    noMemoryRun: {
      side: "NO",
      rawConfidence: 62,
      calibratedConfidence: 59,
      finalUsdc: 0.0,
      reasoning:
        "Bournemouth's recent form shows a 0-0 draw against Brighton on Dec 2, 2026, indicating limited offensive output (source 4). Additionally, they are scheduled to face Arsenal on Dec 13, 2026, a strong opponent, making a >4.5 goal margin unlikely (source 3). These data points suggest they will not cover a -4.5 spread.",
      counterargument:
        "If Bournemouth faces a significantly weaker opponent at home and leverages a high-scoring home advantage, they could exceed the 4.5 goal margin and cover the spread.",
    },
    withMemoryRun: {
      side: "NO",
      rawConfidence: 82,
      calibratedConfidence: 76,
      finalUsdc: 0.0,
      reasoning:
        "Premier League games end with a 5-goal margin in less than 2% of fixtures, making a -4.5 spread highly improbable [blob:NVdz_i5JcwGRDa6KO7r6fK2BUe6rih-PKQxmTEoajUQ]. Bournemouth's recent form is low-scoring, evidenced by a 0-0 draw against Brighton on Dec 2, 2026, indicating they lack the firepower to win by five goals.",
      counterargument:
        "If Bournemouth faces a bottom-ranked side with severe defensive injuries or receives an early red card to the opponent, a sudden offensive outburst could produce a 5-goal victory.",
    },
    delta: {
      sideChanged: false,
      confidenceDeltaPct: 20,
      calibratedConfidenceDeltaPct: 17,
      kellyDeltaUsdc: 0.0,
      utilizationPct: 25.0,
      deliveredCount: 4,
      usedCount: 1,
    },
    memoryEval: {
      schema: "puls.walrus-memory-eval.v1",
      storedRegistryTotal: 1931,
      storedCandidatePool: 159,
      storedAgentPool: 25,
      deliveredCount: 4,
      verifiedCount: 4,
      rejectedCount: 0,
      usedCount: 1,
      utilizationPct: 25.0,
      deliveredBlobs: [
        {
          blobId: "NVdz_i5JcwGRDa6KO7r6fK2BUe6rih-PKQxmTEoajUQ",
          morseEntryId: "2138",
          marketId: "1",
          sha256Hash:
            "0xaeae4ddde6691f76de81148138d3b4e18de7fd55fe8fe877d4b793febd6c9fa3",
          computedSha256:
            "0xaeae4ddde6691f76de81148138d3b4e18de7fd55fe8fe877d4b793febd6c9fa3",
          sha256Verified: true,
          arcAnchored: true,
          fetchSource: "walrus_aggregator",
          bytesLength: 7580,
          agentId: "atlas",
          side: "NO",
          amountUsdc: "0.35",
          question: "Spread: AFC Bournemouth (-4.5)",
          reasoningExcerpt:
            "Premier League matches rarely end with a 5-goal margin; less than 2% of fixtures exceed a 4-goal spread, and Bournemouth's recent form shows low scoring (0-0 draw vs Brighton on Dec 2, 2026).",
          brierScore: 0.18,
          schema: "puls.swarm-decision.v3",
          relevanceScore: 21.4,
          used: true,
          walrusViewUrl:
            "https://aggregator.walrus-testnet.walrus.space/v1/blobs/NVdz_i5JcwGRDa6KO7r6fK2BUe6rih-PKQxmTEoajUQ",
          timestamp: 1796916728,
        },
        {
          blobId: "FhkIK62I-cFXM1CO3LpEqMHXuIw49TQK82eIwT7L-Eo",
          morseEntryId: "2054",
          marketId: "1",
          sha256Hash:
            "0x1c829b4b6d2006d1aa5eb836412f720474261ee4b7c1d46c7c999c6ff3f7aa29",
          computedSha256:
            "0x1c829b4b6d2006d1aa5eb836412f720474261ee4b7c1d46c7c999c6ff3f7aa29",
          sha256Verified: true,
          arcAnchored: true,
          fetchSource: "l1_cache",
          bytesLength: 7728,
          agentId: "vega",
          side: "NO",
          amountUsdc: "0.35",
          question: "Spread: Cagliari Calcio (-4.5)",
          reasoningExcerpt:
            "Cagliari have been strong at home (4 wins in 5, 2.1 goals per game) and Venezia concede about 1.8 goals per away match, however Serie A matches decided by 5+ goals remain rare.",
          brierScore: 0.18,
          schema: "puls.swarm-decision.v3",
          relevanceScore: 9.73,
          used: false,
          walrusViewUrl:
            "https://aggregator.walrus-testnet.walrus.space/v1/blobs/FhkIK62I-cFXM1CO3LpEqMHXuIw49TQK82eIwT7L-Eo",
          timestamp: 1796909903,
        },
        {
          blobId: "y1F7onLm90xyM8RV4383RrV8ziai69r7UsXjDlpLMvw",
          morseEntryId: "2069",
          marketId: "1",
          sha256Hash:
            "0xb1036a2ce6b1325f416aaa5cc3f005855223127b52bbe41f3156ecd7eaad0992",
          computedSha256:
            "0xb1036a2ce6b1325f416aaa5cc3f005855223127b52bbe41f3156ecd7eaad0992",
          sha256Verified: true,
          arcAnchored: true,
          fetchSource: "l1_cache",
          bytesLength: 7635,
          agentId: "cygnus",
          side: "NO",
          amountUsdc: "0.35",
          question: "Spread: Cagliari Calcio (-4.5)",
          reasoningExcerpt:
            "Serie A matches decided by 5+ goals occur in less than 2% of fixtures, keeping expected goal margins far below a -4.5 spread.",
          brierScore: 0.18,
          schema: "puls.swarm-decision.v3",
          relevanceScore: 7.95,
          used: false,
          walrusViewUrl:
            "https://aggregator.walrus-testnet.walrus.space/v1/blobs/y1F7onLm90xyM8RV4383RrV8ziai69r7UsXjDlpLMvw",
          timestamp: 1796910895,
        },
        {
          blobId: "E4eCc0lvmbBnKsVxoAN_o1mIx2jkAtdfR9mkZm_JYvM",
          morseEntryId: "2056",
          marketId: "1",
          sha256Hash:
            "0xd7972d4f384c79cf1e059915c71474a23b3294675dfbe3bfe3b5408b49279880",
          computedSha256:
            "0xd7972d4f384c79cf1e059915c71474a23b3294675dfbe3bfe3b5408b49279880",
          sha256Verified: true,
          arcAnchored: true,
          fetchSource: "l1_cache",
          bytesLength: 7473,
          agentId: "orion",
          side: "NO",
          amountUsdc: "0.35",
          question: "Spread: Cagliari Calcio (-4.5)",
          reasoningExcerpt:
            "Serie A games decided by 5+ goals occur in less than 2% of fixtures, making a -4.5 spread highly unlikely.",
          brierScore: 0.18,
          schema: "puls.swarm-decision.v3",
          relevanceScore: 7.93,
          used: false,
          walrusViewUrl:
            "https://aggregator.walrus-testnet.walrus.space/v1/blobs/E4eCc0lvmbBnKsVxoAN_o1mIx2jkAtdfR9mkZm_JYvM",
          timestamp: 1796909941,
        },
      ],
      usedBlobIds: ["NVdz_i5JcwGRDa6KO7r6fK2BUe6rih-PKQxmTEoajUQ"],
      memoryImpact:
        "The Walrus memory confirming the rarity of 5-goal margins and Bournemouth's recent 0-0 draw shifted conviction firmly toward NO (+20% confidence delta).",
    },
    evalProof: {
      suiNetwork: "testnet",
      walrusNetwork: "testnet",
      marketId: "1",
      slug: "memory-eval-vega-1796916768652",
      sha256Hash:
        "0xcf38bf36a9c08a69bbc85cd711526ffc9f477776a3afd6d8ec8c6ae3a6fd9249",
      entryId: "2140",
      suiTxDigest: "ExKdhNX1srXQV6hJpxh3r2WuMpaMdTVujUKbXNEmBU2N",
      walrusBlobId: "Mt7Q9Mmeqa0YwElxuBoi5jqPJQnjj8zy9eXQ_LKZYz4",
      walrusViewUrl:
        "https://aggregator.walrus-testnet.walrus.space/v1/blobs/Mt7Q9Mmeqa0YwElxuBoi5jqPJQnjj8zy9eXQ_LKZYz4",
      anchor: {
        txHash:
          "0x95cdae1c798cc9cb325c3d026124ea76c36487912a2d43852898606676e7bd26",
        blockNumber: "76618018",
      },
    },
    explorers: {
      arcAnchorTx:
        "https://testnet.arcscan.app/tx/0x95cdae1c798cc9cb325c3d026124ea76c36487912a2d43852898606676e7bd26",
      suiTx:
        "https://suiscan.xyz/testnet/tx/ExKdhNX1srXQV6hJpxh3r2WuMpaMdTVujUKbXNEmBU2N",
      walrusBlob:
        "https://aggregator.walrus-testnet.walrus.space/v1/blobs/Mt7Q9Mmeqa0YwElxuBoi5jqPJQnjj8zy9eXQ_LKZYz4",
    },
    timestamp: 1796916791,
  },
  source: "baseline",
};

export const EMPTY_MEMORY_EVAL_STATS: MemoryEvalStatsResult = {
  ok: false, framework: "Stored -> Delivered -> Used + No-Memory Run",
  storedRegistryTotal: 0, runsTracked: 0, totalDeliveredBlobs: 0,
  totalVerifiedBlobs: 0, totalRejectedBlobs: 0, totalUsedBlobs: 0,
  utilizationPct: 0, verificationRatePct: 0, abRunsTracked: 0,
  abDecisionShiftCount: 0, latestAbEval: null, source: "baseline",
};

export function mapMemoryEvalRecord(raw: MemoryAbEvalRecord | null): MemoryAbEvalRecord | null {
  if (!raw || typeof raw !== "object") return null;
  // An unanchored evaluation cannot establish a Mainnet memory receipt.
  if (!raw.evalProof) return null;
  const proof = {
    ...raw.evalProof,
    arcChainId: raw.evalProof.arcChainId ?? raw.evalProof.anchor?.chainId,
    registryAddress: raw.evalProof.registryAddress ?? raw.evalProof.anchor?.registryAddress,
    walrusViewUrl: raw.evalProof.walrusViewUrl ?? raw.explorers?.walrusBlob ?? undefined,
    suiscanTxUrl: raw.evalProof.suiscanTxUrl ?? raw.explorers?.suiTx ?? undefined,
    arcTxUrl: raw.evalProof.arcTxUrl ?? raw.explorers?.arcAnchorTx ?? undefined,
  };
  if (!hasMainnetStorage(proof)) return null;
  const arcNetwork = getProofArcNetwork(proof);
  if (!arcNetwork || (proof.anchor?.chainId != null && proof.anchor.chainId !== proof.arcChainId)) return null;
  return {
    ...raw,
    evalProof: {
      ...proof,
      arcNetwork,
    },
  };
}

export const fetchMemoryEvalStats = withRequestCache(
  async (): Promise<MemoryEvalStatsResult> =>
    withServerSwr("mem-eval", 20_000, 120_000, async () => {
      try {
        const res = await fetch(`${PULS_API_BASE}/api/walrus/memory-eval/stats?network=mainnet`, {
          cache: "no-store",
          signal: AbortSignal.timeout(3500),
        });
        if (!res.ok) return EMPTY_MEMORY_EVAL_STATS;
        const data = (await res.json()) as Record<string, unknown>;
        if (data.ok === false || !matchesArcScope(data, "mainnet")) return EMPTY_MEMORY_EVAL_STATS;
        const liveAbEval =
          mapMemoryEvalRecord((data.latestAbEval as MemoryAbEvalRecord | null) ?? null);
        const liveAbRuns = numNonNeg(data.abRunsTracked, 0);
        const liveAbShifts = numNonNeg(data.abDecisionShiftCount, 0);
        return {
          ok: Boolean(data.ok ?? true),
          framework: String(
            data.framework ?? "Stored -> Delivered -> Used + No-Memory Run"
          ),
          storedRegistryTotal: numNonNeg(
            data.storedRegistryTotal,
            0
          ),
          runsTracked: numNonNeg(data.runsTracked, 0),
          totalDeliveredBlobs: numNonNeg(data.totalDeliveredBlobs, 0),
          totalVerifiedBlobs: numNonNeg(data.totalVerifiedBlobs, 0),
          totalRejectedBlobs: numNonNeg(data.totalRejectedBlobs, 0),
          totalUsedBlobs: numNonNeg(data.totalUsedBlobs, 0),
          utilizationPct: numNonNeg(data.utilizationPct, 0),
          verificationRatePct: numNonNeg(data.verificationRatePct, 100),
          abRunsTracked: liveAbRuns,
          abDecisionShiftCount: liveAbShifts,
          latestAbEval: liveAbEval,
          source: "live",
        };
      } catch {
        return EMPTY_MEMORY_EVAL_STATS;
      }
    })
);
