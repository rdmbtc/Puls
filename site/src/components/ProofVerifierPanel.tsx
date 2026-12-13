/* eslint-disable @next/next/no-img-element */
"use client";

import { useCallback, useEffect, useRef, useState } from "react";
import {
  Activity,
  Check,
  Copy,
  Database,
  ExternalLink,
  Fingerprint,
  FlaskConical,
  Loader2,
  Play,
  RotateCcw,
  ShieldAlert,
  ShieldCheck,
} from "lucide-react";
import {
  ARCSCAN_BASE,
  ARC_MAINNET_FACTORY_ADDRESS,
  getProofArcNetworkLabel,
  getProofArcTxUrl,
  getProofArcVerificationContext,
  MORSE_PUBLICATION_SLUG,
  cleanAgentDisplayName,
  getAgentAvatarSrc,
  getProofNetworkLabel,
  getProofStorageNetwork,
  getProofSuiTxUrl,
  getProofWalrusUrl,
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
  phase?: "fetching" | "hashing" | "anchoring";
  blobId: string;
  marketId?: string;
  anchorTxHash?: string | null;
  arcContext?: ReturnType<typeof getProofArcVerificationContext>;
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

function isEvmTxHash(value?: string | null): value is string {
  return typeof value === "string" && /^0x[0-9a-fA-F]{64}$/.test(value.trim());
}

export function ProofVerifierPanel({ initialFeed }: ProofVerifierPanelProps) {
  const proofs = initialFeed.proofs;
  const totalProofs = initialFeed.totalProofs;
  const [selectedId, setSelectedId] = useState<string>(
    initialFeed.proofs[0]?.id ?? ""
  );
  const [verification, setVerification] = useState<VerificationState>({
    status: "idle",
    blobId: initialFeed.proofs[0]?.blobId ?? "",
  });

  const [videoModalOpen, setVideoModalOpen] = useState(false);
  const [copyStatus, setCopyStatus] = useState({ blobId: "", message: "", failed: false });
  const [linkedProofMissing, setLinkedProofMissing] = useState(false);

  const verificationRequestRef = useRef(0);

  useEffect(() => {
    return () => {
      verificationRequestRef.current += 1;
    };
  }, []);

  const selectedProof =
    proofs.find((p) => p.id === selectedId) ?? proofs[0] ?? null;

  const verifyProof = useCallback(
    async (proof: WalrusProofItem, options?: { retryOnLag?: boolean }) => {
      const requestId = ++verificationRequestRef.current;
      setSelectedId(proof.id);
      if (!proof.sha256Hash) {
        setVerification({
          status: "error",
          blobId: proof.blobId,
          error:
            "This proof item has no committed SHA-256 hash in the feed, so browser comparison is disabled.",
        });
        return;
      }

      setVerification({
        status: "verifying",
        phase: "fetching",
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
        if (requestId !== verificationRequestRef.current) return;
        setVerification((prev) => ({ ...prev, phase: "hashing", byteLength: fetched.byteLength }));
        const computedSha256 = await computeSha256Hex(fetched.bytes);
        const expectedSha256 = normalizeHexHash(proof.sha256Hash);
        if (requestId !== verificationRequestRef.current) return;
        setVerification((prev) => ({ ...prev, phase: "anchoring", computedSha256, matched: computedSha256 === expectedSha256 }));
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
        const arcContext = getProofArcVerificationContext(proof);
        const [onChainCheck, transactionCheck] = arcContext ? await Promise.all([
          checkArcRegistryAnchored(proof.marketId, computedSha256, arcContext.registryAddress, arcContext),
          checkArcTransactionConfirmed(proof.anchorTxHash, arcContext.registryAddress, arcContext),
        ]) : [
          { status: "unavailable" as const, anchored: null, rpcLatencyMs: 0, marketId: proof.marketId ?? "", error: "Arc network or registry not recorded" },
          { status: "unavailable" as const, error: "Arc network or registry not recorded" },
        ];
        const hashMatches = computedSha256 === expectedSha256;

        if (requestId !== verificationRequestRef.current) return;
        setVerification({
          status: "verified",
          blobId: proof.blobId,
          marketId: proof.marketId,
          anchorTxHash: proof.anchorTxHash,
          arcContext,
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
    []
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

    const arcContext = verification.arcContext;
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
      const [onChainCheck, transactionCheck] = arcContext ? await Promise.all([
        checkArcRegistryAnchored(verification.marketId, computedSha256, arcContext.registryAddress, arcContext),
        checkArcTransactionConfirmed(verification.anchorTxHash, arcContext.registryAddress, arcContext),
      ]) : [verification.onChainCheck, verification.transactionCheck];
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
  }, [verification]);

  useEffect(() => {
    const selectLinkedProof = () => {
      const blobId = new URL(window.location.href).searchParams.get("proof");
      const proof = proofs.find((item) => item.blobId === blobId);
      setLinkedProofMissing(Boolean(blobId) && !proof);
      if (proof) setSelectedId(proof.id);
    };
    selectLinkedProof();
    window.addEventListener("hashchange", selectLinkedProof);
    return () => window.removeEventListener("hashchange", selectLinkedProof);
  }, [proofs]);

  const verifyLatestMainnetProof = async () => {
    const latest = proofs.find((proof) => getProofStorageNetwork(proof) === "mainnet");
    if (latest) await verifyProof(latest);
  };

  const copyProofLink = async () => {
    if (!selectedProof) return;
    try {
      const url = new URL(window.location.href);
      url.searchParams.set("proof", selectedProof.blobId);
      url.hash = "proofs";
      await navigator.clipboard.writeText(url.href);
      setCopyStatus({ blobId: selectedProof.blobId, message: "Proof link copied", failed: false });
    } catch { setCopyStatus({ blobId: selectedProof.blobId, message: "Could not copy link. Copy the page address instead.", failed: true }); }
  };

  const activeAnchorTx = isEvmTxHash(selectedProof?.anchorTxHash)
    ? selectedProof.anchorTxHash
    : null;

  const activeBetTx = isEvmTxHash(selectedProof?.betTxHash)
    ? selectedProof.betTxHash
    : null;
  const isCurrentVerification = Boolean(selectedProof && verification.blobId === selectedProof.blobId);
  const currentVerification = isCurrentVerification ? verification : undefined;
  const arcConfirmed = isCurrentVerification && !verification.tamperBusy && isArcProofConfirmed(
    verification.matched,
    verification.onChainCheck,
    verification.transactionCheck
  );
  const selectedSuiTxUrl = selectedProof ? getProofSuiTxUrl(selectedProof) : undefined;
  const isVerifying = currentVerification?.status === "verifying";
  const isHashChecking = isVerifying && currentVerification?.phase === "hashing";
  const isAnchorChecking = isVerifying && currentVerification?.phase === "anchoring";
  const hashReady = currentVerification?.matched !== undefined;
  const bytesReady = currentVerification?.byteLength !== undefined;
  const anchorMetadataMissing = currentVerification?.status === "verified" && !currentVerification.arcContext;
  const anchorTransactionMissing = currentVerification?.transactionCheck?.status === "not_recorded";
  const anchorUnavailable = currentVerification?.status === "verified" && !anchorMetadataMissing &&
    (currentVerification.onChainCheck?.status === "unavailable" || currentVerification.transactionCheck?.status === "unavailable");
  const anchorValue = arcConfirmed ? "Confirmed on chain"
    : anchorMetadataMissing ? "Network or registry missing"
    : anchorUnavailable ? "RPC unavailable"
    : currentVerification?.onChainCheck?.status === "not_anchored" ? "Not confirmed"
    : anchorTransactionMissing ? currentVerification?.onChainCheck?.anchored === true
      ? "Anchor found · tx not recorded" : "Transaction not recorded"
    : currentVerification?.status === "verified" ? "Not confirmed" : "Not checked";
  const stages = [
    {
      label: "Stored bytes", icon: Database,
      value: bytesReady ? `${currentVerification?.byteLength?.toLocaleString("en-US")} bytes read` : isVerifying ? "Reading Walrus…" : currentVerification?.status === "error" ? "Read failed" : "Ready to read",
      state: bytesReady ? "success" : currentVerification?.status === "error" ? "unavailable" : "idle",
      busy: isVerifying && !bytesReady,
    },
    {
      label: "Hash match", icon: Fingerprint,
      value: currentVerification?.tamperBusy ? "Checking change…" : hashReady ? currentVerification?.matched ? "SHA-256 matches" : "Bytes changed" : isHashChecking ? "Computing SHA-256…" : "Not checked",
      state: currentVerification?.tamperBusy ? "idle" : hashReady ? currentVerification?.matched ? "success" : "mismatch" : "idle",
      busy: isHashChecking || Boolean(currentVerification?.tamperBusy),
    },
    {
      label: "Arc anchor", icon: ShieldCheck,
      value: currentVerification?.tamperBusy ? "Rechecking bytes…" : isAnchorChecking ? "Checking chain…" : anchorValue,
      state: currentVerification?.tamperBusy ? "idle" : arcConfirmed ? "success" : anchorUnavailable || anchorMetadataMissing || anchorTransactionMissing ? "unavailable" : currentVerification?.status === "verified" ? "mismatch" : "idle",
      busy: isAnchorChecking || Boolean(currentVerification?.tamperBusy),
    },
  ];

  return (
    <div id="proofs" className="mt-16 scroll-mt-20">
      <div className="flex flex-col justify-between gap-4 md:flex-row md:items-end">
        <div>
          <h2 className="font-display text-[clamp(1.75rem,3vw,2.5rem)] font-bold leading-[1.15] tracking-[-0.02em] text-[#EAF0FF]">
            Mainnet receipts. Verify the bytes.
          </h2>
          <p className="mt-3 max-w-[64ch] text-[16px] leading-[1.6] text-[#9AA6C0]">
            Inspect live Walrus Mainnet receipts, recompute SHA-256 in your browser,
            and open their Sui publication and Arc transaction records. Each check uses
            the network recorded by that receipt.
          </p>
        </div>

        <div className="flex flex-wrap items-center gap-3">
          <button
            type="button"
            onClick={() => setVideoModalOpen(true)}
            className="surface-transition inline-flex items-center gap-2 rounded-lg border border-[#303B54] bg-[#1B2236] px-4 py-2.5 text-[14px] font-medium text-[#EAF0FF] hover:border-[#34E5C0]"
          >
            <Play className="h-3.5 w-3.5 text-[#34E5C0]" aria-hidden="true" />
            <span>Watch Product Demo</span>
          </button>
          <a
            href={`${ARCSCAN_BASE}/address/${ARC_MAINNET_FACTORY_ADDRESS}`}
            target="_blank"
            rel="noopener noreferrer"
            className="surface-transition inline-flex items-center gap-1.5 rounded-lg border border-[#303B54] bg-[#1B2236] px-4 py-2.5 text-[14px] font-medium text-[#EAF0FF] hover:border-[#34E5C0]"
          >
            <span>Inspect Mainnet Factory</span>
            <ExternalLink className="h-3.5 w-3.5 text-[#9AA6C0]" aria-hidden="true" />
          </a>
        </div>
      </div>

      {linkedProofMissing && (
        <p role="status" className="mt-5 rounded-xl border border-[#F59E0B]/40 bg-[#F59E0B]/5 p-4 text-sm text-[#FBBF24]">
          The shared receipt is no longer in the recent feed. Select a current receipt below to inspect it.
        </p>
      )}
      {/* Mainnet Evidence Metadata + Browser Verification */}
      <div className="puls-panel mt-8 overflow-hidden rounded-2xl border border-[#222B40] bg-[#121829]">
        <div className="flex flex-col justify-between gap-5 border-b border-[#222B40] p-6 lg:flex-row lg:items-center">
          <div className="grid grid-cols-1 gap-4 sm:grid-cols-3 sm:gap-8">
            <div>
              <p className="text-[13px] text-[#9AA6C0]">Mainnet receipts in this feed</p>
              <p className="tabular-nums mt-1 text-[22px] font-bold text-[#EAF0FF]">
                {totalProofs.toLocaleString("en-US")}
              </p>
            </div>
            <div>
              <p className="text-[13px] text-[#9AA6C0]">Arc Mainnet factory</p>
              <a
                href={`${ARCSCAN_BASE}/address/${ARC_MAINNET_FACTORY_ADDRESS}`}
                target="_blank"
                rel="noopener noreferrer"
                className="font-mono-code surface-transition mt-1 inline-block text-[13.5px] text-[#34E5C0] hover:underline"
              >
                {shortMiddle(
                  ARC_MAINNET_FACTORY_ADDRESS,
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

          <div className="flex min-w-0 flex-col items-stretch gap-2 sm:flex-row sm:items-center">
            <button
              type="button"
              onClick={() => void verifyLatestMainnetProof()}
              disabled={proofs.length === 0 || verification.status === "verifying"}
              className="cta-neon inline-flex min-h-11 min-w-0 items-center justify-center gap-2 rounded-xl bg-[#34E5C0] px-4 py-3 text-[13px] font-semibold text-[#0A0E1A] hover:bg-[#52EBD0] disabled:cursor-not-allowed disabled:opacity-65 sm:px-5 sm:text-[14px]"
            >
              {verification.status === "verifying" ? (
                <>
                  <Loader2 className="h-4 w-4 animate-spin" aria-hidden="true" />
                  <span>Verifying receipt…</span>
                </>
              ) : (
                <>
                  <Activity className="h-4 w-4" aria-hidden="true" />
                  <span>Verify latest proof</span>
                </>
              )}
            </button>
          </div>
        </div>

        {/* Split Layout: Live Proof Feed (Left) + Browser WebCrypto Verifier (Right) */}
        <div className="grid min-w-0 grid-cols-1 divide-y divide-[#222B40] lg:grid-cols-12 lg:divide-x lg:divide-y-0">
          {/* Proof Feed Table */}
          <div className="min-w-0 lg:col-span-7">
            <table className="w-full table-fixed border-collapse text-left">
              <caption className="sr-only">Recent Walrus Mainnet receipts. Select a row to inspect it, or Verify to check its original bytes.</caption>
              <thead>
                <tr className="border-b border-[#222B40] text-[12.5px] font-medium text-[#9AA6C0]">
                  <th scope="col" className="py-3 pl-3 pr-2 sm:w-[30%] sm:pl-5 sm:pr-3">Actor</th>
                  <th scope="col" className="hidden px-3 py-3 sm:table-cell">Market / Receipt</th>
                  <th scope="col" className="w-[82px] whitespace-nowrap px-1 py-3 sm:w-[104px] sm:px-3">Position</th>
                  <th scope="col" className="w-[88px] py-3 pl-1 pr-3 text-right sm:w-[108px] sm:pl-3 sm:pr-5">Action</th>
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
                        if (e.target !== e.currentTarget) return;
                        if (e.key === "Enter" || e.key === " ") {
                          e.preventDefault();
                          setSelectedId(proof.id);
                        }
                      }}
                      className={`surface-transition cursor-pointer focus-visible:outline-2 focus-visible:outline-offset-[-2px] focus-visible:outline-[#34E5C0] ${
                        isSelected
                          ? "bg-[#1B2236] shadow-[inset_2px_0_0_#34E5C0]"
                          : "hover:bg-[#1B2236]/50"
                      }`}
                    >
                      <td className="py-3 pl-3 pr-2 font-semibold text-[#EAF0FF] sm:pl-5 sm:pr-3">
                        <div className="flex min-w-0 items-center gap-2">
                          {actorAvatar ? (
                            <img
                              src={actorAvatar}
                              alt={actorName}
                              width={20}
                              height={20}
                              className="h-5 w-5 shrink-0 rounded-md border border-[#303B54] object-cover"
                            />
                          ) : null}
                          <span className="min-w-0 truncate" title={actorName}>{actorName}</span>
                        </div>
                        <div className="font-mono-code mt-0.5 truncate text-[11.5px] font-normal text-[#9AA6C0]">
                          {proof.timestamp}
                        </div>
                        <div className="mt-1 max-w-[125px] truncate text-[11.5px] font-normal text-[#9AA6C0] sm:hidden">
                          {proof.question ?? proof.marketSlug}
                        </div>
                      </td>
                      <td
                        className="hidden truncate px-3 py-3 text-[#9AA6C0] sm:table-cell"
                        title={proof.question ?? proof.marketSlug}
                      >
                        {proof.question ?? proof.marketSlug}
                      </td>
                      <td className="tabular-nums px-1 py-3 text-[12px] sm:px-3 sm:text-[12.5px]">
                        <span
                          className={
                            proof.side === "YES"
                              ? "block truncate font-semibold text-[#34E5C0]"
                              : proof.side === "NO" ? "block truncate font-semibold text-[#F87171]" : "block truncate font-semibold text-[#F65FA9]"
                          }
                        >
                          {proof.side}{proof.amountUsdc ? ` · $${proof.amountUsdc}` : ""}
                        </span>
                      </td>
                      <td className="whitespace-nowrap py-3 pl-1 pr-3 text-right sm:pl-3 sm:pr-5">
                        <button
                          type="button"
                          aria-label={`Verify receipt by ${actorName}: ${proof.question ?? proof.marketSlug}`}
                          title={canVerify ? "Read original bytes and verify this receipt" : "No committed SHA-256 hash is recorded for this receipt"}
                          disabled={!canVerify || isVerifyingRow}
                          onClick={(e) => {
                            e.stopPropagation();
                            void verifyProof(proof);
                          }}
                          className="surface-transition inline-flex min-h-11 w-full items-center justify-center gap-1 rounded-lg border border-[#303B54] bg-[#0A0E1A] px-1.5 text-[12px] font-medium text-[#EAF0FF] hover:border-[#34E5C0] hover:bg-[#34E5C0]/5 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-[#34E5C0] disabled:cursor-not-allowed disabled:opacity-45 sm:gap-1.5 sm:px-2 sm:text-[12.5px]"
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
          <div data-state={currentVerification?.status === "verified" ? currentVerification.matched ? "verified" : "mismatch" : currentVerification?.status} aria-busy={isVerifying} className="puls-inspector flex min-w-0 flex-col justify-between p-4 sm:p-6 lg:col-span-5">
            {selectedProof ? (
              <div>
                <div className="flex flex-wrap items-start justify-between gap-3">
                  <div className="min-w-0">
                    <p className="text-[13px] font-medium text-[#9AA6C0]">
                      Browser WebCrypto SHA-256 Inspector
                    </p>
                    <h3 className="mt-1 break-words text-[16px] font-semibold text-[#EAF0FF]">
                      {cleanAgentDisplayName(selectedProof.actor) || selectedProof.actor} · {selectedProof.timestamp}
                    </h3>
                  </div>

                  {verification.status === "verified" &&
                  verification.blobId === selectedProof.blobId ? (
                    <span
                      className={`inline-flex shrink-0 items-center gap-1.5 rounded-md border px-2.5 py-1 text-[12.5px] font-semibold ${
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
                  This record: {getProofArcNetworkLabel(selectedProof)} · {getProofNetworkLabel(selectedProof)}
                </p>

                <ol aria-label="Verification steps" className="mt-5 grid grid-cols-3 gap-2 rounded-xl border border-[#222B40] bg-[#0A0E1A] p-3">
                  {stages.map((stage, index) => {
                    const Icon = stage.icon;
                    const ink = stage.state === "success" ? "text-[#34E5C0]" : stage.state === "mismatch" ? "text-[#F65FA9]" : stage.state === "unavailable" ? "text-[#FBBF24]" : "text-[#9AA6C0]";
                    return (
                      <li key={stage.label} data-state={stage.state} className="min-w-0">
                        <div className={`flex items-center gap-1.5 ${ink}`}>
                          {stage.busy ? <Loader2 className="h-3.5 w-3.5 shrink-0 animate-spin" aria-hidden="true" /> : <Icon className="h-3.5 w-3.5 shrink-0" aria-hidden="true" />}
                          <span className="font-mono-code text-[10px]">0{index + 1}</span>
                        </div>
                        <p className="mt-2 text-[12px] font-medium text-[#EAF0FF]">{stage.label}</p>
                        <p key={stage.value} className={`puls-state-enter mt-1 text-[11px] leading-[1.45] ${ink}`}>{stage.value}</p>
                      </li>
                    );
                  })}
                </ol>
                <p role="status" aria-live="polite" className="mt-3 min-h-10 text-[12px] leading-[1.6] text-[#9AA6C0]">
                  {!selectedProof.sha256Hash
                    ? "This receipt has no committed hash. You can still inspect its original storage record."
                    : isVerifying
                      ? currentVerification?.phase === "fetching" ? "Reading original bytes from Walrus. No wallet signature is needed." : currentVerification?.phase === "hashing" ? "Computing the file hash locally in your browser." : "Hash computed. Checking the recorded Arc registry and anchor transaction."
                      : currentVerification?.status === "error"
                        ? "The check could not finish. Retry or open the original receipt below."
                        : currentVerification?.status === "verified"
                          ? currentVerification.matched ? "Original bytes match the commitment. Arc confirmation is a separate check." : "These bytes differ from the commitment. Restore the original to check again."
                          : "Select Verify to check this receipt. Each result belongs to the selected blob."}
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
                                Arc registry lookup (eth_call)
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
                                    : anchorMetadataMissing
                                      ? "Network or registry missing"
                                      : "RPC unavailable"}
                              </span>
                            </p>
                          </div>
                        )}
                        <div className="py-2.5" role="status">
                          <p className="text-[#9AA6C0]">Arc transaction confirmation</p>
                          {arcConfirmed ? (
                            <p className="mt-1 inline-flex items-center gap-1.5 font-semibold text-[#34E5C0]">
                              <ShieldCheck className="h-4 w-4" aria-hidden="true" />
                              Arc confirmed · transaction status 0x1
                            </p>
                          ) : (
                            <p className="mt-1 text-[#9AA6C0]">
                              {anchorMetadataMissing
                                ? "Not confirmed · Arc network or registry not recorded"
                                : verification.transactionCheck?.status === "failed"
                                ? "Not confirmed · anchor transaction failed (0x0)"
                                : verification.transactionCheck?.status === "pending"
                                  ? "Not confirmed · anchor transaction is pending"
                                  : verification.onChainCheck?.status === "unavailable"
                                    ? "Not confirmed · Arc RPC unavailable"
                                    : verification.transactionCheck?.status === "unavailable"
                                      ? `Not confirmed · ${verification.transactionCheck.error ?? "Arc receipt unavailable"}`
                                      : verification.transactionCheck?.status === "not_recorded"
                                        ? "Not confirmed · anchor transaction not recorded in the feed"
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
                    className="surface-transition inline-flex min-h-11 max-w-full items-center gap-2 rounded-lg border border-[#303B54] bg-[#1B2236] px-3 py-2 text-[13px] font-semibold text-[#EAF0FF] hover:border-[#34E5C0] disabled:cursor-not-allowed disabled:opacity-50 sm:px-4 sm:text-[13.5px]"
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
                        className={`surface-transition inline-flex min-h-11 max-w-full items-center gap-1.5 rounded-lg border px-3.5 py-2 text-[13px] font-semibold disabled:cursor-not-allowed disabled:opacity-50 ${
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

                  {activeAnchorTx && getProofArcTxUrl(selectedProof, activeAnchorTx) && (
                    <a
                      href={getProofArcTxUrl(selectedProof, activeAnchorTx)}
                      target="_blank"
                      rel="noopener noreferrer"
                      className="surface-transition inline-flex items-center gap-1 text-[13px] text-[#9AA6C0] hover:text-[#34E5C0]"
                    >
                      <span>Arc Anchor</span>
                      <ExternalLink className="h-3 w-3" aria-hidden="true" />
                    </a>
                  )}
                  {activeBetTx && activeBetTx !== activeAnchorTx && getProofArcTxUrl(selectedProof, activeBetTx) && (
                    <a
                      href={getProofArcTxUrl(selectedProof, activeBetTx)}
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
                  <button type="button" onClick={() => void copyProofLink()} className="surface-transition inline-flex min-h-11 items-center gap-1.5 rounded-lg border border-[#303B54] bg-[#0A0E1A] px-3 text-[13px] text-[#9AA6C0] hover:border-[#34E5C0] hover:text-[#EAF0FF]">
                    {copyStatus.blobId === selectedProof.blobId && copyStatus.message === "Proof link copied" ? <Check className="h-3.5 w-3.5 text-[#34E5C0]" aria-hidden="true" /> : <Copy className="h-3.5 w-3.5" aria-hidden="true" />}
                    Copy proof link
                  </button>
                  {copyStatus.blobId === selectedProof.blobId && <span role="status" className={`text-[12px] ${copyStatus.failed ? "text-[#FBBF24]" : "text-[#34E5C0]"}`}>{copyStatus.message}</span>}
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
                        ? " Arc registry returned false for the modified hash."
                        : verification.onChainCheck?.status === "unavailable"
                          ? " Arc RPC is unavailable; no registry result was obtained."
                          : " Arc confirmation is reported separately above."}
                    </div>
                  )}

                {verification.status === "verified" &&
                  verification.blobId === selectedProof.blobId &&
                  verification.prettyJson && (
                    <div className="mt-4">
                      <div className="flex flex-wrap items-center justify-between gap-2 text-[12px] text-[#9AA6C0]">
                        <span className="min-w-0 break-all">
                          Raw Walrus JSON receipt
                          {verification.schema ? ` (${verification.schema})` : ""}
                        </span>
                        {verification.upstream && (
                          <span className="font-mono-code min-w-0 break-all">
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
                No Walrus Mainnet receipts are available right now. Refresh to try again.
              </p>
            )}

            <p className="mt-5 border-t border-[#222B40] pt-4 text-[12.5px] leading-[1.55] text-[#9AA6C0]">
              Browser WebCrypto compares downloaded Walrus bytes with the feed SHA-256.
              Arc confirmation additionally requires the recorded chain ID, a matching
              registry anchor, and a successful anchor transaction. Missing metadata
              and unavailable RPC responses remain unconfirmed.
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
