/* eslint-disable @next/next/no-img-element */
"use client";

import { useCallback, useEffect, useRef, useState } from "react";
import {
  ArrowRight,
  Brain,
  CheckCircle2,
  Database,
  ExternalLink,
  Search,
  GitCompare,
  Loader2,
  Play,
  ShieldCheck,
  Sparkles,
} from "lucide-react";
import {
  EMPTY_MEMORY_EVAL_STATS,
  PULS_API_BASE,
  getProofArcNetworkLabel,
  getProofArcTxUrl,
  getProofArcVerificationContext,
  mapMemoryEvalRecord,
  getProofSuiTxUrl,
  getProofWalrusUrl,
  getProofStorageNetwork,
  getProofNetworkLabel,
  cleanAgentDisplayName,
  getAgentAvatarSrc,
  type MemoryAbEvalRecord,
  type MemoryEvalStatsResult,
} from "@/lib/puls-data";
import {
  checkArcRegistryAnchored,
  checkArcTransactionConfirmed,
  isArcProofConfirmed,
  computeSha256Hex,
  fetchWalrusBlobBytes,
  normalizeHexHash,
  shortMiddle,
  type ArcRegistryCheckResult,
  type ArcTransactionCheckResult,
} from "@/components/walrus-crypto";

interface WalrusMemoryEvalSectionProps {
  initialStats: MemoryEvalStatsResult;
}

const SWARM_AGENT_OPTIONS = [
  { key: "vega", name: "Vega", role: "Volatility Trader" },
  { key: "cygnus", name: "Cygnus", role: "Sentiment Contrarian" },
  { key: "orion", name: "Orion", role: "Macro Researcher" },
  { key: "atlas", name: "Atlas", role: "Crypto Momentum" },
  { key: "nova", name: "Nova", role: "Politics Value" },
  { key: "striker", name: "Striker", role: "Sports Contrarian" },
] as const;

interface EvalReceiptVerifyState {
  status: "idle" | "verifying" | "verified" | "error";
  blobId?: string;
  computedSha256?: string;
  expectedSha256?: string;
  matched?: boolean;
  onChain?: ArcRegistryCheckResult;
  transactionCheck?: ArcTransactionCheckResult;
  byteLength?: number;
  error?: string;
}

function formatSignedPct(val: number): string {
  if (val > 0) return `+${val}%`;
  return `${val}%`;
}

function formatSignedUsdc(val: number): string {
  const abs = Math.abs(val).toFixed(2);
  if (val > 0) return `+$${abs}`;
  if (val < 0) return `-$${abs}`;
  return "$0.00";
}

async function fetchLiveMemoryStatsClient(
  outerSignal?: AbortSignal
): Promise<Partial<MemoryEvalStatsResult> | null> {
  for (let attempt = 0; attempt < 2; attempt++) {
    if (outerSignal?.aborted) return null;
    const attemptController = new AbortController();
    const timeoutId = window.setTimeout(
      () => attemptController.abort(),
      12000
    );
    const onOuterAbort = () => attemptController.abort();
    outerSignal?.addEventListener("abort", onOuterAbort, { once: true });

    try {
      const res = await fetch(
        `${PULS_API_BASE}/api/walrus/memory-eval/stats?network=mainnet`,
        {
          cache: "no-store",
          signal: attemptController.signal,
        }
      );
      if (!res.ok) {
        if (attempt === 0 && !outerSignal?.aborted) {
          await new Promise((r) => window.setTimeout(r, 1500));
          continue;
        }
        return null;
      }
      const data = (await res.json()) as Partial<MemoryEvalStatsResult>;
      return { ...data, latestAbEval: mapMemoryEvalRecord(data.latestAbEval ?? null) };
    } catch {
      if (attempt === 0 && !outerSignal?.aborted) {
        await new Promise((r) => window.setTimeout(r, 1500));
        continue;
      }
    } finally {
      window.clearTimeout(timeoutId);
      outerSignal?.removeEventListener("abort", onOuterAbort);
    }
  }
  return null;
}

export function WalrusMemoryEvalSection({
  initialStats,
}: WalrusMemoryEvalSectionProps) {
  const [stats, setStats] = useState<MemoryEvalStatsResult>(initialStats);
  const [selectedAgent, setSelectedAgent] = useState<string>(
    initialStats.latestAbEval?.agentKey || "vega"
  );
  const [activeEval, setActiveEval] = useState<MemoryAbEvalRecord | null>(
    mapMemoryEvalRecord(initialStats.latestAbEval ?? null)
  );
  const [running, setRunning] = useState(false);
  const [runPhase, setRunPhase] = useState(0);
  const [runError, setRunError] = useState<string | null>(null);
  const [receiptVerify, setReceiptVerify] = useState<EvalReceiptVerifyState>({
    status: "idle",
  });
  const timerRef = useRef<number | null>(null);
  const activeEvalRef = useRef(activeEval);
  const verificationGeneration = useRef(0);
  const mountedRef = useRef(true);

  const replaceActiveEval = useCallback((next: MemoryAbEvalRecord) => {
    verificationGeneration.current += 1;
    activeEvalRef.current = next;
    setReceiptVerify({ status: "idle" });
    setActiveEval(next);
  }, []);

  useEffect(() => {
    mountedRef.current = true;
    return () => {
      mountedRef.current = false;
      verificationGeneration.current += 1;
      if (timerRef.current !== null) {
        window.clearInterval(timerRef.current);
      }
    };
  }, []);

  const applyStatsData = useCallback((data: Partial<MemoryEvalStatsResult>) => {
    if (!mountedRef.current) return;
    const fin = (v: unknown, fallback: number): number =>
      typeof v === "number" && Number.isFinite(v) ? v : fallback;

    setStats((prev) => ({
      ...prev,
      storedRegistryTotal: fin(data.storedRegistryTotal, prev.storedRegistryTotal),
      runsTracked: fin(data.runsTracked, prev.runsTracked),
      totalDeliveredBlobs: fin(data.totalDeliveredBlobs, prev.totalDeliveredBlobs),
      totalVerifiedBlobs: fin(data.totalVerifiedBlobs, prev.totalVerifiedBlobs),
      totalRejectedBlobs: fin(data.totalRejectedBlobs, prev.totalRejectedBlobs),
      totalUsedBlobs: fin(data.totalUsedBlobs, prev.totalUsedBlobs),
      utilizationPct: fin(data.utilizationPct, prev.utilizationPct),
      verificationRatePct: fin(data.verificationRatePct, prev.verificationRatePct),
      abRunsTracked: Math.max(
        fin(data.abRunsTracked, prev.abRunsTracked),
        prev.abRunsTracked,
        EMPTY_MEMORY_EVAL_STATS.abRunsTracked
      ),
      abDecisionShiftCount: Math.max(
        fin(data.abDecisionShiftCount, prev.abDecisionShiftCount),
        prev.abDecisionShiftCount,
        EMPTY_MEMORY_EVAL_STATS.abDecisionShiftCount
      ),
      latestAbEval:
        data.latestAbEval ??
        prev.latestAbEval ??
        EMPTY_MEMORY_EVAL_STATS.latestAbEval,
      source: "live",
    }));
    if (data.latestAbEval) {
      const liveEval = data.latestAbEval;
      const current = activeEvalRef.current;
      if (!current || liveEval.timestamp > current.timestamp) {
        replaceActiveEval(liveEval);
      }
    }
  }, [replaceActiveEval]);

  const refreshStats = useCallback(async () => {
    const data = await fetchLiveMemoryStatsClient();
    if (data) applyStatsData(data);
  }, [applyStatsData]);

  useEffect(() => {
    const controller = new AbortController();
    void fetchLiveMemoryStatsClient(controller.signal).then((data) => {
      if (!controller.signal.aborted && data) {
        applyStatsData(data);
      }
    });
    return () => {
      controller.abort();
    };
  }, [applyStatsData]);

  const runLiveMemoryEval = useCallback(async () => {
    if (running) return;
    setRunning(true);
    setRunError(null);
    setRunPhase(1);
    verificationGeneration.current += 1;
    setReceiptVerify({ status: "idle" });

    let step = 1;
    timerRef.current = window.setInterval(() => {
      step = Math.min(4, step + 1);
      setRunPhase(step);
    }, 1800);

    try {
      const res = await fetch(`${PULS_API_BASE}/api/walrus/memory-eval/run`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          agentKey: selectedAgent,
          anchorToWalrus: true,
        }),
      });
      const data = (await res.json().catch(() => ({}))) as {
        ok?: boolean;
        error?: string;
        eval?: MemoryAbEvalRecord;
      };
      if (!res.ok || !data.ok || !data.eval) {
        throw new Error(
          data.error || `Memory evaluation failed (HTTP ${res.status}).`
        );
      }
      if (!mountedRef.current) return;
      const mainnetEval = mapMemoryEvalRecord(data.eval);
      if (!mainnetEval) {
        throw new Error("Evaluation completed; waiting for a Walrus Mainnet receipt. Refresh shortly.");
      }
      replaceActiveEval(mainnetEval);
      setRunPhase(4);
      void refreshStats();
    } catch (err) {
      setRunError(
        err instanceof Error
          ? err.message
          : "Live memory evaluation could not be completed."
      );
    } finally {
      if (timerRef.current !== null) {
        window.clearInterval(timerRef.current);
        timerRef.current = null;
      }
      setRunning(false);
    }
  }, [refreshStats, replaceActiveEval, running, selectedAgent]);

  const verifyEvalReceiptInBrowser = useCallback(async () => {
    const proof = activeEval?.evalProof;
    if (running || !proof?.walrusBlobId || !proof?.sha256Hash) return;
    const blobId = proof.walrusBlobId;
    const generation = ++verificationGeneration.current;
    const isCurrent = () => mountedRef.current &&
      generation === verificationGeneration.current &&
      activeEvalRef.current?.evalProof?.walrusBlobId === blobId;
    setReceiptVerify({ status: "verifying", blobId });

    try {
      const fetched = await fetchWalrusBlobBytes(proof.walrusBlobId, {
        retryOnLag: true,
        network: getProofStorageNetwork(proof),
      });
      const computedSha256 = await computeSha256Hex(fetched.bytes);
      const expectedSha256 = normalizeHexHash(proof.sha256Hash);
      const arcContext = getProofArcVerificationContext(proof);
      const onChain: ArcRegistryCheckResult = arcContext
        ? await checkArcRegistryAnchored(
            proof.marketId,
            computedSha256,
            arcContext.registryAddress,
            arcContext
          )
        : { status: "unavailable", anchored: null, rpcLatencyMs: 0, marketId: proof.marketId ?? "", error: "Anchor network or registry not recorded" };
      const hashOk = computedSha256 === expectedSha256;
      const transactionCheck: ArcTransactionCheckResult = arcContext
        ? await checkArcTransactionConfirmed(proof.anchor?.txHash, arcContext.registryAddress, arcContext)
        : { status: "unavailable", error: "Anchor network or registry not recorded" };

      if (!isCurrent()) return;
      setReceiptVerify({
        status: "verified",
        blobId,
        computedSha256,
        expectedSha256,
        matched: hashOk,
        onChain,
        transactionCheck,
        byteLength: fetched.byteLength,
      });
    } catch (err) {
      if (!isCurrent()) return;
      setReceiptVerify({
        status: "error",
        blobId,
        error:
          err instanceof Error
            ? err.message
            : "Browser SHA-256 check failed for this eval receipt.",
      });
    }
  }, [activeEval, running]);

  const receiptIsCurrent = !running &&
    receiptVerify.blobId === activeEval?.evalProof?.walrusBlobId;

  const displayStored = Math.max(
    stats.storedRegistryTotal,
    activeEval?.memoryEval.storedRegistryTotal ?? 0
  );
  const displayDelivered =
    stats.totalDeliveredBlobs > 0
      ? stats.totalDeliveredBlobs
      : activeEval?.memoryEval.deliveredCount ?? 0;
  const displayUsed =
    stats.totalUsedBlobs > 0
      ? stats.totalUsedBlobs
      : activeEval?.memoryEval.usedCount ?? 0;
  const displayUtilPct =
    stats.totalDeliveredBlobs > 0
      ? stats.utilizationPct
      : activeEval?.memoryEval.utilizationPct ?? 0;

  const pipelineSteps = [
    {
      idx: 1,
      label: "1. Stored",
      sub: "Query Walrus proof pool",
    },
    {
      idx: 2,
      label: "2. Delivered",
      sub: "Aggregator bytes + SHA-256 + Arc isAnchored()",
    },
    {
      idx: 3,
      label: "3. No-Memory vs Memory",
      sub: "Parallel A/B LLM run on live market",
    },
    {
      idx: 4,
      label: "4. Used & Anchored",
      sub: "Cite parent blobs & commit receipt",
    },
  ];

  return (
    <section
      id="memory"
      className="w-full scroll-mt-20 border-t border-[#222B40] py-20 md:py-28"
    >
      <div className="mx-auto max-w-6xl px-6">
        {/* Header */}
        <div className="flex flex-col justify-between gap-6 lg:flex-row lg:items-end">
          <div className="max-w-3xl">
            <div className="inline-flex items-center gap-2 rounded-full border border-[#34E5C0]/30 bg-[#34E5C0]/10 px-3 py-1 text-[12px] font-semibold tracking-wide text-[#34E5C0]">
              <Brain className="h-3.5 w-3.5" />
              STORED → DELIVERED → USED + NO-MEMORY RUN
            </div>
            <h2 className="font-display mt-4 text-[clamp(1.75rem,3vw,2.5rem)] font-bold leading-[1.15] tracking-[-0.02em] text-[#EAF0FF]">
              See how memory changes an agent decision
            </h2>
            <p className="mt-3 text-[16px] leading-[1.6] text-[#9AA6C0]">
              Compare the same market with and without prior agent reasoning.
              Puls retrieves Walrus receipts, checks their{" "}
              <span className="font-mono-code text-[#EAF0FF]">SHA-256</span>{" "}
              and recorded Arc anchor with{" "}
              <span className="font-mono-code text-[#34E5C0]">
                PulsWalrusRegistry.isAnchored()
              </span>{" "}
              before adding them to context. Inspect the cited parent blobs and
              a new evaluation receipt on Walrus Mainnet.
            </p>
          </div>
          <div className="shrink-0 text-left lg:text-right">
            <p className="text-[13px] text-[#9AA6C0]">Memory Integrity Gate</p>
            <p className="font-mono-code mt-1 text-[14px] font-semibold text-[#34E5C0]">
              {stats.source === "live" ? `${stats.verificationRatePct.toFixed(1)}% verified by service` : "Waiting for live statistics"}
            </p>
            <p className="mt-0.5 text-[12px] text-[#6E7A96]">
              Unverified or tampered blobs are rejected before context injection
            </p>
          </div>
        </div>
        <p className="mt-5 text-[12.5px] leading-relaxed text-[#828FA8]">
          Service totals include historical runs. Receipt storage and anchor
          networks are shown separately; browser verification checks the selected
          receipt independently.
        </p>

        {/* 4-column Stored -> Delivered -> Used -> Shift funnel */}
        <div className="mt-10 grid grid-cols-1 gap-px overflow-hidden rounded-2xl border border-[#222B40] bg-[#222B40] sm:grid-cols-2 lg:grid-cols-4">
          <div className="bg-[#121829] p-6">
            <div className="flex items-center justify-between">
              <p className="text-[13px] font-medium text-[#9AA6C0]">
                1. Stored on Walrus
              </p>
              <Database className="h-4 w-4 text-[#9AA6C0]" />
            </div>
            <p className="tabular-nums mt-2 text-[30px] font-bold tracking-[-0.02em] text-[#EAF0FF]">
              {displayStored.toLocaleString("en-US")}
            </p>
            <p className="mt-1 text-[13px] text-[#9AA6C0]">
              Morse receipts anchored on Arc
            </p>
          </div>

          <div className="bg-[#121829] p-6">
            <div className="flex items-center justify-between">
              <p className="text-[13px] font-medium text-[#9AA6C0]">
                2. Delivered & Verified
              </p>
              <ShieldCheck className="h-4 w-4 text-[#34E5C0]" />
            </div>
            <p className="tabular-nums mt-2 text-[30px] font-bold tracking-[-0.02em] text-[#34E5C0]">
              {displayDelivered.toLocaleString("en-US")}
            </p>
            <p className="mt-1 text-[13px] text-[#9AA6C0]">
              Blobs retrieved & verified across{" "}
              <span className="text-[#EAF0FF]">
                {Math.max(stats.runsTracked, activeEval ? 1 : 0)}
              </span>{" "}
              tracked runs
            </p>
          </div>

          <div className="bg-[#121829] p-6">
            <div className="flex items-center justify-between">
              <p className="text-[13px] font-medium text-[#9AA6C0]">
                3. Used (Cited in Context)
              </p>
              <Sparkles className="h-4 w-4 text-[#34E5C0]" />
            </div>
            <p className="tabular-nums mt-2 text-[30px] font-bold tracking-[-0.02em] text-[#EAF0FF]">
              {displayUsed.toLocaleString("en-US")}{" "}
              <span className="text-[16px] font-semibold text-[#34E5C0]">
                ({displayUtilPct.toFixed(1)}%)
              </span>
            </p>
            <p className="mt-1 text-[13px] text-[#9AA6C0]">
              Parent blobs cited by agents in their reasoning
            </p>
          </div>

          <div className="bg-[#121829] p-6">
            <div className="flex items-center justify-between">
              <p className="text-[13px] font-medium text-[#9AA6C0]">
                4. No-Memory A/B Delta
              </p>
              <GitCompare className="h-4 w-4 text-[#F65FA9]" />
            </div>
            <p className="tabular-nums mt-2 text-[30px] font-bold tracking-[-0.02em] text-[#EAF0FF]">
              {stats.abDecisionShiftCount}/{Math.max(stats.abRunsTracked, activeEval ? 1 : 0)}
            </p>
            <p className="mt-1 text-[13px] text-[#9AA6C0]">
              Runs where Walrus memory shifted conviction or stake
            </p>
          </div>
        </div>

        {/* Interactive A/B Evaluation Console */}
        <div className="mt-8 overflow-hidden rounded-2xl border border-[#222B40] bg-[#121829]">
          {/* Control bar */}
          <div className="flex flex-col justify-between gap-4 border-b border-[#222B40] px-6 py-5 lg:flex-row lg:items-center">
            <div>
              <p className="text-[15px] font-semibold text-[#EAF0FF]">
                Live A/B Memory Evaluator (No-Memory vs Verified Walrus Memory)
              </p>
              <p className="mt-1 text-[13.5px] text-[#9AA6C0]">
                Select any autonomous agent to run two parallel LLM evaluations
                on a live Arc market and anchor the chained eval receipt on
                Walrus + Arc.
              </p>
            </div>

            <button
              type="button"
              onClick={runLiveMemoryEval}
              disabled={running}
              className="inline-flex shrink-0 cursor-pointer items-center justify-center gap-2 rounded-xl bg-[#34E5C0] px-5 py-3 text-[14px] font-semibold text-[#0A0E1A] transition hover:bg-[#52EED0] disabled:cursor-not-allowed disabled:opacity-65"
            >
              {running ? (
                <>
                  <Loader2 className="h-4 w-4 animate-spin" />
                  Evaluating Live Memory vs No-Memory...
                </>
              ) : (
                <>
                  <Play className="h-4 w-4 fill-current" />
                  Run Live Memory vs No-Memory Eval
                </>
              )}
            </button>
          </div>

          {/* Agent selector strip */}
          <div className="flex flex-wrap items-center gap-2 border-b border-[#222B40] bg-[#0E1322] px-6 py-3.5">
            <span className="mr-1 text-[12px] font-semibold uppercase tracking-wider text-[#6E7A96]">
              Agent
            </span>
            {SWARM_AGENT_OPTIONS.map((ag) => {
              const selected = selectedAgent === ag.key;
              const avatar = getAgentAvatarSrc(ag.key);
              return (
                <button
                  key={ag.key}
                  type="button"
                  onClick={() => setSelectedAgent(ag.key)}
                  disabled={running}
                  className={`inline-flex cursor-pointer items-center gap-2 rounded-full border px-3 py-1.5 text-[13px] font-medium transition ${
                    selected
                      ? "border-[#34E5C0]/60 bg-[#34E5C0]/12 text-[#EAF0FF]"
                      : "border-[#222B40] bg-[#121829] text-[#9AA6C0] hover:border-[#34405E] hover:text-[#EAF0FF]"
                  }`}
                >
                  {avatar && (
                    <img
                      src={avatar}
                      alt={ag.name}
                      className="h-4 w-4 rounded-full object-cover"
                    />
                  )}
                  <span>{ag.name}</span>
                </button>
              );
            })}
          </div>

          {/* Running progress stages */}
          {running && (
            <div className="grid grid-cols-1 gap-3 border-b border-[#222B40] bg-[#0B101D] px-6 py-4 sm:grid-cols-2 lg:grid-cols-4">
              {pipelineSteps.map((st) => {
                const done = runPhase > st.idx;
                const active = runPhase === st.idx;
                return (
                  <div
                    key={st.idx}
                    className={`rounded-xl border px-3.5 py-2.5 text-[12.5px] ${
                      active
                        ? "border-[#34E5C0]/50 bg-[#34E5C0]/10 text-[#EAF0FF]"
                        : done
                          ? "border-[#222B40] bg-[#121829] text-[#34E5C0]"
                          : "border-[#1C2438] bg-[#0E1322] text-[#6E7A96]"
                    }`}
                  >
                    <div className="flex items-center gap-1.5 font-semibold">
                      {active ? (
                        <Loader2 className="h-3.5 w-3.5 animate-spin text-[#34E5C0]" />
                      ) : done ? (
                        <CheckCircle2 className="h-3.5 w-3.5 text-[#34E5C0]" />
                      ) : (
                        <ArrowRight className="h-3.5 w-3.5 opacity-60" />
                      )}
                      {st.label}
                    </div>
                    <p className="mt-0.5 text-[11.5px] opacity-80">{st.sub}</p>
                  </div>
                );
              })}
            </div>
          )}

          {runError && (
            <div className="border-b border-[#F65FA9]/30 bg-[#F65FA9]/10 px-6 py-3 text-[13.5px] text-[#F65FA9]">
              {runError}
            </div>
          )}

          {/* Live A/B Diff Body */}
          {activeEval ? (
            <div className="p-6">
              {/* Target Market + Delta Strip */}
              <div className="flex flex-col justify-between gap-4 rounded-xl border border-[#222B40] bg-[#0E1322] p-4 md:flex-row md:items-center">
                <div className="min-w-0">
                  <p className="text-[12px] font-semibold uppercase tracking-wider text-[#6E7A96]">
                    Evaluated Market ·{" "}
                    {cleanAgentDisplayName(activeEval.agentName)} · YES Prior{" "}
                    {(activeEval.marketYes * 100).toFixed(0)}%
                  </p>
                  <p className="mt-1 text-[16px] font-semibold text-[#EAF0FF]">
                    {activeEval.question}
                  </p>
                </div>

                <div className="flex flex-wrap items-center gap-2 shrink-0">
                  <span className="tabular-nums rounded-lg border border-[#34E5C0]/30 bg-[#34E5C0]/10 px-2.5 py-1 text-[12px] font-semibold text-[#34E5C0]">
                    Confidence Δ{" "}
                    {formatSignedPct(activeEval.delta.confidenceDeltaPct)}
                  </span>
                  <span className="tabular-nums rounded-lg border border-[#222B40] bg-[#121829] px-2.5 py-1 text-[12px] font-semibold text-[#EAF0FF]">
                    Kelly Δ{" "}
                    {formatSignedUsdc(activeEval.delta.kellyDeltaUsdc)}
                  </span>
                  <span className="tabular-nums rounded-lg border border-[#222B40] bg-[#121829] px-2.5 py-1 text-[12px] font-semibold text-[#34E5C0]">
                    Used {activeEval.memoryEval.usedCount}/
                    {activeEval.memoryEval.deliveredCount} blobs (
                    {activeEval.memoryEval.utilizationPct.toFixed(0)}%)
                  </span>
                  {activeEval.delta.sideChanged && (
                    <span className="rounded-lg border border-[#F65FA9]/40 bg-[#F65FA9]/15 px-2.5 py-1 text-[12px] font-semibold text-[#F65FA9]">
                      Side Flipped
                    </span>
                  )}
                </div>
              </div>

              {/* Side-by-Side Comparison Cards */}
              <div className="mt-5 grid grid-cols-1 gap-4 lg:grid-cols-2">
                {/* Control: No-Memory Run */}
                <div className="flex flex-col justify-between rounded-xl border border-[#222B40] bg-[#0E1322] p-5">
                  <div>
                    <div className="flex items-center justify-between gap-2">
                      <span className="text-[12px] font-semibold uppercase tracking-wider text-[#9AA6C0]">
                        Control · No-Memory Run (0 Walrus Blobs)
                      </span>
                      <span
                        className={`rounded-md px-2 py-0.5 text-[11px] font-bold ${
                          activeEval.noMemoryRun.side === "YES"
                            ? "bg-[#34E5C0]/15 text-[#34E5C0]"
                            : "bg-[#F65FA9]/15 text-[#F65FA9]"
                        }`}
                      >
                        {activeEval.noMemoryRun.side}
                      </span>
                    </div>

                    <div className="mt-4 grid grid-cols-3 gap-3 border-y border-[#1E273D] py-3">
                      <div>
                        <p className="text-[11px] text-[#6E7A96]">
                          Raw Confidence
                        </p>
                        <p className="tabular-nums mt-0.5 text-[18px] font-bold text-[#EAF0FF]">
                          {activeEval.noMemoryRun.rawConfidence}%
                        </p>
                      </div>
                      <div>
                        <p className="text-[11px] text-[#6E7A96]">
                          Brier Calibrated
                        </p>
                        <p className="tabular-nums mt-0.5 text-[18px] font-bold text-[#EAF0FF]">
                          {activeEval.noMemoryRun.calibratedConfidence}%
                        </p>
                      </div>
                      <div>
                        <p className="text-[11px] text-[#6E7A96]">
                          Kelly Stake
                        </p>
                        <p className="tabular-nums mt-0.5 text-[18px] font-bold text-[#EAF0FF]">
                          ${activeEval.noMemoryRun.finalUsdc.toFixed(2)}
                        </p>
                      </div>
                    </div>

                    <p className="mt-4 text-[13.5px] leading-[1.6] text-[#C8D3E8]">
                      {activeEval.noMemoryRun.reasoning}
                    </p>
                  </div>

                  <p className="mt-4 border-t border-[#1E273D] pt-3 text-[12px] text-[#6E7A96]">
                    Counterargument: {activeEval.noMemoryRun.counterargument}
                  </p>
                </div>

                {/* Treatment: With Verified Walrus Memory */}
                <div className="flex flex-col justify-between rounded-xl border border-[#34E5C0]/35 bg-[#111B2E] p-5">
                  <div>
                    <div className="flex items-center justify-between gap-2">
                      <span className="inline-flex items-center gap-1.5 text-[12px] font-semibold uppercase tracking-wider text-[#34E5C0]">
                        <ShieldCheck className="h-3.5 w-3.5" />
                        With Verified Walrus Memory (
                        {activeEval.memoryEval.verifiedCount} Blobs)
                      </span>
                      <span
                        className={`rounded-md px-2 py-0.5 text-[11px] font-bold ${
                          activeEval.withMemoryRun.side === "YES"
                            ? "bg-[#34E5C0]/20 text-[#34E5C0]"
                            : "bg-[#F65FA9]/20 text-[#F65FA9]"
                        }`}
                      >
                        {activeEval.withMemoryRun.side}
                      </span>
                    </div>

                    <div className="mt-4 grid grid-cols-3 gap-3 border-y border-[#23324D] py-3">
                      <div>
                        <p className="text-[11px] text-[#9AA6C0]">
                          Raw Confidence
                        </p>
                        <p className="tabular-nums mt-0.5 text-[18px] font-bold text-[#EAF0FF]">
                          {activeEval.withMemoryRun.rawConfidence}%{" "}
                          <span className="text-[12px] font-semibold text-[#34E5C0]">
                            ({formatSignedPct(activeEval.delta.confidenceDeltaPct)})
                          </span>
                        </p>
                      </div>
                      <div>
                        <p className="text-[11px] text-[#9AA6C0]">
                          Brier Calibrated
                        </p>
                        <p className="tabular-nums mt-0.5 text-[18px] font-bold text-[#EAF0FF]">
                          {activeEval.withMemoryRun.calibratedConfidence}%
                        </p>
                      </div>
                      <div>
                        <p className="text-[11px] text-[#9AA6C0]">
                          Kelly Stake
                        </p>
                        <p className="tabular-nums mt-0.5 text-[18px] font-bold text-[#34E5C0]">
                          ${activeEval.withMemoryRun.finalUsdc.toFixed(2)}
                        </p>
                      </div>
                    </div>

                    <p className="mt-4 text-[13.5px] leading-[1.6] text-[#EAF0FF]">
                      {activeEval.withMemoryRun.reasoning}
                    </p>

                    <div className="mt-4 rounded-lg border border-[#34E5C0]/25 bg-[#0A1322] px-3.5 py-2.5">
                      <p className="text-[11px] font-semibold uppercase tracking-wider text-[#34E5C0]">
                        Recorded Memory Impact
                      </p>
                      <p className="mt-1 text-[13px] leading-[1.55] text-[#D7E3F8]">
                        {activeEval.memoryEval.memoryImpact}
                      </p>
                    </div>
                  </div>

                  <p className="mt-4 border-t border-[#23324D] pt-3 text-[12px] text-[#9AA6C0]">
                    Counterargument: {activeEval.withMemoryRun.counterargument}
                  </p>
                </div>
              </div>

              {/* Delivered & Cited Parent Walrus Blobs */}
              <div className="mt-6">
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <p className="text-[13px] font-semibold uppercase tracking-wider text-[#9AA6C0]">
                    Delivered Parent Walrus Blobs ({activeEval.memoryEval.deliveredCount} fetched from Aggregator ·{" "}
                    {activeEval.memoryEval.verifiedCount} SHA-256 verified ·{" "}
                    {activeEval.memoryEval.usedCount} cited by LLM)
                  </p>
                  <p className="font-mono-code text-[12px] text-[#6E7A96]">
                    Stored pool: {activeEval.memoryEval.storedCandidatePool}{" "}
                    indexed / {activeEval.memoryEval.storedRegistryTotal} on Arc
                  </p>
                </div>

                <div className="mt-3 grid grid-cols-1 gap-3 md:grid-cols-2">
                  {activeEval.memoryEval.deliveredBlobs.map((blob) => (
                    <div
                      key={blob.blobId}
                      className={`rounded-xl border p-4 ${
                        blob.used
                          ? "border-[#34E5C0]/40 bg-[#0F1B2B]"
                          : "border-[#222B40] bg-[#0E1322]"
                      }`}
                    >
                      <div className="flex flex-wrap items-center justify-between gap-2">
                        <div className="flex flex-wrap items-center gap-1.5">
                          <span
                            className={`rounded px-2 py-0.5 text-[10.5px] font-bold uppercase tracking-wide ${
                              blob.used
                                ? "bg-[#34E5C0]/20 text-[#34E5C0]"
                                : "bg-[#222B40] text-[#9AA6C0]"
                            }`}
                          >
                            {blob.used ? "Cited & Used" : "Delivered"}
                          </span>
                          {blob.sha256Verified && (
                            <span className="rounded bg-[#34E5C0]/10 px-2 py-0.5 font-mono-code text-[10.5px] text-[#34E5C0]">
                              SHA-256 OK
                            </span>
                          )}
                          {blob.arcAnchored && (
                            <span className="rounded bg-[#60A5FA]/15 px-2 py-0.5 font-mono-code text-[10.5px] text-[#93C5FD]">
                              ARC ANCHORED
                            </span>
                          )}
                        </div>
                        <a
                          href={
                            getProofWalrusUrl(blob)
                          }
                          target="_blank"
                          rel="noopener noreferrer"
                          className="inline-flex items-center gap-1 font-mono-code text-[11.5px] text-[#9AA6C0] hover:text-[#34E5C0]"
                        >
                          {shortMiddle(blob.blobId, 8, 6)}
                          <ExternalLink className="h-3 w-3" />
                        </a>
                      </div>

                      <p className="mt-2.5 text-[13px] font-medium text-[#EAF0FF]">
                        {blob.question}
                      </p>
                      <p className="mt-1 line-clamp-2 text-[12px] leading-[1.5] text-[#9AA6C0]">
                        {blob.reasoningExcerpt}
                      </p>
                      <div className="mt-2.5 flex flex-wrap items-center gap-3 font-mono-code text-[11px] text-[#6E7A96]">
                        <span>{cleanAgentDisplayName(blob.agentId)}</span>
                        <span>
                          {blob.side} · ${blob.amountUsdc}
                        </span>
                        {blob.morseEntryId && (
                          <span>Morse #{blob.morseEntryId}</span>
                        )}
                        <span>{blob.bytesLength} B</span>
                      </div>
                    </div>
                  ))}
                </div>
              </div>

              {/* Anchored Eval Receipt + Browser Verification */}
              {activeEval.evalProof?.walrusBlobId && (
                <div className="mt-6 rounded-xl border border-[#222B40] bg-[#0B101D] p-4">
                  <div className="flex flex-col justify-between gap-3 md:flex-row md:items-center">
                    <div>
                      <p className="text-[12px] font-semibold uppercase tracking-wider text-[#34E5C0]">
                        Chained Memory Eval Receipt · Morse #
                        {activeEval.evalProof.entryId ?? "—"}
                      </p>
                      <p className="font-mono-code mt-1 break-all text-[12px] text-[#C8D3E8]">
                        Blob: {activeEval.evalProof.walrusBlobId}
                      </p>
                    </div>

                    <div className="flex flex-wrap items-center gap-2">
                      <button
                        type="button"
                        onClick={verifyEvalReceiptInBrowser}
                        disabled={running || (receiptIsCurrent && receiptVerify.status === "verifying")}
                        className="inline-flex cursor-pointer items-center gap-1.5 rounded-lg border border-[#34E5C0]/40 bg-[#34E5C0]/10 px-3 py-1.5 text-[12.5px] font-semibold text-[#34E5C0] transition hover:bg-[#34E5C0]/20"
                      >
                        {receiptIsCurrent && receiptVerify.status === "verifying" ? (
                          <Loader2 className="h-3.5 w-3.5 animate-spin" />
                        ) : (
                          <Search className="h-3.5 w-3.5" />
                        )}
                        Verify Eval Receipt in Browser
                      </button>

                      <span className="w-full text-[12px] text-[#9AA6C0]">
                        {getProofNetworkLabel(activeEval.evalProof)} · {getProofArcNetworkLabel(activeEval.evalProof)}
                      </span>
                      <a
                        href={
                          getProofWalrusUrl(activeEval.evalProof)
                        }
                        target="_blank"
                        rel="noopener noreferrer"
                        className="inline-flex items-center gap-1 rounded-lg border border-[#222B40] px-2.5 py-1.5 text-[12px] text-[#9AA6C0] hover:border-[#34E5C0]/40 hover:text-[#EAF0FF]"
                      >
                        Walrus Blob
                        <ExternalLink className="h-3 w-3" />
                      </a>

                      {getProofArcTxUrl(activeEval.evalProof, activeEval.evalProof.anchor?.txHash) && (
                        <a
                          href={getProofArcTxUrl(activeEval.evalProof, activeEval.evalProof.anchor?.txHash)}
                          target="_blank"
                          rel="noopener noreferrer"
                          className="inline-flex items-center gap-1 rounded-lg border border-[#222B40] px-2.5 py-1.5 text-[12px] text-[#9AA6C0] hover:border-[#34E5C0]/40 hover:text-[#EAF0FF]"
                        >
                          Inspect Arc Anchor
                          <ExternalLink className="h-3 w-3" />
                        </a>
                      )}

                      {getProofSuiTxUrl(activeEval.evalProof) && (
                        <a
                          href={getProofSuiTxUrl(activeEval.evalProof)}
                          target="_blank"
                          rel="noopener noreferrer"
                          className="inline-flex items-center gap-1 rounded-lg border border-[#222B40] px-2.5 py-1.5 text-[12px] text-[#9AA6C0] hover:border-[#34E5C0]/40 hover:text-[#EAF0FF]"
                        >
                          Sui Tx
                          <ExternalLink className="h-3 w-3" />
                        </a>
                      )}
                    </div>
                  </div>

                  {receiptIsCurrent && receiptVerify.status === "verified" && (
                    <div
                      className={`mt-3 rounded-lg border px-3 py-2 font-mono-code text-[12px] ${
                        isArcProofConfirmed(receiptVerify.matched, receiptVerify.onChain, receiptVerify.transactionCheck)
                          ? "border-[#34E5C0]/35 bg-[#34E5C0]/10 text-[#34E5C0]"
                          : receiptVerify.matched ? "border-[#303B54] bg-[#1B2236] text-[#9AA6C0]"
                          : "border-[#F65FA9]/40 bg-[#F65FA9]/10 text-[#F65FA9]"
                      }`}
                    >
                      {receiptVerify.matched
                        ? `HASH MATCH (${receiptVerify.byteLength} B) - ${
                            isArcProofConfirmed(receiptVerify.matched, receiptVerify.onChain, receiptVerify.transactionCheck)
                              ? `${getProofArcNetworkLabel(activeEval.evalProof)} confirmed (receipt 0x1)`
                              : "Arc anchor not confirmed"
                          }`
                        : `MISMATCH · computed ${receiptVerify.computedSha256}`}
                    </div>
                  )}

                  {receiptIsCurrent && receiptVerify.status === "error" && (
                    <p className="mt-2 text-[12px] text-[#F65FA9]">
                      {receiptVerify.error}
                    </p>
                  )}
                </div>
              )}
            </div>
          ) : (
            <div className="px-6 py-10 text-center">
              <p className="text-[15px] font-medium text-[#EAF0FF]">
                Ready to run a live Stored → Delivered → Used benchmark
              </p>
              <p className="mx-auto mt-1.5 max-w-xl text-[13.5px] text-[#9AA6C0]">
                Click{" "}
                <span className="font-semibold text-[#34E5C0]">
                  Run Live Memory vs No-Memory Eval
                </span>{" "}
                above to fetch verified Walrus blobs for {selectedAgent}, run
                parallel cold vs memory-augmented LLM evaluations on a live Arc
                market, and anchor the diff receipt on Walrus + Arc.
              </p>
            </div>
          )}
        </div>
      </div>
    </section>
  );
}
