import { readFile } from "node:fs/promises";
import path from "node:path";
import { cache } from "react";
import { parseMainnetMemoryRun } from "./mainnet-memory";
import { fetchProofFeed, mapRawProof, type ProofFeedResult } from "./puls-data";

export const loadMainnetMemoryRun = cache(async () => {
  try {
    const bytes = await readFile(path.join(process.cwd(), "public/data/mainnet-memory-run.json"), "utf8");
    return parseMainnetMemoryRun(JSON.parse(bytes));
  } catch {
    return null;
  }
});

export const fetchProductionProofFeed = cache(async (limit = 8): Promise<ProofFeedResult> => {
  const [feed, run] = await Promise.all([fetchProofFeed(limit), loadMainnetMemoryRun()]);
  if (!run) return feed;
  const pinned = [...run.proofs].reverse().flatMap((proof, index) => {
    const mapped = mapRawProof({ ...proof, agentId: proof.agentKey,
      id: `${run.runId}-${proof.blobId}`, collection: "mainnet-agent-memory" }, index);
    return mapped ? [mapped] : [];
  });
  const others = feed.proofs.filter((item) => !pinned.some((proof) => proof.blobId === item.blobId));
  return { ...feed, ok: true, registryAddress: run.registryAddress,
    explorerUrl: `https://explorer.arc.io/address/${run.registryAddress}`,
    totalProofs: Math.max(feed.totalProofs, pinned.length),
    proofs: [...pinned, ...others].slice(0, Math.max(2, limit)), source: "live" };
});
