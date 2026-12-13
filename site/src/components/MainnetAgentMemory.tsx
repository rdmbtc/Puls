"use client";

import { useRef, useState } from "react";
import { ArrowDown, ArrowUpRight, Brain, CheckCircle2, Database, Fingerprint, Loader2, RotateCcw, ShieldAlert, ShieldCheck } from "lucide-react";
import type { MainnetMemoryRun, MainnetRunProof } from "@/lib/mainnet-memory";
import { getProofArcTxUrl, getProofSuiTxUrl, getProofWalrusUrl } from "@/lib/puls-data";
import { checkArcMainnetBetConfirmed, checkArcRegistryAnchored, checkArcTransactionConfirmed, computeSha256Hex, decodeBlobPayload, fetchWalrusBlobBytes, isArcProofConfirmed, normalizeHexHash, tamperSingleByte } from "@/components/walrus-crypto";

type Check = { state: "checking" | "verified" | "failed"; hash?: string; bytes?: ArrayBuffer; error?: string };

function EvidenceLink({ href, children }: { href?: string; children: React.ReactNode }) {
  if (!href) return null;
  return <a href={href} target="_blank" rel="noopener noreferrer" className="surface-transition puls-icon-link inline-flex min-h-11 items-center gap-1.5 rounded-md text-[12px] text-[#B6C4DC] hover:text-[#34E5C0]">{children}<ArrowUpRight size={16} aria-hidden="true" /></a>;
}

export function MainnetAgentMemory({ run }: { run: MainnetMemoryRun }) {
  const [checks, setChecks] = useState<Record<string, Check>>({});
  const [busy, setBusy] = useState(false);
  const [tamper, setTamper] = useState<{ state: "checking" | "detected" | "restored" | "failed"; hash?: string; offset?: number; error?: string } | null>(null);
  const generation = useRef(0);
  const [a, b] = run.proofs;
  const aCheck = checks[a.blobId];
  const bCheck = checks[b.blobId];
  const verified = aCheck?.state === "verified" && bCheck?.state === "verified";
  const memory = b.payload.memoryEval as Record<string, unknown>;

  async function verifyReceipt(item: MainnetRunProof, parent?: MainnetRunProof) {
    setChecks((previous) => ({ ...previous, [item.blobId]: { state: "checking" } }));
    const fetched = await fetchWalrusBlobBytes(item.blobId, { network: "mainnet", retryOnLag: true });
    const hash = await computeSha256Hex(fetched.bytes);
    const payload = decodeBlobPayload(fetched.bytes).parsed;
    if (!payload || payload.schema !== "puls.swarm-decision.v3" || payload.chainId !== 5042 || payload.question !== item.question ||
        String(payload.factoryAddress).toLowerCase() !== item.factoryAddress.toLowerCase() || String(payload.marketId) !== item.marketId ||
        String(payload.signerAddress).toLowerCase() !== item.signerAddress.toLowerCase() ||
        String(payload.txHash ?? payload.betTxHash).toLowerCase() !== item.betTxHash.toLowerCase() ||
        Number(payload.amountUsdc) !== Number(item.amountUsdc) || payload.side !== item.side ||
        payload.agentKey !== item.agentKey || payload.reasoning !== item.payload.reasoning) throw new Error("The immutable receipt does not describe this Arc Mainnet action.");
    if (!parent && (!Array.isArray(payload.parentMemoryBlobs) || payload.parentMemoryBlobs.length !== 0)) {
      throw new Error("A's immutable receipt does not describe a cold-start decision.");
    }
    if (parent) {
      const trace = payload.memoryEval as Record<string, unknown> | undefined;
      const parents = Array.isArray(payload.parentMemoryBlobs) ? payload.parentMemoryBlobs : [];
      const delivered = Array.isArray(trace?.deliveredBlobs) ? trace.deliveredBlobs : [];
      const usedParent = (value: Record<string, unknown>) => value?.blobId === parent.blobId &&
        value.used === true && value.arcAnchored === true && value.sha256Verified === true &&
        value.sha256Hash === parent.sha256Hash && value.arcChainId === 5042 &&
        value.registryAddress === parent.registryAddress && value.walrusNetwork === "mainnet" && value.suiNetwork === "mainnet";
      if (!String(payload.reasoning).includes(parent.blobId) ||
          !Array.isArray(trace?.usedBlobIds) || !trace.usedBlobIds.includes(parent.blobId) ||
          !parents.some(usedParent) || !delivered.some(usedParent)) {
        throw new Error("B's immutable receipt does not cite verified memory A.");
      }
    }
    const context = { chainId: 5042 as const, rpcUrl: "https://rpc.mainnet.arc.io" };
    const [anchor, transaction, bet] = await Promise.all([
      checkArcRegistryAnchored(item.marketId, hash, item.registryAddress, context),
      checkArcTransactionConfirmed(item.anchorTxHash, item.registryAddress, context),
      checkArcMainnetBetConfirmed(item.betTxHash, { ...item, signerAddress: String(payload.signerAddress) }),
    ]);
    if (!isArcProofConfirmed(hash === normalizeHexHash(item.sha256Hash), anchor, transaction) || bet.status !== "confirmed") {
      throw new Error(anchor.error || transaction.error || bet.error || "The bytes, registry anchor, or USDC action could not be confirmed on Arc Mainnet.");
    }
    setChecks((previous) => ({ ...previous, [item.blobId]: { state: "verified", hash, bytes: fetched.bytes } }));
    return fetched.bytes;
  }

  async function verifyLoop() {
    if (busy) return;
    const attempt = ++generation.current;
    setBusy(true);
    setTamper(null);
    setChecks({});
    let selected = a;
    try {
      await verifyReceipt(a);
      if (generation.current !== attempt) return;
      selected = b;
      await verifyReceipt(b, a);
    } catch (error) {
      if (generation.current !== attempt) return;
      setChecks((previous) => ({ ...previous, [selected.blobId]: { state: "failed", error: error instanceof Error ? error.message : "Verification could not complete." } }));
    } finally { if (generation.current === attempt) setBusy(false); }
  }

  async function changeOneByte() {
    if (!aCheck?.bytes || busy) return;
    setBusy(true);
    setTamper({ state: "checking" });
    try {
      const restore = tamper?.state === "detected";
      const mutation = restore ? null : tamperSingleByte(aCheck.bytes);
      const hash = await computeSha256Hex(mutation?.tamperedBytes ?? aCheck.bytes);
      const anchor = await checkArcRegistryAnchored(a.marketId, hash, a.registryAddress, { chainId: 5042, rpcUrl: "https://rpc.mainnet.arc.io" });
      const passed = restore ? hash === normalizeHexHash(a.sha256Hash) && anchor.anchored === true : hash !== normalizeHexHash(a.sha256Hash) && anchor.anchored === false;
      setTamper({ state: passed ? restore ? "restored" : "detected" : "failed", hash, offset: mutation?.byteOffset,
        error: passed ? undefined : anchor.error || "The Arc check did not confirm the expected result." });
    } catch (error) { setTamper({ state: "failed", error: error instanceof Error ? error.message : "Verification unavailable." }); }
    finally { setBusy(false); }
  }

  return <section id="memory" className="w-full scroll-mt-20 border-t border-[#222B40] bg-[#0A0E1A] py-20 md:py-28">
    <div className="mx-auto max-w-6xl px-6">
      <div className="flex flex-col justify-between gap-6 lg:flex-row lg:items-end">
        <div className="max-w-3xl">
          <p className="inline-flex items-center gap-2 rounded-full border border-[#34E5C0]/30 bg-[#34E5C0]/10 px-3 py-1 text-xs font-semibold tracking-wide text-[#34E5C0]"><Brain size={14} aria-hidden="true" />ARC + WALRUS + SUI · MAINNET</p>
          <h2 className="font-display mt-4 text-[clamp(1.75rem,3.5vw,2.75rem)] font-bold leading-[1.15] tracking-[-0.025em] text-[#EAF0FF]">Atlas made two forecasts.<br /><span className="text-[#34E5C0]">The second cites the first.</span></h2>
          <p className="mt-4 max-w-[65ch] text-base leading-relaxed text-[#9AA6C0]">Check both 0.01 USDC bets and the exact Walrus record that connects them. Then change one byte in your browser and watch the Arc check fail.</p>
        </div>
        <a href="/data/mainnet-memory-run.json" target="_blank" rel="noopener noreferrer" className="surface-transition puls-icon-link inline-flex min-h-11 shrink-0 items-center gap-2 text-xs text-[#9AA6C0]">Public run receipts<ArrowUpRight size={14} aria-hidden="true" /></a>
      </div>

      <div className="mt-6 flex flex-wrap items-center gap-3">
        <button type="button" disabled={busy} onClick={() => void verifyLoop()} className="cta-neon inline-flex min-h-12 items-center justify-center gap-2 rounded-xl bg-[#34E5C0] px-5 text-sm font-semibold text-[#0A0E1A] hover:bg-[#5CEBD0] disabled:opacity-50">{busy ? <Loader2 size={17} className="animate-spin" aria-hidden="true" /> : <ShieldCheck size={17} aria-hidden="true" />}{busy ? "Checking Mainnet evidence…" : verified ? "Verify A → B again" : "Verify A → B in your browser"}</button>
        {verified && <button type="button" disabled={busy} onClick={() => void changeOneByte()} className="surface-transition inline-flex min-h-12 items-center justify-center gap-2 rounded-xl border border-[#F65FA9]/40 bg-[#1B2236] px-5 text-sm text-[#F2A2CA] disabled:opacity-50">{tamper?.state === "detected" ? <RotateCcw size={16} aria-hidden="true" /> : <Fingerprint size={16} aria-hidden="true" />}{tamper?.state === "detected" ? "Restore original bytes" : "Change one byte of A"}</button>}
        <a href={`/?proof=${encodeURIComponent(b.blobId)}#proofs`} className="surface-transition puls-icon-link inline-flex min-h-12 items-center gap-2 rounded-md px-2 text-xs text-[#B6C4DC]">Inspect decision B<ArrowUpRight size={14} aria-hidden="true" /></a>
      </div>
      {tamper && <div key={tamper.state} role="status" className={`puls-state-enter mt-5 rounded-xl border p-5 ${tamper.state === "detected" || tamper.state === "failed" ? "border-[#F65FA9]/40 bg-[#F65FA9]/5 text-[#F2A2CA]" : "border-[#34E5C0]/30 bg-[#34E5C0]/5 text-[#34E5C0]"}`}><p className="font-mono-code text-sm font-semibold">{tamper.state === "checking" ? "Rechecking the SHA-256 and Arc Mainnet anchor…" : tamper.state === "detected" ? `TAMPERED · BYTE ${tamper.offset} · isAnchored() = FALSE` : tamper.state === "restored" ? "ORIGINAL RESTORED · SHA-256 MATCH · isAnchored() = TRUE" : "Could not confirm the check"}</p>{tamper.hash && <p className="font-mono-code mt-2 break-all text-[11px]">{tamper.hash}</p>}<p className="mt-2 text-xs text-[#9AA6C0]">{tamper.error || "One byte changes in this browser only. Original Walrus data stays intact."}</p></div>}
      <div className="mt-8 grid gap-px overflow-hidden rounded-2xl border border-[#303B54] bg-[#303B54] sm:grid-cols-3">
        {[
          { icon: Database, value: "A · STORED", label: "Morse → Walrus Mainnet" },
          { icon: Fingerprint, value: "A · VERIFIED", label: "SHA-256 + Arc Mainnet anchor" },
          { icon: Brain, value: "B · USED A", label: "Full blob ID cited in B's receipt" },
        ].map(({ icon: Icon, value, label }) => <div key={value} className="bg-[#121829] px-6 py-5"><Icon size={18} className="mb-3 text-[#34E5C0]" aria-hidden="true" /><p className="font-mono-code text-sm font-semibold text-[#EAF0FF]">{value}</p><p className="mt-1 text-xs text-[#9AA6C0]">{label}</p></div>)}
      </div>

      <div id="mainnet-memory-loop" className="mt-7 grid gap-5 lg:grid-cols-2">
        {run.proofs.map((item, index) => {
          const check = checks[item.blobId];
          return <article key={item.blobId} id={`mainnet-decision-${index === 0 ? "a" : "b"}`} data-state={check?.state} aria-busy={check?.state === "checking"} className="puls-panel min-w-0 rounded-2xl border border-[#303B54] bg-[#121829] p-6">
            <div className="flex flex-wrap items-center justify-between gap-3"><p className="font-mono-code text-xs font-semibold tracking-wide text-[#34E5C0]">DECISION {index === 0 ? "A · COLD START" : "B · WITH VERIFIED MEMORY"}</p><span className="rounded border border-[#303B54] px-2 py-1 text-[10px] text-[#B6C4DC]">ARC MAINNET · 5042</span></div>
            <h3 className="mt-5 text-lg font-semibold leading-relaxed text-[#EAF0FF]">{item.question}</h3>
            <p className="mt-3 font-mono-code text-sm text-[#EAF0FF]">{item.agentKey.toUpperCase()} <span className="text-[#526078]">/</span> {item.side} <span className="text-[#526078]">/</span> <span className="text-[#34E5C0]">{item.amountUsdc} USDC</span></p>
            <p className="mt-2 text-[11px] text-[#828FA8]">Model decision · executed by the recorded operator EOA</p>
            <p className="mt-5 text-[10px] uppercase tracking-widest text-[#828FA8]">Immutable Walrus receipt · Morse #{item.morseEntryId}</p>
            <p className="font-mono-code mt-2 break-all text-[12px] leading-relaxed text-[#B6C4DC]">{item.blobId}</p>
            <p className="font-mono-code mt-3 break-all text-[10px] leading-relaxed text-[#6E7A96]">SHA-256 {item.sha256Hash}</p>
            <div className="mt-3 flex flex-wrap gap-x-5"><EvidenceLink href={getProofArcTxUrl(item, item.betTxHash)}>USDC action ↗ Arc</EvidenceLink><EvidenceLink href={getProofArcTxUrl(item, item.anchorTxHash)}>Arc anchor</EvidenceLink><EvidenceLink href={getProofSuiTxUrl(item)}>Sui publication</EvidenceLink><EvidenceLink href={getProofWalrusUrl(item)}>Walrus bytes</EvidenceLink></div>
            <div className="mt-4 border-t border-[#222B40] pt-4">
              <p className="text-xs leading-relaxed text-[#9AA6C0]">{index === 0 ? "No prior memory supplied to this decision." : "Verified parent received and cited by the model:"}</p>
              {index === 1 && <p className="font-mono-code mt-2 break-all text-[12px] leading-relaxed text-[#34E5C0]">{a.blobId}</p>}
              <p key={check?.state ?? "idle"} role="status" className={`puls-state-enter mt-4 inline-flex items-start gap-2 text-xs leading-relaxed ${check?.state === "verified" ? "text-[#34E5C0]" : check?.state === "failed" ? "text-[#F2A2CA]" : "text-[#828FA8]"}`}>{check?.state === "checking" ? <Loader2 size={15} className="shrink-0 animate-spin" aria-hidden="true" /> : check?.state === "verified" ? <CheckCircle2 size={15} className="shrink-0" aria-hidden="true" /> : check?.state === "failed" ? <ShieldAlert size={15} className="shrink-0" aria-hidden="true" /> : <Fingerprint size={15} className="shrink-0" aria-hidden="true" />}{check?.state === "checking" ? "Fetching bytes and checking Arc Mainnet…" : check?.state === "verified" ? "VERIFIED IN BROWSER · SHA-256 MATCH · ARC ANCHORED · ACTION CONFIRMED" : check?.error || "Independent browser verification ready"}</p>
            </div>
          </article>;
        })}
      </div>

      <div className="mt-5 rounded-2xl border border-[#34E5C0]/30 bg-[#0F1B2B] p-6">
        <p className="inline-flex items-center gap-2 text-xs font-semibold tracking-wider text-[#34E5C0]"><ArrowDown size={15} aria-hidden="true" />B&apos;S RECORDED REASONING</p>
        <p className="mt-3 break-words text-sm leading-[1.8] text-[#C8D3E8]">{String(b.payload.reasoning)}</p>
        {typeof memory.memoryImpact === "string" && <p className="mt-4 text-xs leading-relaxed text-[#9AA6C0]">Memory use: {memory.memoryImpact}</p>}
      </div>

      <p className="mt-5 font-mono-code break-all text-[10px] text-[#6E7A96]">Run {run.runId} · Market {run.marketId} · Registry {run.registryAddress}</p>
    </div>
  </section>;
}
