import { readFile } from "node:fs/promises";
import path from "node:path";
import { cache } from "react";
import { parseMainnetMemoryRun } from "./mainnet-memory";
import { ARCSCAN_BASE, BASELINE_PROOF_FEED, fetchProofFeed, mapRawProof, type ProofFeedResult } from "./puls-data";

export const loadMainnetMemoryRun = cache(async () => {
  const filename = "public/data/mainnet-memory-run.json";
  try {
    // Next runs from site/, while repository tools also run from the project root.
    const bytes = await readFile(path.join(process.cwd(), filename), "utf8").catch((error) => {
      if (error.code !== "ENOENT") throw error;
      return readFile(path.join(process.cwd(), "site", filename), "utf8");
    });
    return parseMainnetMemoryRun(JSON.parse(bytes));
  } catch {
    return null;
  }
});

export const fetchProductionProofFeed = cache(async (limit = 8): Promise<ProofFeedResult> => {
  const run = await loadMainnetMemoryRun();
  if (!run) return BASELINE_PROOF_FEED;
  const feed = await fetchProofFeed(limit, "mainnet");
  const pinned = [...run.proofs].reverse().flatMap((proof, index) => {
    const mapped = mapRawProof({ ...proof, agentId: proof.agentKey,
      id: `${run.runId}-${proof.blobId}`, collection: "mainnet-agent-memory" }, index);
    return mapped ? [mapped] : [];
  });
  const others = feed.proofs.filter((item) => !pinned.some((proof) => proof.blobId === item.blobId));
  return { ...feed, ok: true, registryAddress: run.registryAddress,
    explorerUrl: `${ARCSCAN_BASE}/address/${run.registryAddress}`,
    totalProofs: Math.max(feed.totalProofs, pinned.length + others.length),
    proofs: [...pinned, ...others].slice(0, Math.max(2, limit)), source: "live" };
});
