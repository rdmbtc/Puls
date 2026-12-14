export interface MainnetRunProof {
  blobId: string;
  walrusBlobId: string;
  sha256Hash: string;
  marketId: string;
  factoryAddress: string;
  registryAddress: string;
  betTxHash: string;
  anchorTxHash: string;
  suiTxDigest: string;
  morseEntryId: string;
  agentKey: string;
  question: string;
  side: "YES" | "NO";
  amountUsdc: string;
  signerAddress: string;
  arcChainId: 5042;
  arcNetwork: "mainnet";
  walrusNetwork: "mainnet";
  suiNetwork: "mainnet";
  walrusViewUrl: string;
  slug?: string;
  timestamp?: string | number;
  payload: Record<string, unknown>;
}

export interface MainnetMemoryRun {
  status: "COMPLETE";
  runId: string;
  chainId: 5042;
  registryAddress: string;
  factoryAddress: string;
  marketId: string;
  proofs: [MainnetRunProof, MainnetRunProof];
  loop: { aBlobId: string; bBlobId: string };
}

const FACTORY = "0x0a8deb889ba2d2b371db96b8b2ba6aed1c50ac5d";
const TX = /^0x(?!0{64}$)[\da-f]{64}$/i;
const ADDRESS = /^0x[\da-f]{40}$/i;
const BLOB = /^[\w-]{43}$/;
const SUI_DIGEST = /^[1-9A-HJ-NP-Za-km-z]{32,64}$/;

function matchesMainnet(record: Record<string, unknown>): boolean {
  return [record.chainId, record.chain_id, record.arcChainId, record.arc_chain_id]
    .every((id) => id === undefined || id === 5042) &&
    [record.network, record.arcNetwork, record.arc_network, record.walrusNetwork,
      record.walrus_network, record.suiNetwork, record.sui_network]
      .every((network) => network === undefined || network === "mainnet");
}

function object(value: unknown): Record<string, unknown> | null {
  return value !== null && typeof value === "object" && !Array.isArray(value)
    ? value as Record<string, unknown> : null;
}

function proof(value: unknown): MainnetRunProof | null {
  const raw = object(value);
  if (!raw) return null;
  const payload = object(raw.payload);
  const blobId = raw.blobId ?? raw.walrusBlobId;
  const amount = Number(raw.amountUsdc);
  if (!payload || !matchesMainnet(raw) || !matchesMainnet(payload) ||
      typeof blobId !== "string" || !BLOB.test(blobId) ||
      (raw.walrusBlobId !== undefined && raw.walrusBlobId !== blobId) ||
      raw.arcChainId !== 5042 || raw.arcNetwork !== "mainnet" ||
      raw.walrusNetwork !== "mainnet" || raw.suiNetwork !== "mainnet" ||
      typeof raw.sha256Hash !== "string" || !TX.test(raw.sha256Hash) ||
      typeof raw.betTxHash !== "string" || !TX.test(raw.betTxHash) ||
      typeof raw.anchorTxHash !== "string" || !TX.test(raw.anchorTxHash) ||
      typeof raw.registryAddress !== "string" || !ADDRESS.test(raw.registryAddress) || /^0x0{40}$/.test(raw.registryAddress) ||
      !ADDRESS.test(String(raw.signerAddress)) ||
      typeof raw.factoryAddress !== "string" || raw.factoryAddress.toLowerCase() !== FACTORY ||
      !SUI_DIGEST.test(String(raw.suiTxDigest)) || !/^\d+$/.test(String(raw.morseEntryId)) ||
      !/^\d+$/.test(String(raw.marketId)) || !Number.isFinite(amount) || amount <= 0 ||
      (raw.side !== "YES" && raw.side !== "NO") ||
      typeof raw.agentKey !== "string" || !raw.agentKey ||
      typeof raw.question !== "string" || !raw.question ||
      payload.schema !== "puls.swarm-decision.v3" || payload.chainId !== 5042 || payload.question !== raw.question ||
      (payload.registryAddress !== undefined &&
        String(payload.registryAddress).toLowerCase() !== raw.registryAddress.toLowerCase()) ||
      String(payload.signerAddress).toLowerCase() !== String(raw.signerAddress).toLowerCase() ||
      String(payload.factoryAddress).toLowerCase() !== FACTORY || String(payload.marketId) !== String(raw.marketId) ||
      String(payload.txHash ?? payload.betTxHash).toLowerCase() !== String(raw.betTxHash).toLowerCase() ||
      (payload.betTxHash !== undefined && String(payload.betTxHash).toLowerCase() !== raw.betTxHash.toLowerCase()) ||
      Number(payload.amountUsdc) !== amount || payload.side !== raw.side ||
      payload.agentKey !== raw.agentKey || typeof payload.reasoning !== "string" || !payload.reasoning) return null;

  const walrusViewUrl = `https://aggregator.walrus-mainnet.walrus.space/v1/blobs/${blobId}`;
  if (raw.walrusViewUrl !== undefined && raw.walrusViewUrl !== walrusViewUrl) return null;
  return { ...raw, blobId, walrusBlobId: blobId, marketId: String(raw.marketId),
    morseEntryId: String(raw.morseEntryId), amountUsdc: String(raw.amountUsdc),
    walrusViewUrl, payload } as MainnetRunProof;
}

// Only a completed, internally consistent pair can enter the production UI.
// Browser checks still independently fetch the immutable bytes and query Arc.
export function parseMainnetMemoryRun(value: unknown): MainnetMemoryRun | null {
  const raw = object(value);
  const loop = object(raw?.loop);
  if (!raw || raw.status !== "COMPLETE" || raw.chainId !== 5042 || !matchesMainnet(raw) ||
      String(raw.marketId) !== "1" ||
      typeof raw.runId !== "string" || !raw.runId || !loop ||
      !Array.isArray(raw.proofs) || raw.proofs.length !== 2) return null;
  const records = raw.proofs.map(proof);
  const a = records.find((item) => item?.blobId === loop.aBlobId);
  const b = records.find((item) => item?.blobId === loop.bBlobId);
  if (!a || !b || a.blobId === b.blobId || a.betTxHash.toLowerCase() === b.betTxHash.toLowerCase() ||
      !ADDRESS.test(String(raw.registryAddress)) ||
      String(raw.factoryAddress).toLowerCase() !== FACTORY ||
      [a, b].some((item) => item.registryAddress.toLowerCase() !== String(raw.registryAddress).toLowerCase() ||
        item.factoryAddress.toLowerCase() !== FACTORY || item.marketId !== String(raw.marketId))) return null;
  const aParents = a.payload.parentMemoryBlobs;
  const bParents = b.payload.parentMemoryBlobs;
  const memory = object(b.payload.memoryEval);
  const delivered = Array.isArray(memory?.deliveredBlobs) ? memory.deliveredBlobs : [];
  const isUsedParent = (item: unknown) => {
    const parent = object(item);
    return parent?.blobId === a.blobId && matchesMainnet(parent) && parent.sha256Hash === a.sha256Hash &&
      parent.arcChainId === 5042 && parent.registryAddress === a.registryAddress &&
      parent.walrusNetwork === "mainnet" && parent.suiNetwork === "mainnet" &&
      parent.sha256Verified === true && parent.arcAnchored === true && parent.used === true;
  };
  if (!Array.isArray(aParents) || aParents.length > 0 ||
      Number(object(a.payload.memoryEval)?.deliveredCount) !== 0 ||
      !Array.isArray(bParents) || !bParents.some(isUsedParent) ||
      !memory || !delivered.some(isUsedParent) ||
      !Array.isArray(memory.usedBlobIds) || !memory.usedBlobIds.includes(a.blobId) ||
      ![memory.deliveredCount, memory.verifiedCount, memory.usedCount].every((count) =>
        Number.isSafeInteger(Number(count)) && Number(count) >= 1) ||
      !String(b.payload.reasoning).includes(a.blobId)) return null;
  return { status: "COMPLETE", runId: raw.runId, chainId: 5042,
    registryAddress: String(raw.registryAddress), factoryAddress: String(raw.factoryAddress),
    marketId: String(raw.marketId), proofs: [a, b], loop: { aBlobId: a.blobId, bBlobId: b.blobId } };
}
