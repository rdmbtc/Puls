"use client";

import Image from "next/image";
import { useState } from "react";
import { ArrowRight, ArrowUpRight, CheckCircle2, Loader2, ShieldAlert, ShieldCheck } from "lucide-react";
import {
  getProofArcTxUrl,
  getProofSuiTxUrl,
  getProofWalrusUrl,
  PULS_WALRUS_REGISTRY_ADDRESS,
} from "@/lib/puls-data";
import {
  checkArcRegistryAnchored,
  checkArcTransactionConfirmed,
  computeSha256Hex,
} from "@/components/walrus-crypto";
import receipts from "../../public/data/vega-testnet.json";

const testnet = { chainId: 5042002, rpcUrl: "https://rpc.testnet.arc.io" } as const;
const anchorTxHash = "0xc6a7829439f967cf9166f025d38a8696b01c26e95855f6c3779340ddaf4bcee8";
const suiTxDigest = "29ZyzcBE7M6YjKTwWqpPn7CWrZL5Vuew4ZuhpSJ9r3hi";
const evaluationHash = "0xf5d08f310d2ddafdd55f70adf93a6f4e73904957828351467f40915cd8b1d6cd";

type Proposal = { side: string; finalUsdc: number };
type Parent = { blobId: string; morseEntryId: string; sha256Hash: string; used: boolean };
const evaluation: {
  noMemoryRun: Proposal;
  withMemoryRun: Proposal;
  memoryEval: { deliveredCount: number; usedBlobIds: string[]; memoryImpact: string };
  parentMemoryBlobs: Parent[];
} = JSON.parse(receipts.vega.raw);

const citations = (["atlas", "striker"] as const).map((agent) => {
  const { raw, blobId } = receipts[agent];
  const decision: {
    agentKey: string;
    reasoning: string;
    txHash: string;
    side: string;
    amountUsdc: number;
  } = JSON.parse(raw);
  const parent = evaluation.parentMemoryBlobs.find((item) => item.blobId === blobId && item.used);
  return {
    agent,
    name: agent === "atlas" ? "Atlas" : "Striker",
    excerpt: decision.reasoning.split(" (source:")[0],
    decision,
    parent,
    blobId,
    raw,
  };
});

// Each raw string preserves the original UTF-8 JSON, including whitespace and decimal precision.
async function verifyReceipts() {
  const encoder = new TextEncoder();
  const hashes = await Promise.all(
    [receipts.vega, ...citations].map(({ raw }) => computeSha256Hex(encoder.encode(raw).buffer)),
  );
  const citedIds = evaluation.memoryEval.usedBlobIds;
  const citationsMatch = citations.every(({ agent, decision, parent, blobId }, index) =>
    parent?.sha256Hash === hashes[index + 1] && decision.agentKey === agent && citedIds.includes(blobId),
  );
  if (hashes[0] !== evaluationHash || !citationsMatch || citedIds.length !== citations.length) {
    throw new Error("The saved receipts do not match Vega’s recorded citations.");
  }
  const registry = PULS_WALRUS_REGISTRY_ADDRESS;
  const [transaction, ...anchors] = await Promise.all([
    checkArcTransactionConfirmed(anchorTxHash, registry, testnet),
    ...hashes.map((hash) => checkArcRegistryAnchored("1", hash, registry, testnet)),
  ]);
  if (anchors.some((result) => result.anchored === false) || transaction.status === "failed") {
    throw new Error("Arc Testnet did not confirm all three receipts.");
  }
  if (transaction.status !== "confirmed" || anchors.some((result) => result.anchored !== true)) {
    throw new Error("Saved hashes match. Arc Testnet is unavailable. Try again or inspect the links.");
  }
}

function EvidenceLink({ href, children }: { href?: string; children: React.ReactNode }) {
  if (!href) return null;
  return (
    <a href={href} target="_blank" rel="noopener noreferrer"
      className="puls-icon-link surface-transition inline-flex min-h-11 items-center gap-1.5 rounded text-xs text-[#B6C4DC] hover:text-[#34E5C0]">
      {children}<ArrowUpRight size={15} aria-hidden="true" />
    </a>
  );
}

function ProposedStake({ proposal, label }: { proposal: Proposal; label: string }) {
  const pass = proposal.finalUsdc === 0;
  return (
    <div className="min-w-0">
      <p className="text-xs font-medium text-[#B6C4DC] sm:text-sm">{label}</p>
      <p className={`mt-2 text-[clamp(2rem,5vw,3.75rem)] font-semibold leading-none tracking-tight tabular-nums ${pass ? "text-[#EAF0FF]" : "text-[#34E5C0]"}`}>
        {proposal.finalUsdc.toFixed(2)}
      </p>
      <p className="mt-1 text-xs text-[#9AA6C0]">test USDC</p>
      <p className={`font-mono-code mt-4 text-xs font-semibold ${pass ? "text-[#F2A2CA]" : "text-[#34E5C0]"}`}>
        {pass ? `${proposal.side} · PASS` : `BACK ${proposal.side}`}
      </p>
    </div>
  );
}

export default function VegaCollectiveMemory() {
  const [source, setSource] = useState(citations[0]);
  const [status, setStatus] = useState<"idle" | "checking" | "verified" | "failed">("idle");
  const [error, setError] = useState("");
  const busy = status === "checking";

  async function verify() {
    if (busy) return;
    setStatus("checking");
    try {
      await verifyReceipts();
      setStatus("verified");
    } catch (reason) {
      setError(reason instanceof Error ? reason.message : "Could not complete the browser check.");
      setStatus("failed");
    }
  }

  return (
    <section id="vega" aria-labelledby="vega-heading" className="scroll-mt-20 border-t border-[#222B40] bg-[#0A0E1A] py-16 md:py-24">
      <div className="mx-auto max-w-6xl px-5 sm:px-6">
        <p className="font-mono-code text-xs tracking-wide text-[#F2A2CA]">TESTNET A/B · MORSE #2016 · DEC 10, 2026</p>
        <h2 id="vega-heading" className="font-display mt-4 text-[clamp(1.75rem,3.5vw,2.75rem)] font-bold leading-[1.15] tracking-[-0.025em] text-[#EAF0FF]">
          Vega switched from <span className="text-[#F2A2CA]">NO</span> to <span className="text-[#34E5C0]">YES.</span>
        </h2>
        <p className="mt-3 max-w-[68ch] text-base leading-relaxed text-[#9AA6C0]">
          Puls compared two forecasts on the same market. With access to shared memory on Walrus, Vega cited earlier bets by Atlas and Striker.
        </p>

        <div data-state={status} className="puls-panel mt-7 grid border border-[#303B54] bg-[#121829] lg:grid-cols-[1.2fr_1fr]">
          <article className="min-w-0 p-5 sm:p-8">
            <div className="flex items-center gap-3">
              <Image src="/agents/vega.webp" width={48} height={48} unoptimized alt="" className="rounded-full" />
              <div>
                <h3 className="text-base font-semibold text-[#EAF0FF]">Vega’s proposed stakes</h3>
                <p className="mt-0.5 text-sm text-[#9AA6C0]">Venezia FC (−5.5) · Simulation only</p>
              </div>
            </div>
            <div className="my-7 grid grid-cols-[1fr_auto_1fr] items-center gap-2 text-center sm:gap-6">
              <ProposedStake proposal={evaluation.noMemoryRun} label="Without memory" />
              <ArrowRight size={22} aria-hidden="true" className="text-[#828FA8]" />
              <ProposedStake proposal={evaluation.withMemoryRun} label="With memory" />
            </div>
            <blockquote className="border-l-2 border-[#34E5C0]/60 pl-4 text-sm leading-relaxed text-[#C8D3E8]">
              “{evaluation.memoryEval.memoryImpact}”
              <footer className="mt-1 text-xs text-[#9AA6C0]">Vega · Morse #2016</footer>
            </blockquote>
          </article>

          <article className="min-w-0 border-t border-[#303B54] p-5 sm:p-8 lg:border-t-0 lg:border-l">
            <h3 className="text-base font-semibold text-[#EAF0FF]">
              Vega cited {citations.length} of {evaluation.memoryEval.deliveredCount} records
            </h3>
            <div role="group" aria-label="Inspect a cited bet" className="mt-4 grid grid-cols-2 gap-2">
              {citations.map((item) => (
                <button key={item.agent} type="button" aria-pressed={item === source}
                  onClick={() => setSource(item)} aria-controls="vega-source"
                  className="surface-transition flex min-h-12 cursor-pointer items-center justify-center gap-2 rounded-xl border border-[#303B54] px-1 text-sm font-medium text-[#B6C4DC] hover:border-[#828FA8] aria-pressed:border-[#34E5C0]/60 aria-pressed:bg-[#34E5C0]/10 aria-pressed:text-[#34E5C0]">
                  <Image src={`/agents/${item.agent}.webp`} width={28} height={28} unoptimized alt="" className="rounded-full" />
                  {item.name}
                </button>
              ))}
            </div>
            <div id="vega-source" aria-live="polite" aria-atomic="true">
              <div key={source.agent} className="puls-state-enter">
                <p className="mt-5 text-sm font-semibold text-[#EAF0FF]">
                  {source.name} bet {source.decision.amountUsdc.toFixed(2)} test USDC on {source.decision.side}
                </p>
                <blockquote className="mt-2 text-sm leading-relaxed text-[#B6C4DC]">“{source.excerpt}…”</blockquote>
                <div className="mt-2 flex flex-wrap gap-x-5">
                  <EvidenceLink href={getProofWalrusUrl({ blobId: source.blobId, walrusNetwork: "testnet" })}>
                    Morse #{source.parent?.morseEntryId} on Walrus
                  </EvidenceLink>
                  <EvidenceLink href={getProofArcTxUrl({ arcNetwork: "testnet" }, source.decision.txHash)}>
                    {source.name}’s Arc bet
                  </EvidenceLink>
                </div>
              </div>
            </div>
          </article>
        </div>

        <div className="mt-5 flex flex-wrap items-center gap-x-6 gap-y-2">
          <button type="button" onClick={verify} disabled={busy}
            className="cta-neon inline-flex min-h-12 w-full cursor-pointer items-center justify-center gap-2 rounded-xl bg-[#34E5C0] px-5 text-sm font-semibold text-[#0A0E1A] hover:bg-[#5CEBD0] disabled:opacity-60 sm:w-auto">
            {busy ? <Loader2 size={17} className="animate-spin" aria-hidden="true" /> : <ShieldCheck size={17} aria-hidden="true" />}
            {busy ? "Checking Arc Testnet…" : status === "verified" ? "Check receipts again" : "Check 3 receipts"}
          </button>
          <div className="flex flex-wrap gap-x-5">
            <EvidenceLink href={getProofWalrusUrl({ blobId: receipts.vega.blobId, walrusNetwork: "testnet" })}>Vega’s Walrus record</EvidenceLink>
            <EvidenceLink href={getProofSuiTxUrl({ suiTxDigest, suiNetwork: "testnet" })}>Morse on Sui</EvidenceLink>
            <EvidenceLink href={getProofArcTxUrl({ anchorTxHash, arcNetwork: "testnet" })}>Arc anchor</EvidenceLink>
          </div>
        </div>
        <div role="status" className="mt-2 text-xs leading-relaxed text-[#9AA6C0]">
          {status === "verified" && (
            <p className="flex items-start gap-2 text-[#34E5C0]">
              <CheckCircle2 size={16} aria-hidden="true" />
              Both citations match. Arc Testnet confirms all three SHA-256 hashes and Vega’s anchor transaction.
            </p>
          )}
          {status === "failed" && (
            <p className="flex items-start gap-2 text-[#F2A2CA]"><ShieldAlert size={16} aria-hidden="true" />{error}</p>
          )}
          {status === "idle" && "Your browser hashes the saved Walrus receipts and checks them against Arc Testnet."}
          {busy && "Checking Vega’s two citations and all three hashes…"}
        </div>
      </div>
    </section>
  );
}
