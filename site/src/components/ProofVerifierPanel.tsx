/* eslint-disable @next/next/no-img-element */
"use client";

import { useCallback, useEffect, useRef, useState } from "react";
import {
  Activity,
  CheckCircle2,
  ExternalLink,
  FlaskConical,
  Loader2,
  Play,
  RotateCcw,
  ShieldAlert,
  ShieldCheck,
} from "lucide-react";
import {
  ARCSCAN_BASE,
  MORSE_PUBLICATION_SLUG,
  PULS_API_BASE,
  PULS_WALRUS_REGISTRY_ADDRESS,
  cleanAgentDisplayName,
  getAgentAvatarSrc,
  getProofNetworkLabel,
  getProofStorageNetwork,
  getProofSuiTxUrl,
  getProofWalrusUrl,
  type ProofNetworkMetadata,
  type ProofFeedResult,
  type WalrusProofItem,
} from "@/lib/puls-data";
import { DemoVideoModal } from "@/components/DemoVideoModal";
import {
  checkArcRegistryAnchored,
  checkArcTransactionConfirmed,
  computeSha256Hex,
  decodeBlobPayload,
  fetchWalrusBlobBytes,
  normalizeHexHash,
  isArcProofConfirmed,
  shortMiddle,
  tamperSingleByte,
  type ArcRegistryCheckResult,
  type ArcTransactionCheckResult,
} from "@/components/walrus-crypto";

interface ProofVerifierPanelProps {
  initialFeed: ProofFeedResult;
}

interface VerificationState {
  status: "idle" | "verifying" | "verified" | "error";
  blobId: string;
  marketId?: string;
  anchorTxHash?: string | null;
  originalBytes?: ArrayBuffer;
  computedSha256?: string;
  expectedSha256?: string;
  matched?: boolean;
  onChainCheck?: ArcRegistryCheckResult;
  transactionCheck?: ArcTransactionCheckResult;
  tampered?: {
    byteOffset: number;
    originalChar: string;
    tamperedChar: string;
  } | null;
  tamperBusy?: boolean;
  byteLength?: number;
  upstream?: string | null;
  prettyJson?: string;
  schema?: string;
  parentMemoryBlobs?: Array<{
    blobId: string;
    morseEntryId?: string;
    used?: boolean;
  }>;
  error?: string;
}

interface DemoBetApiResponse {
  ok?: boolean;
  error?: string;
  bet?: {
    side?: string;
    amountUsdc?: string;
    amountUnits?: string;
    betTxHash?: string;
    marketAddress?: string;
  };
  proof?: ProofNetworkMetadata & {
    marketId?: string;
    slug?: string;
    collection?: string;
    proofType?: number;
    sha256Hash?: string;
    bytesLength?: number;
    entryId?: string;
    suiTxDigest?: string | null;
    walrusBlobId?: string;
    walrusViewUrl?: string;
    anchor?: {
      txHash?: string;
      blockNumber?: number | string;
    } | null;
  };
  payload?: Record<string, unknown>;
  explorers?: {
    arcBetTx?: string;
    arcAnchorTx?: string | null;
    suiTx?: string | null;
    walrusBlob?: string;
  };
}

interface DemoStageItem {
  key: "bet" | "morse" | "walrus" | "anchor";
  label: string;
  detail: string;
  state: "pending" | "active" | "done" | "skipped" | "error";
}

function isEvmTxHash(value?: string | null): value is string {
  return typeof value === "string" && /^0x[0-9a-fA-F]{64}$/.test(value.trim());
}

export function ProofVerifierPanel({ initialFeed }: ProofVerifierPanelProps) {
  const [proofs, setProofs] = useState<WalrusProofItem[]>(initialFeed.proofs);
  const [totalProofs, setTotalProofs] = useState<number>(initialFeed.totalProofs);
  const [selectedId, setSelectedId] = useState<string>(
    initialFeed.proofs[0]?.id ?? ""
  );
  const [verification, setVerification] = useState<VerificationState>({
    status: "idle",
    blobId: initialFeed.proofs[0]?.blobId ?? "",
  });

  const [demoRunning, setDemoRunning] = useState(false);
  const [demoPhase, setDemoPhase] = useState<number>(0);
  const [demoError, setDemoError] = useState<string | null>(null);
  const [demoResult, setDemoResult] = useState<DemoBetApiResponse | null>(null);
  const [videoModalOpen, setVideoModalOpen] = useState(false);

  const stageTimerRef = useRef<number | null>(null);
  const verificationRequestRef = useRef(0);

  useEffect(() => {
    return () => {
      verificationRequestRef.current += 1;
      if (stageTimerRef.current !== null) {
        window.clearInterval(stageTimerRef.current);
      }
    };
  }, []);

  const selectedProof =
    proofs.find((p) => p.id === selectedId) ?? proofs[0] ?? null;

  const verifyProof = useCallback(
    async (proof: WalrusProofItem, options?: { retryOnLag?: boolean }) => {
      const requestId = ++verificationRequestRef.current;
      if (!proof.sha256Hash) {
        setVerification({
          status: "error",
          blobId: proof.blobId,
          error:
            "This proof item has no committed SHA-256 hash in the feed, so browser comparison is disabled.",
        });
        return;
      }

      setSelectedId(proof.id);
      setVerification({
        status: "verifying",
        blobId: proof.blobId,
        marketId: proof.marketId,
        expectedSha256: normalizeHexHash(proof.sha256Hash),
        tampered: null,
      });

      try {
        const fetched = await fetchWalrusBlobBytes(proof.blobId, {
          retryOnLag: options?.retryOnLag ?? false,
          network: getProofStorageNetwork(proof),
        });
        const computedSha256 = await computeSha256Hex(fetched.bytes);
        const expectedSha256 = normalizeHexHash(proof.sha256Hash);
        const decoded = decodeBlobPayload(fetched.bytes);
        const schema =
          decoded.parsed && typeof decoded.parsed.schema === "string"
            ? decoded.parsed.schema
            : undefined;
        const rawParents =
          decoded.parsed && Array.isArray(decoded.parsed.parentMemoryBlobs)
            ? decoded.parsed.parentMemoryBlobs
            : [];
        const parentMemoryBlobs = rawParents
          .filter(
            (item): item is Record<string, unknown> =>
              Boolean(item) && typeof item === "object"
          )
          .map((item) => ({
            blobId: typeof item.blobId === "string" ? item.blobId : "",
            morseEntryId:
              typeof item.morseEntryId === "string"
                ? item.morseEntryId
                : undefined,
            used: item.used === true,
          }))
          .filter((item) => item.blobId.length > 0);
        const [onChainCheck, transactionCheck] = await Promise.all([
          checkArcRegistryAnchored(
            proof.marketId,
            computedSha256,
            initialFeed.registryAddress || PULS_WALRUS_REGISTRY_ADDRESS
          ),
          checkArcTransactionConfirmed(
            proof.anchorTxHash,
            initialFeed.registryAddress || PULS_WALRUS_REGISTRY_ADDRESS
          ),
        ]);
        const hashMatches = computedSha256 === expectedSha256;

        if (requestId !== verificationRequestRef.current) return;
        setVerification({
          status: "verified",
          blobId: proof.blobId,
          marketId: proof.marketId,
          anchorTxHash: proof.anchorTxHash,
          originalBytes: fetched.bytes,
          computedSha256,
          expectedSha256,
          matched: hashMatches,
          onChainCheck,
          transactionCheck,
          tampered: null,
          tamperBusy: false,
          byteLength: fetched.byteLength,
          upstream: fetched.upstream,
          prettyJson: decoded.prettyJson,
          schema,
          parentMemoryBlobs:
            parentMemoryBlobs.length > 0 ? parentMemoryBlobs : undefined,
        });
      } catch (err) {
        if (requestId !== verificationRequestRef.current) return;
        setVerification({
          status: "error",
          blobId: proof.blobId,
          marketId: proof.marketId,
          expectedSha256: normalizeHexHash(proof.sha256Hash),
          error:
            err instanceof Error
              ? err.message
              : "Failed to verify Walrus blob in browser.",
        });
      }
    },
    [initialFeed.registryAddress]
  );

  const toggleTamperSimulation = useCallback(async () => {
    if (
      verification.status !== "verified" ||
      !verification.originalBytes ||
      !verification.expectedSha256 ||
      verification.tamperBusy
    ) {
      return;
    }

    const registryAddr =
      initialFeed.registryAddress || PULS_WALRUS_REGISTRY_ADDRESS;
    const isRestoring = Boolean(verification.tampered);
    const requestId = ++verificationRequestRef.current;

    setVerification((prev) => ({ ...prev, tamperBusy: true }));

    try {
      let targetBytes = verification.originalBytes;
      let nextTampered: VerificationState["tampered"] = null;

      if (!isRestoring) {
        const mutated = tamperSingleByte(verification.originalBytes);
        targetBytes = mutated.tamperedBytes;
        nextTampered = {
          byteOffset: mutated.byteOffset,
          originalChar: mutated.originalChar,
          tamperedChar: mutated.tamperedChar,
        };
      }

      const computedSha256 = await computeSha256Hex(targetBytes);
      const decoded = decodeBlobPayload(targetBytes);
      const [onChainCheck, transactionCheck] = await Promise.all([
        checkArcRegistryAnchored(
          verification.marketId,
          computedSha256,
          registryAddr
        ),
        checkArcTransactionConfirmed(verification.anchorTxHash, registryAddr),
      ]);
      const hashMatches = computedSha256 === verification.expectedSha256;

      if (requestId !== verificationRequestRef.current) return;
      setVerification((prev) => ({
        ...prev,
        computedSha256,
        matched: hashMatches,
        onChainCheck,
        transactionCheck,
        tampered: nextTampered,
        tamperBusy: false,
        prettyJson: decoded.prettyJson,
      }));
    } catch {
      if (requestId !== verificationRequestRef.current) return;
      setVerification((prev) => ({ ...prev, tamperBusy: false }));
    }
  }, [initialFeed.registryAddress, verification]);

  const runLiveAgentBet = async () => {
    if (demoRunning) return;

    setDemoRunning(true);
    setDemoError(null);
    setDemoResult(null);
    setDemoPhase(1);

    if (stageTimerRef.current !== null) {
      window.clearInterval(stageTimerRef.current);
    }
    stageTimerRef.current = window.setInterval(() => {
      setDemoPhase((prev) => (prev < 3 ? prev + 1 : prev));
    }, 4500);

    try {
      const controller = new AbortController();
      const timeoutId = window.setTimeout(() => controller.abort(), 95000);

      const res = await fetch(`${PULS_API_BASE}/api/demo/run-agent-bet`, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
        },
        body: JSON.stringify({}),
        signal: controller.signal,
      }).finally(() => window.clearTimeout(timeoutId));

      if (stageTimerRef.current !== null) {
        window.clearInterval(stageTimerRef.current);
        stageTimerRef.current = null;
      }

      if (res.status === 429) {
        const resetHeader = res.headers.get("ratelimit-reset");
        const resetSec = resetHeader ? Number.parseInt(resetHeader, 10) : NaN;
        const waitText =
          Number.isFinite(resetSec) && resetSec > 0
            ? `Try again in ${resetSec} seconds.`
            : "Please wait a moment before triggering another live demo bet.";
        setDemoError(`Demo rate limit reached (HTTP 429). ${waitText}`);
        setDemoPhase(0);
        return;
      }

      const rawText = await res.text();
      let parsed: DemoBetApiResponse = {};
      try {
        parsed = rawText ? (JSON.parse(rawText) as DemoBetApiResponse) : {};
      } catch {
        parsed = { error: rawText.slice(0, 220) };
      }

      const proof = parsed.proof;
      const walrusBlobId = proof?.walrusBlobId?.trim() ?? "";

      if (!res.ok || !parsed.ok || !proof || !walrusBlobId) {
        const reason =
          parsed.error ||
          `Live agent bet request returned HTTP ${res.status}.`;
        setDemoError(reason);
        setDemoPhase(0);
        return;
      }

      setDemoPhase(4);
      setDemoResult(parsed);

      const bet = parsed.bet;
      const anchorTxHash = proof.anchor?.txHash ?? null;
      const betTxHash = bet?.betTxHash ?? "";
      const newProofItem: WalrusProofItem = {
        id: `demo-${proof.entryId ?? Date.now()}`,
        blobId: walrusBlobId,
        walrusViewUrl:
          getProofWalrusUrl({ ...proof, blobId: walrusBlobId }),
        marketId: proof.marketId ?? "1",
        marketSlug: proof.slug ?? "live-agent-demo",
        question:
          typeof parsed.payload?.reasoning === "string"
            ? parsed.payload.reasoning
            : `Live Demo Bet (${bet?.side ?? "YES"} $${bet?.amountUsdc ?? "0.10"} USDC)`,
        actor:
          typeof parsed.payload?.agentId === "string"
            ? parsed.payload.agentId
            : "Puls Demo Agent",
        side:
          String(bet?.side ?? "YES").toUpperCase() === "NO" ? "NO" : "YES",
        amountUsdc: String(bet?.amountUsdc ?? "0.10"),
        txHash: anchorTxHash ?? betTxHash,
        morseEntryId: proof.entryId,
        timestamp: proof.entryId ? `Morse #${proof.entryId}` : "Live Demo",
        collection: proof.collection ?? "trade-proofs",
        proofType: proof.proofType ?? 1,
        sha256Hash: proof.sha256Hash,
        bytesLength: proof.bytesLength,
        suiTxDigest: proof.suiTxDigest ?? undefined,
        anchorTxHash,
        betTxHash: betTxHash || undefined,
        suiNetwork: proof.suiNetwork,
        walrusNetwork: proof.walrusNetwork,
        suiscanTxUrl: proof.suiscanTxUrl ?? parsed.explorers?.suiTx ?? undefined,
      };

      setProofs((prev) => [newProofItem, ...prev.slice(0, 7)]);
      setTotalProofs((prev) => prev + 1);
      setSelectedId(newProofItem.id);

      // Immediately verify downloaded Walrus bytes in browser with brief lag retries
      await verifyProof(newProofItem, { retryOnLag: true });
    } catch (err) {
      if (stageTimerRef.current !== null) {
        window.clearInterval(stageTimerRef.current);
        stageTimerRef.current = null;
      }
      const message =
        err instanceof Error && err.name === "AbortError"
          ? "Live demo request timed out waiting for Arc + Walrus confirmation."
          : err instanceof Error
            ? `Unable to reach demo endpoint (${err.message}).`
            : "Unable to complete live agent bet.";
      setDemoError(message);
      setDemoPhase(0);
    } finally {
      setDemoRunning(false);
    }
  };

  const stages: DemoStageItem[] = [
    {
      key: "bet",
      label: "Arc Testnet USDC Bet",
      detail: demoResult?.bet?.betTxHash
        ? `${demoResult.bet.side ?? "YES"} · $${demoResult.bet.amountUsdc ?? "0.10"} USDC`
        : "Chain 5042002 execution",
      state: demoResult
        ? "done"
        : demoRunning && demoPhase === 1
          ? "active"
          : demoRunning && demoPhase > 1
            ? "done"
            : demoError
              ? "error"
              : "pending",
    },
    {
      key: "morse",
      label: `Morse / Sui ${demoResult?.proof?.suiNetwork === "mainnet" ? "Mainnet" : demoResult?.proof?.suiNetwork === "testnet" ? "Testnet" : "Entry"}`,
      detail: demoResult?.proof?.entryId
        ? `Entry #${demoResult.proof.entryId} (${initialFeed.publicationSlug})`
        : `Publication ${initialFeed.publicationSlug}`,
      state: demoResult?.proof?.entryId
        ? "done"
        : demoRunning && demoPhase === 2
          ? "active"
          : demoRunning && demoPhase > 2
            ? "done"
            : "pending",
    },
    {
      key: "walrus",
      label: `Walrus ${demoResult?.proof?.walrusNetwork === "mainnet" ? "Mainnet" : demoResult?.proof?.walrusNetwork === "testnet" ? "Testnet" : "Receipt"}`,
      detail: demoResult?.proof?.walrusBlobId
        ? shortMiddle(demoResult.proof.walrusBlobId, 8, 6)
        : "Content-addressed JSON",
      state: demoResult?.proof?.walrusBlobId
        ? "done"
        : demoRunning && demoPhase >= 3
          ? "active"
          : "pending",
    },
    {
      key: "anchor",
      label: "Arc Testnet Registry Anchor",
      detail: demoResult
        ? demoResult.proof?.anchor?.txHash
          ? verification.blobId === demoResult.proof.walrusBlobId && isArcProofConfirmed(verification.matched, verification.onChainCheck, verification.transactionCheck)
            ? `Confirmed · ${shortMiddle(demoResult.proof.anchor.txHash, 8, 6)}`
            : "Anchor submitted · confirmation not established"
          : "Anchor skipped (Walrus + Sui ready)"
        : "PulsWalrusRegistry",
      state: demoResult
        ? demoResult.proof?.anchor?.txHash
          ? verification.blobId === demoResult.proof.walrusBlobId &&
            isArcProofConfirmed(verification.matched, verification.onChainCheck, verification.transactionCheck)
            ? "done"
            : "pending"
          : "skipped"
        : "pending",
    },
  ];

  const activeAnchorTx = isEvmTxHash(selectedProof?.anchorTxHash)
    ? selectedProof.anchorTxHash
    : null;

  const activeBetTx = isEvmTxHash(selectedProof?.betTxHash)
    ? selectedProof.betTxHash
    : null;
  const arcConfirmed = !verification.tamperBusy && isArcProofConfirmed(
    verification.matched,
    verification.onChainCheck,
    verification.transactionCheck
  );
  const selectedSuiTxUrl = selectedProof ? getProofSuiTxUrl(selectedProof) : undefined;

  return (
    <div id="proofs" className="mt-16 scroll-mt-20">
      <div className="flex flex-col justify-between gap-4 md:flex-row md:items-end">
        <div>
          <h2 className="font-display text-[clamp(1.75rem,3vw,2.5rem)] font-bold leading-[1.15] tracking-[-0.02em] text-[#EAF0FF]">
            Verifiable proofs anchored on Walrus
          </h2>
          <p className="mt-3 max-w-[64ch] text-[16px] leading-[1.6] text-[#9AA6C0]">
            Agent trade receipts are stored on Walrus via Morse. Recorded Arc anchors commit their SHA-256 in{" "}
            <span className="font-mono-code text-[14px] text-[#EAF0FF]">
              PulsWalrusRegistry
            </span>{" "}
            on Arc Testnet (5042002). Each receipt records its Sui and Walrus networks. Select any proof or trigger a live testnet bet to verify
            the bytes locally in your browser.
          </p>
        </div>

        <div className="flex flex-wrap items-center gap-3">
          <button
            type="button"
            onClick={() => setVideoModalOpen(true)}
            className="surface-transition inline-flex items-center gap-2 rounded-lg border border-[#303B54] bg-[#1B2236] px-4 py-2.5 text-[14px] font-medium text-[#EAF0FF] hover:border-[#34E5C0]"
          >
            <Play className="h-3.5 w-3.5 text-[#34E5C0]" aria-hidden="true" />
            <span>Watch Judge Demo</span>
          </button>
          <a
            href={`${ARCSCAN_BASE}/address/${initialFeed.registryAddress || PULS_WALRUS_REGISTRY_ADDRESS}`}
            target="_blank"
            rel="noopener noreferrer"
            className="surface-transition inline-flex items-center gap-1.5 rounded-lg border border-[#303B54] bg-[#1B2236] px-4 py-2.5 text-[14px] font-medium text-[#EAF0FF] hover:border-[#34E5C0]"
          >
            <span>Inspect Registry</span>
            <ExternalLink className="h-3.5 w-3.5 text-[#9AA6C0]" aria-hidden="true" />
          </a>
        </div>
      </div>

      {/* Registry Metadata Strip + 1-Click Live Agent Bet Runner */}
      <div className="mt-8 overflow-hidden rounded-2xl border border-[#222B40] bg-[#121829]">
        <div className="flex flex-col justify-between gap-5 border-b border-[#222B40] p-6 lg:flex-row lg:items-center">
          <div className="grid grid-cols-1 gap-4 sm:grid-cols-3 sm:gap-8">
            <div>
              <p className="text-[13px] text-[#9AA6C0]">On-chain proof count</p>
              <p className="tabular-nums mt-1 text-[22px] font-bold text-[#EAF0FF]">
                {totalProofs.toLocaleString("en-US")}
              </p>
            </div>
            <div>
              <p className="text-[13px] text-[#9AA6C0]">PulsWalrusRegistry</p>
              <a
                href={`${ARCSCAN_BASE}/address/${initialFeed.registryAddress || PULS_WALRUS_REGISTRY_ADDRESS}`}
                target="_blank"
                rel="noopener noreferrer"
                className="font-mono-code surface-transition mt-1 inline-block text-[13.5px] text-[#34E5C0] hover:underline"
              >
                {shortMiddle(
                  initialFeed.registryAddress || PULS_WALRUS_REGISTRY_ADDRESS,
                  10,
                  8
                )}
              </a>
            </div>
            <div>
              <p className="text-[13px] text-[#9AA6C0]">Morse publication</p>
              <p className="font-mono-code mt-1 text-[13.5px] text-[#EAF0FF]">
                {initialFeed.publicationSlug || MORSE_PUBLICATION_SLUG}
              </p>
            </div>
          </div>

          <div className="flex flex-col items-start gap-2 sm:flex-row sm:items-center">
            <button
              type="button"
              onClick={runLiveAgentBet}
              disabled={demoRunning}
              className="cta-neon inline-flex items-center gap-2 rounded-xl bg-[#34E5C0] px-5 py-3 text-[14px] font-semibold text-[#0A0E1A] hover:bg-[#52EBD0] disabled:cursor-not-allowed disabled:opacity-65"
            >
              {demoRunning ? (
                <>
                  <Loader2 className="h-4 w-4 animate-spin" aria-hidden="true" />
                  <span>Executing Arc + Walrus Bet...</span>
                </>
              ) : (
                <>
                  <Activity className="h-4 w-4" aria-hidden="true" />
                  <span>Run Live Agent Bet</span>
                </>
              )}
            </button>
          </div>
        </div>

        {/* 4-Stage Pipeline Progress (visible during or after a live demo run) */}
        {(demoRunning || demoResult || demoError) && (
          <div className="border-b border-[#222B40] bg-[#0A0E1A]/50">
            <div className="grid grid-cols-1 divide-y divide-[#222B40] sm:grid-cols-2 sm:divide-x sm:divide-y-0 lg:grid-cols-4">
              {stages.map((stage) => (
                <div key={stage.key} className="px-5 py-4">
                  <div className="flex items-center justify-between gap-2">
                    <span className="text-[13px] font-semibold text-[#EAF0FF]">
                      {stage.label}
                    </span>
                    {stage.state === "active" ? (
                      <Loader2
                        className="h-4 w-4 animate-spin text-[#34E5C0]"
                        aria-hidden="true"
                      />
                    ) : stage.state === "done" ? (
                      <CheckCircle2
                        className="h-4 w-4 text-[#34E5C0]"
                        aria-hidden="true"
                      />
                    ) : stage.state === "error" ? (
                      <ShieldAlert
                        className="h-4 w-4 text-[#F87171]"
                        aria-hidden="true"
                      />
                    ) : (
                      <span className="h-2 w-2 rounded-full bg-[#303B54]" />
                    )}
                  </div>
                  <p
                    className={`font-mono-code mt-1.5 text-[12.5px] ${
                      stage.state === "done"
                        ? "text-[#34E5C0]"
                        : stage.state === "skipped"
                          ? "text-[#9AA6C0]"
                          : "text-[#828FA8]"
                    }`}
                  >
                    {stage.detail}
                  </p>
                </div>
              ))}
            </div>

            {demoResult?.explorers && (
              <div className="flex flex-wrap items-center gap-x-6 gap-y-2 border-t border-[#222B40] px-5 py-3 text-[13px] text-[#9AA6C0]">
                {demoResult.explorers.arcBetTx && (
                  <a
                    href={demoResult.explorers.arcBetTx}
                    target="_blank"
                    rel="noopener noreferrer"
                    className="surface-transition inline-flex items-center gap-1 text-[#34E5C0] hover:underline"
                  >
                    <span>Arc Bet Tx</span>
                    <ExternalLink className="h-3 w-3" aria-hidden="true" />
                  </a>
                )}
                {demoResult.explorers.suiTx && (
                  <a
                    href={demoResult.explorers.suiTx}
                    target="_blank"
                    rel="noopener noreferrer"
                    className="surface-transition inline-flex items-center gap-1 text-[#34E5C0] hover:underline"
                  >
                    <span>Sui Receipt Tx</span>
                    <ExternalLink className="h-3 w-3" aria-hidden="true" />
                  </a>
                )}
                {demoResult.explorers.walrusBlob && (
                  <a
                    href={demoResult.explorers.walrusBlob}
                    target="_blank"
                    rel="noopener noreferrer"
                    className="surface-transition inline-flex items-center gap-1 text-[#34E5C0] hover:underline"
                  >
                    <span>Walrus Aggregator Blob</span>
                    <ExternalLink className="h-3 w-3" aria-hidden="true" />
                  </a>
                )}
                {demoResult.explorers.arcAnchorTx ? (
                  <a
                    href={demoResult.explorers.arcAnchorTx}
                    target="_blank"
                    rel="noopener noreferrer"
                    className="surface-transition inline-flex items-center gap-1 text-[#34E5C0] hover:underline"
                  >
                    <span>Arc Anchor Tx</span>
                    <ExternalLink className="h-3 w-3" aria-hidden="true" />
                  </a>
                ) : (
                  <span className="text-[#9AA6C0]">
                    Arc Testnet anchor: not recorded on this run
                  </span>
                )}
              </div>
            )}

            {demoError && (
              <div
                role="alert"
                className="border-t border-[#222B40] bg-[#1B2236]/50 px-5 py-3 text-[13.5px] text-[#F87171]"
              >
                {demoError}
              </div>
            )}
          </div>
        )}

        {/* Split Layout: Live Proof Feed (Left) + Browser WebCrypto Verifier (Right) */}
        <div className="grid grid-cols-1 divide-y divide-[#222B40] lg:grid-cols-12 lg:divide-x lg:divide-y-0">
          {/* Proof Feed Table */}
          <div className="no-scrollbar overflow-x-auto lg:col-span-7">
            <table className="w-full border-collapse text-left">
              <thead>
                <tr className="border-b border-[#222B40] text-[12.5px] font-medium text-[#9AA6C0]">
                  <th className="py-3 pl-3 pr-1 sm:pl-5 sm:pr-3">Actor</th>
                  <th className="hidden px-3 py-3 sm:table-cell">Market / Receipt</th>
                  <th className="px-1 py-3 whitespace-nowrap sm:px-3">Position</th>
                  <th className="hidden px-3 py-3 xl:table-cell">Walrus Blob</th>
                  <th className="py-3 pl-1 pr-3 text-right sm:w-[96px] sm:pl-3 sm:pr-5">Action</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-[#222B40] text-[13.5px]">
                {proofs.map((proof) => {
                  const isSelected = selectedProof?.id === proof.id;
                  const canVerify = Boolean(proof.sha256Hash);
                  const isVerifyingRow =
                    verification.status === "verifying" &&
                    verification.blobId === proof.blobId;
                  const actorName = cleanAgentDisplayName(proof.actor) || proof.actor;
                  const actorAvatar = getAgentAvatarSrc(actorName);

                  return (
                    <tr
                      key={proof.id}
                      tabIndex={0}
                      aria-selected={isSelected}
                      onClick={() => setSelectedId(proof.id)}
                      onKeyDown={(e) => {
                        if (e.key === "Enter" || e.key === " ") {
                          e.preventDefault();
                          setSelectedId(proof.id);
                        }
                      }}
                      className={`surface-transition cursor-pointer focus-visible:outline-2 focus-visible:outline-offset-[-2px] focus-visible:outline-[#34E5C0] ${
                        isSelected
                          ? "bg-[#1B2236]"
                          : "hover:bg-[#1B2236]/50"
                      }`}
                    >
                      <td className="py-3 pl-3 pr-1 font-semibold text-[#EAF0FF] sm:pl-5 sm:pr-3">
                        <div className="flex items-center gap-2">
                          {actorAvatar ? (
                            <img
                              src={actorAvatar}
                              alt={actorName}
                              width={20}
                              height={20}
                              className="h-5 w-5 shrink-0 rounded-md border border-[#303B54] object-cover"
                            />
                          ) : null}
                          <span className="truncate">{actorName}</span>
                        </div>
                        <div className="font-mono-code mt-0.5 text-[11.5px] font-normal text-[#9AA6C0]">
                          {proof.timestamp}
                        </div>
                        <div className="mt-1 max-w-[125px] truncate text-[11.5px] font-normal text-[#9AA6C0] sm:hidden">
                          {proof.question ?? proof.marketSlug}
                        </div>
                      </td>
                      <td
                        className="hidden max-w-[165px] truncate px-3 py-3 text-[#9AA6C0] sm:table-cell xl:max-w-[195px]"
                        title={proof.question ?? proof.marketSlug}
                      >
                        {proof.question ?? proof.marketSlug}
                      </td>
                      <td className="tabular-nums whitespace-nowrap px-1 py-3 text-[12.5px] sm:px-3 sm:text-[13.5px]">
                        <span
                          className={
                            proof.side === "YES"
                              ? "font-semibold text-[#2DD4BF]"
                              : "font-semibold text-[#F87171]"
                          }
                        >
                          {proof.side} · ${proof.amountUsdc}
                        </span>
                      </td>
                      <td className="font-mono-code hidden whitespace-nowrap px-3 py-3 text-[12px] text-[#9AA6C0] xl:table-cell">
                        {shortMiddle(proof.blobId, 6, 4)}
                      </td>
                      <td className="whitespace-nowrap py-3 pl-1 pr-3 text-right sm:pl-3 sm:pr-5">
                        <button
                          type="button"
                          disabled={!canVerify || isVerifyingRow}
                          onClick={(e) => {
                            e.stopPropagation();
                            void verifyProof(proof);
                          }}
                          className="surface-transition inline-flex shrink-0 items-center gap-1 rounded-lg border border-[#303B54] bg-[#0A0E1A] px-2 py-1 text-[12px] font-medium text-[#EAF0FF] hover:border-[#34E5C0] disabled:cursor-not-allowed disabled:opacity-45 sm:gap-1.5 sm:px-2.5 sm:py-1.5 sm:text-[12.5px]"
                        >
                          {isVerifyingRow ? (
                            <Loader2
                              className="h-3.5 w-3.5 animate-spin text-[#34E5C0]"
                              aria-hidden="true"
                            />
                          ) : (
                            <Activity
                              className="h-3.5 w-3.5 text-[#9AA6C0]"
                              aria-hidden="true"
                            />
                          )}
                          <span>Verify</span>
                        </button>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>

          {/* Browser-Side WebCrypto SHA-256 Inspector */}
          <div className="flex flex-col justify-between p-6 lg:col-span-5">
            {selectedProof ? (
              <div>
                <div className="flex items-start justify-between gap-3">
                  <div>
                    <p className="text-[13px] font-medium text-[#9AA6C0]">
                      Browser WebCrypto SHA-256 Inspector
                    </p>
                    <h3 className="mt-1 text-[16px] font-semibold text-[#EAF0FF]">
                      {cleanAgentDisplayName(selectedProof.actor) || selectedProof.actor} · {selectedProof.timestamp}
                    </h3>
                  </div>

                  {verification.status === "verified" &&
                  verification.blobId === selectedProof.blobId ? (
                    <span
                      className={`inline-flex items-center gap-1.5 rounded-md border px-2.5 py-1 text-[12.5px] font-semibold ${
                        verification.matched
                          ? "border-[#303B54] bg-[#1B2236] text-[#EAF0FF]"
                          : "border-[#F87171]/40 bg-[#F87171]/10 text-[#F87171]"
                      }`}
                    >
                      {verification.matched ? (
                        <>
                          <Activity className="h-3.5 w-3.5" aria-hidden="true" />
                          <span>HASH MATCH</span>
                        </>
                      ) : (
                        <>
                          <ShieldAlert className="h-3.5 w-3.5" aria-hidden="true" />
                          <span>
                            {verification.tampered ? "TAMPERED" : "MISMATCH"}
                          </span>
                        </>
                      )}
                    </span>
                  ) : null}
                </div>

                <p className="mt-3 text-[12.5px] text-[#9AA6C0]">
                  This record: Arc Testnet (5042002) · {getProofNetworkLabel(selectedProof)}
                </p>

                <div className="mt-4 divide-y divide-[#222B40] border-y border-[#222B40] text-[13px]">
                  <div className="py-2.5">
                    <p className="text-[#9AA6C0]">Walrus Blob ID</p>
                    <p className="font-mono-code mt-0.5 break-all text-[12.5px] text-[#EAF0FF]">
                      {selectedProof.blobId}
                    </p>
                  </div>
                  <div className="py-2.5">
                    <p className="text-[#9AA6C0]">Expected SHA-256 (proof feed)</p>
                    <p className="font-mono-code mt-0.5 break-all text-[12.5px] text-[#EAF0FF]">
                      {selectedProof.sha256Hash ?? "Not recorded on feed item"}
                    </p>
                  </div>
                  {verification.status === "verified" &&
                    verification.blobId === selectedProof.blobId && (
                      <>
                        <div className="py-2.5">
                          <div className="flex items-center justify-between gap-2">
                            <p className="text-[#9AA6C0]">
                              Walrus Blob SHA-256 (Browser WebCrypto)
                            </p>
                            <span className="tabular-nums text-[12px] text-[#9AA6C0]">
                              {verification.byteLength?.toLocaleString("en-US")}{" "}
                              bytes
                            </span>
                          </div>
                          <p
                            className={`font-mono-code mt-0.5 break-all text-[12.5px] ${
                              verification.matched
                                ? "text-[#EAF0FF]"
                                : "text-[#F87171]"
                            }`}
                          >
                            {verification.computedSha256}
                          </p>
                        </div>

                        {verification.onChainCheck && (
                          <div className="py-2.5">
                            <div className="flex items-center justify-between gap-2">
                              <p className="text-[#9AA6C0]">
                                Arc Testnet registry lookup (eth_call)
                              </p>
                              {verification.onChainCheck.rpcLatencyMs > 0 && (
                                <span className="tabular-nums text-[12px] text-[#828FA8]">
                                  {verification.onChainCheck.rpcLatencyMs}ms
                                </span>
                              )}
                            </div>
                            <p className="font-mono-code mt-0.5 text-[12.5px]">
                              <span className="text-[#9AA6C0]">
                                PulsWalrusRegistry.isAnchored() ={" "}
                              </span>
                              <span
                                className={
                                  verification.onChainCheck.status === "anchored"
                                    ? "font-semibold text-[#EAF0FF]"
                                    : verification.onChainCheck.status ===
                                        "not_anchored"
                                      ? "font-semibold text-[#F87171]"
                                      : "text-[#9AA6C0]"
                                }
                              >
                                {verification.onChainCheck.status === "anchored"
                                  ? "true"
                                  : verification.onChainCheck.status ===
                                      "not_anchored"
                                    ? "false"
                                    : "RPC unavailable"}
                              </span>
                            </p>
                          </div>
                        )}
                        <div className="py-2.5" role="status">
                          <p className="text-[#9AA6C0]">Arc Testnet confirmation</p>
                          {arcConfirmed ? (
                            <p className="mt-1 inline-flex items-center gap-1.5 font-semibold text-[#34E5C0]">
                              <ShieldCheck className="h-4 w-4" aria-hidden="true" />
                              Arc confirmed · transaction status 0x1
                            </p>
                          ) : (
                            <p className="mt-1 text-[#9AA6C0]">
                              {verification.transactionCheck?.status === "failed"
                                ? "Not confirmed · anchor transaction failed (0x0)"
                                : verification.transactionCheck?.status === "pending"
                                  ? "Not confirmed · anchor transaction is pending"
                                  : verification.onChainCheck?.status === "unavailable"
                                    ? "Not confirmed · Arc RPC unavailable"
                                    : verification.transactionCheck?.status === "unavailable"
                                      ? `Not confirmed · ${verification.transactionCheck.error ?? "Arc receipt unavailable"}`
                                      : verification.matched === false
                                        ? "Not confirmed · receipt hash mismatch"
                                        : "Not confirmed · hash is not anchored in the registry"}
                            </p>
                          )}
                        </div>
                        {verification.parentMemoryBlobs &&
                          verification.parentMemoryBlobs.length > 0 && (
                            <div className="py-2.5">
                              <p className="text-[#9AA6C0]">
                                Chained Parent Walrus Memory (
                                {
                                  verification.parentMemoryBlobs.filter(
                                    (b) => b.used
                                  ).length
                                }
                                /{verification.parentMemoryBlobs.length} cited)
                              </p>
                              <div className="mt-1.5 flex flex-wrap gap-1.5">
                                {verification.parentMemoryBlobs.map((p) => (
                                  <a
                                    key={p.blobId}
                                    href={getProofWalrusUrl({ blobId: p.blobId })}
                                    target="_blank"
                                    rel="noopener noreferrer"
                                    className={`inline-flex items-center gap-1 rounded-md border px-2 py-0.5 font-mono-code text-[11px] transition ${
                                      p.used
                                        ? "border-[#34E5C0]/40 bg-[#34E5C0]/10 text-[#34E5C0]"
                                        : "border-[#222B40] bg-[#0E1322] text-[#9AA6C0]"
                                    }`}
                                  >
                                    <span>{shortMiddle(p.blobId, 6, 4)}</span>
                                    {p.used && <span>· USED</span>}
                                    <ExternalLink className="h-2.5 w-2.5" />
                                  </a>
                                ))}
                              </div>
                            </div>
                          )}
                      </>
                    )}
                </div>

                <div className="mt-4 flex flex-wrap items-center gap-3">
                  <button
                    type="button"
                    disabled={
                      !selectedProof.sha256Hash ||
                      (verification.status === "verifying" &&
                        verification.blobId === selectedProof.blobId)
                    }
                    onClick={() => void verifyProof(selectedProof)}
                    className="surface-transition inline-flex items-center gap-2 rounded-lg border border-[#303B54] bg-[#1B2236] px-4 py-2 text-[13.5px] font-semibold text-[#EAF0FF] hover:border-[#34E5C0] disabled:cursor-not-allowed disabled:opacity-50"
                  >
                    {verification.status === "verifying" &&
                    verification.blobId === selectedProof.blobId ? (
                      <>
                        <Loader2
                          className="h-4 w-4 animate-spin text-[#34E5C0]"
                          aria-hidden="true"
                        />
                        <span>Hashing Walrus bytes...</span>
                      </>
                    ) : (
                      <>
                        <Activity
                          className="h-4 w-4 text-[#9AA6C0]"
                          aria-hidden="true"
                        />
                        <span>Verify SHA-256 in Browser</span>
                      </>
                    )}
                  </button>

                  {verification.status === "verified" &&
                    verification.blobId === selectedProof.blobId &&
                    verification.originalBytes && (
                      <button
                        type="button"
                        disabled={Boolean(verification.tamperBusy)}
                        onClick={() => void toggleTamperSimulation()}
                        className={`surface-transition inline-flex items-center gap-1.5 rounded-lg border px-3.5 py-2 text-[13px] font-semibold disabled:cursor-not-allowed disabled:opacity-50 ${
                          verification.tampered
                            ? "border-[#34E5C0]/50 bg-[#34E5C0]/10 text-[#34E5C0] hover:bg-[#34E5C0]/20"
                            : "border-[#F87171]/40 bg-[#1B2236] text-[#EAF0FF] hover:border-[#F87171] hover:text-[#F87171]"
                        }`}
                      >
                        {verification.tamperBusy ? (
                          <Loader2
                            className="h-3.5 w-3.5 animate-spin"
                            aria-hidden="true"
                          />
                        ) : verification.tampered ? (
                          <RotateCcw className="h-3.5 w-3.5" aria-hidden="true" />
                        ) : (
                          <FlaskConical
                            className="h-3.5 w-3.5 text-[#F87171]"
                            aria-hidden="true"
                          />
                        )}
                        <span>
                          {verification.tampered
                            ? "Restore Original Bytes"
                            : "Simulate 1-Byte Tamper"}
                        </span>
                      </button>
                    )}

                  {activeAnchorTx && (
                    <a
                      href={`${ARCSCAN_BASE}/tx/${activeAnchorTx}`}
                      target="_blank"
                      rel="noopener noreferrer"
                      className="surface-transition inline-flex items-center gap-1 text-[13px] text-[#9AA6C0] hover:text-[#34E5C0]"
                    >
                      <span>Arc Anchor</span>
                      <ExternalLink className="h-3 w-3" aria-hidden="true" />
                    </a>
                  )}
                  {activeBetTx && activeBetTx !== activeAnchorTx && (
                    <a
                      href={`${ARCSCAN_BASE}/tx/${activeBetTx}`}
                      target="_blank"
                      rel="noopener noreferrer"
                      className="surface-transition inline-flex items-center gap-1 text-[13px] text-[#9AA6C0] hover:text-[#34E5C0]"
                    >
                      <span>Arc Bet</span>
                      <ExternalLink className="h-3 w-3" aria-hidden="true" />
                    </a>
                  )}
                  {selectedSuiTxUrl && (
                    <a
                      href={selectedSuiTxUrl}
                      target="_blank"
                      rel="noopener noreferrer"
                      className="surface-transition inline-flex items-center gap-1 text-[13px] text-[#9AA6C0] hover:text-[#34E5C0]"
                    >
                      <span>Sui Receipt Tx</span>
                      <ExternalLink className="h-3 w-3" aria-hidden="true" />
                    </a>
                  )}
                  <a
                    href={getProofWalrusUrl(selectedProof)}
                    target="_blank"
                    rel="noopener noreferrer"
                    className="surface-transition inline-flex items-center gap-1 text-[13px] text-[#9AA6C0] hover:text-[#34E5C0]"
                  >
                    <span>Walrus Blob</span>
                    <ExternalLink className="h-3 w-3" aria-hidden="true" />
                  </a>
                </div>

                {verification.status === "error" &&
                  verification.blobId === selectedProof.blobId && (
                    <p
                      role="alert"
                      className="mt-3 text-[13px] text-[#F87171]"
                    >
                      {verification.error}
                    </p>
                  )}

                {verification.status === "verified" &&
                  verification.blobId === selectedProof.blobId &&
                  verification.tampered && (
                    <div
                      role="status"
                      className="mt-3 rounded-lg border border-[#F87171]/35 bg-[#F87171]/10 px-3 py-2 text-[12.5px] leading-[1.5] text-[#F87171]"
                    >
                      Mutated 1 byte at offset #{verification.tampered.byteOffset}{" "}
                      (
                      <span className="font-mono-code">
                        &apos;{verification.tampered.originalChar}&apos; -&gt;
                        &apos;{verification.tampered.tamperedChar}&apos;
                      </span>
                      ) in browser memory. SHA-256 {verification.matched ? "still matches the expected hash" : "diverged from the expected hash"}.
                      {verification.onChainCheck?.status === "not_anchored"
                        ? " Arc Testnet registry returned false for the modified hash."
                        : verification.onChainCheck?.status === "unavailable"
                          ? " Arc RPC is unavailable; no registry result was obtained."
                          : " Arc confirmation is reported separately above."}
                    </div>
                  )}

                {verification.status === "verified" &&
                  verification.blobId === selectedProof.blobId &&
                  verification.prettyJson && (
                    <div className="mt-4">
                      <div className="flex items-center justify-between text-[12px] text-[#9AA6C0]">
                        <span>
                          Raw Walrus JSON receipt
                          {verification.schema ? ` (${verification.schema})` : ""}
                        </span>
                        {verification.upstream && (
                          <span className="font-mono-code">
                            via {verification.upstream}
                          </span>
                        )}
                      </div>
                      <pre className="no-scrollbar font-mono-code mt-2 max-h-56 overflow-auto rounded-xl border border-[#222B40] bg-[#0A0E1A] p-3.5 text-[12px] leading-[1.55] text-[#EAF0FF]">
                        <code>{verification.prettyJson}</code>
                      </pre>
                    </div>
                  )}
              </div>
            ) : (
              <p className="text-[14px] text-[#9AA6C0]">
                No proofs available to inspect.
              </p>
            )}

            <p className="mt-5 border-t border-[#222B40] pt-4 text-[12.5px] leading-[1.55] text-[#9AA6C0]">
              Browser WebCrypto compares downloaded Walrus bytes with the feed SHA-256.
              Arc Testnet confirmation additionally requires a successful RPC registry lookup in{" "}
              <span className="font-mono-code text-[#EAF0FF]">
                PulsWalrusRegistry
              </span>{" "}
              (
              <span className="font-mono-code text-[#EAF0FF]">
                {shortMiddle(PULS_WALRUS_REGISTRY_ADDRESS, 8, 6)}
              </span>
              ) and the recorded anchor transaction receipt with status 0x1. A hash match alone does not establish Arc confirmation.
            </p>
          </div>
        </div>
      </div>

      <DemoVideoModal
        open={videoModalOpen}
        onClose={() => setVideoModalOpen(false)}
      />
    </div>
  );
}
