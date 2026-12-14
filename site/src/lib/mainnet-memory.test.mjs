import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import ts from "typescript";

const javascript = ts.transpileModule(readFileSync(new URL("./mainnet-memory.ts", import.meta.url), "utf8"), {
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 },
}).outputText;
const compiled = { exports: {} };
new Function("module", "exports", javascript)(compiled, compiled.exports);
const { parseMainnetMemoryRun } = compiled.exports;

function completeRun() {
  const factoryAddress = "0x0a8deb889ba2d2b371db96b8b2ba6aed1c50ac5d";
  const registryAddress = `0x${"c".repeat(40)}`;
  const makeProof = (id, tx) => ({
    blobId: id.repeat(43), walrusBlobId: id.repeat(43), sha256Hash: `0x${id.toLowerCase().repeat(64)}`,
    marketId: "1", factoryAddress, registryAddress, betTxHash: `0x${tx.repeat(64)}`,
    anchorTxHash: `0x${"d".repeat(64)}`, signerAddress: `0x${"f".repeat(40)}`, suiTxDigest: "E".repeat(43), morseEntryId: "1", agentKey: "atlas",
    question: "A real market question", side: "YES", amountUsdc: "0.01", arcChainId: 5042,
    arcNetwork: "mainnet", walrusNetwork: "mainnet", suiNetwork: "mainnet",
    payload: { schema: "puls.swarm-decision.v3", question: "A real market question", chainId: 5042, factoryAddress, marketId: "1", signerAddress: `0x${"f".repeat(40)}`, agentKey: "atlas", side: "YES", amountUsdc: 0.01,
      txHash: `0x${tx.repeat(64)}`, reasoning: "Cold start", parentMemoryBlobs: [], memoryEval: { deliveredCount: 0 } },
  });
  const a = makeProof("A", "1");
  const b = makeProof("B", "2");
  const parent = { blobId: a.blobId, sha256Hash: a.sha256Hash, sha256Verified: true, arcAnchored: true, used: true,
    arcChainId: 5042, registryAddress, walrusNetwork: "mainnet", suiNetwork: "mainnet" };
  b.payload.reasoning = `I used verified [blob:${a.blobId}] as prior context.`;
  b.payload.parentMemoryBlobs = [parent];
  b.payload.memoryEval = { deliveredCount: 1, verifiedCount: 1, usedCount: 1, usedBlobIds: [a.blobId], deliveredBlobs: [parent] };
  return { status: "COMPLETE", runId: "test-run", chainId: 5042, marketId: "1", factoryAddress, registryAddress,
    proofs: [a, b], loop: { aBlobId: a.blobId, bBlobId: b.blobId } };
}

test("only a completed all-Mainnet pair with actual full-ID memory citation can enter the UI", () => {
  const valid = completeRun();
  assert.equal(parseMainnetMemoryRun(valid)?.proofs[1].blobId, valid.loop.bBlobId);
  for (const mutate of [
    (run) => { run.status = "PENDING"; },
    (run) => { run.proofs[0].arcChainId = 5042002; },
    (run) => { run.proofs[0].payload.arcChainId = 5042002; },
    (run) => { run.proofs[0].payload.arc_chain_id = 5042002; },
    (run) => { run.proofs[0].payload.registryAddress = "0x50cbe4a7803797fec7e6a3542f38de2ed5bb81f6"; },
    (run) => { run.proofs[0].payload.betTxHash = run.proofs[1].betTxHash; },
    (run) => { run.proofs[1].anchorTxHash = `0x${"0".repeat(64)}`; },
    (run) => { run.proofs[0].payload.walrusNetwork = "testnet"; },
    (run) => { run.proofs[0].sha256Hash = "0x1234"; },
    (run) => { run.proofs[0].anchorTxHash = "0x1234"; },
    (run) => { delete run.proofs[1].payload.memoryEval.verifiedCount; },
    (run) => { run.proofs[0].walrusNetwork = "testnet"; },
    (run) => { run.proofs[1].registryAddress = `0x${"e".repeat(40)}`; },
    (run) => { run.proofs[1].payload.reasoning = "No actual citation"; },
    (run) => { run.proofs[1].payload.parentMemoryBlobs[0].arcAnchored = null; },
    (run) => { run.proofs[1].payload.parentMemoryBlobs[0].arcChainId = 5042002; },
    (run) => { run.proofs[1].payload.memoryEval.usedBlobIds = []; },
    (run) => { run.proofs[0].payload.txHash = run.proofs[1].betTxHash; },
  ]) {
    const bad = structuredClone(valid);
    mutate(bad);
    assert.equal(parseMainnetMemoryRun(bad), null);
  }
});
