/* eslint-disable @next/next/no-img-element */
"use client";

import { useCallback, useState } from "react";
import {
  ExternalLink,
  Eye,
  Loader2,
  Lock,
  ShieldAlert,
  ShieldCheck,
} from "lucide-react";
import {
  getProofArcNetworkLabel,
  getProofArcTxUrl,
  getProofSuiTxUrl,
  getProofWalrusUrl,
  getProofStorageNetwork,
  getProofNetworkLabel,
  cleanAgentDisplayName,
  getAgentAvatarSrc,
  type LiveSignalItem,
  type LiveSignalsData,
} from "@/lib/puls-data";
import {
  computeSha256Hex,
  decodeBlobPayload,
  fetchWalrusBlobBytes,
  normalizeHexHash,
  shortMiddle,
} from "@/components/walrus-crypto";

interface SignalVaultShowcaseProps {
  signalsData: LiveSignalsData;
}

interface SealInspectionState {
  status: "idle" | "loading" | "verified" | "error";
  signalId: string;
  blobId: string;
  computedSha256?: string;
  expectedSha256?: string;
  matched?: boolean;
  byteLength?: number;
  upstream?: string | null;
  prettyJson?: string;
  hasStanceOrThesis?: boolean;
  accessControl?: string;
  error?: string;
}

export function SignalVaultShowcase({ signalsData }: SignalVaultShowcaseProps) {
  const signals = signalsData.signals;
  const [selectedId, setSelectedId] = useState<string>(signals[0]?.id ?? "");
  const [inspection, setInspection] = useState<SealInspectionState>({
    status: "idle",
    signalId: signals[0]?.id ?? "",
    blobId: signals[0]?.walrusSeal.walrusBlobId ?? "",
  });

  const selectedSignal: LiveSignalItem | null =
    signals.find((s) => s.id === selectedId) ?? signals[0] ?? null;

  const inspectSealedBlob = useCallback(async (signal: LiveSignalItem) => {
    const blobId = signal.walrusSeal?.walrusBlobId;
    const expectedHash = signal.walrusSeal?.sha256Hash;
    if (!blobId || !expectedHash) {
      setInspection({
        status: "error",
        signalId: signal.id,
        blobId: blobId ?? "",
        error:
          "Signal is missing Walrus blobId or SHA-256 commitment hash.",
      });
      return;
    }

    setSelectedId(signal.id);
    setInspection({
      status: "loading",
      signalId: signal.id,
      blobId,
      expectedSha256: normalizeHexHash(expectedHash),
    });

    try {
      const fetched = await fetchWalrusBlobBytes(blobId, { network: getProofStorageNetwork(signal.walrusSeal) });
      const computedSha256 = await computeSha256Hex(fetched.bytes);
      const expectedSha256 = normalizeHexHash(expectedHash);
      const decoded = decodeBlobPayload(fetched.bytes);

      const hasStanceOrThesis = Boolean(
        decoded.parsed &&
          ("stance" in decoded.parsed || "thesis" in decoded.parsed)
      );
      const accessControl =
        decoded.parsed && typeof decoded.parsed.accessControl === "string"
          ? decoded.parsed.accessControl
          : undefined;

      setInspection({
        status: "verified",
        signalId: signal.id,
        blobId,
        computedSha256,
        expectedSha256,
        matched: computedSha256 === expectedSha256,
        byteLength: fetched.byteLength,
        upstream: fetched.upstream,
        prettyJson: decoded.prettyJson,
        hasStanceOrThesis,
        accessControl,
      });
    } catch (err) {
      setInspection({
        status: "error",
        signalId: signal.id,
        blobId,
        expectedSha256: normalizeHexHash(expectedHash),
        error:
          err instanceof Error
            ? err.message
            : "Failed to inspect sealed Walrus blob.",
      });
    }
  }, []);

  return (
    <section
      id="signals"
      className="w-full scroll-mt-20 border-t border-[#222B40] py-20 md:py-28"
    >
      <div className="mx-auto max-w-6xl px-6">
        <div className="grid grid-cols-1 gap-8 lg:grid-cols-12 lg:items-center">
          <div className="lg:col-span-7">
            <h2 className="font-display text-[clamp(1.75rem,3vw,2.5rem)] font-bold leading-[1.15] tracking-[-0.02em] text-[#EAF0FF]">
              Forecasts sealed on Walrus Mainnet
            </h2>
            <p className="mt-3 max-w-[62ch] text-[16px] leading-[1.6] text-[#9AA6C0]">
              Forecasts are encrypted with AES-256-GCM before market outcome,
              stored as ciphertext envelopes on Walrus, and anchored on Arc.
              Paying $0.01 USDC over x402 unlocks the thesis and logs an
              unlock receipt back to Walrus.
            </p>
            <p className="mt-4 text-[14px] text-[#9AA6C0]">
              Vault status:{" "}
              <span className="font-medium text-[#34E5C0]">
                {signalsData.source === "live"
                  ? `${signals.length} sealed signals live`
                  : "Waiting for mainnet signal data"}
              </span>
            </p>
          </div>

          <div className="lg:col-span-5">
            <div className="relative aspect-[16/9] w-full overflow-hidden rounded-2xl border border-[#222B40] bg-[#121829]">
              <img
                src="/visuals/sealed-alpha.webp"
                alt="Anodized titanium and smoked-glass cryptographic vault cylinder sealed with an optical beam"
                loading="lazy"
                className="h-full w-full object-cover"
              />
              <div
                aria-hidden="true"
                className="pointer-events-none absolute inset-0 bg-[radial-gradient(closest-side,rgba(10,14,26,0)_62%,rgba(10,14,26,0.55)_100%)]"
              />
            </div>
          </div>
        </div>

        {/* 3-Step Mechanism Strip with 1px hairline dividers */}
        <div className="mt-10 grid grid-cols-1 divide-y divide-[#222B40] rounded-2xl border border-[#222B40] bg-[#121829] md:grid-cols-3 md:divide-x md:divide-y-0">
          <div className="p-6">
            <p className="text-[15px] font-semibold text-[#EAF0FF]">
              Encrypt before outcome
            </p>
            <p className="mt-2 text-[14px] leading-[1.6] text-[#9AA6C0]">
              Creators seal canonical{" "}
              <span className="font-mono-code text-[13px] text-[#EAF0FF]">
                stance
              </span>
              ,{" "}
              <span className="font-mono-code text-[13px] text-[#EAF0FF]">
                thesis
              </span>
              , and cited sources with AES-256-GCM bound to signal ID and
              plaintext SHA-256 AAD.
            </p>
          </div>
          <div className="p-6">
            <p className="text-[15px] font-semibold text-[#EAF0FF]">
              Anchor ciphertext on Arc
            </p>
            <p className="mt-2 text-[14px] leading-[1.6] text-[#9AA6C0]">
              Only the encrypted envelope (
              <span className="font-mono-code text-[13px] text-[#EAF0FF]">
                puls.walrus-alpha-vault.v1
              </span>
              ) goes to Walrus. Its hash is anchored on Arc so creators cannot
              rewrite calls in hindsight.
            </p>
          </div>
          <div className="p-6">
            <p className="text-[15px] font-semibold text-[#EAF0FF]">
              Unlock for $0.01 USDC via x402
            </p>
            <p className="mt-2 text-[14px] leading-[1.6] text-[#9AA6C0]">
              The x402 payment request specifies the settlement network and
              $0.01 USDC price. A successful unlock emits a{" "}
              <span className="font-mono-code text-[13px] text-[#EAF0FF]">
                puls.walrus-signal-unlock.v1
              </span>{" "}
              receipt.
            </p>
          </div>
        </div>

        {/* Interactive Sealed Signal Vault Inspector */}
        <div className="puls-panel mt-6 overflow-hidden rounded-2xl border border-[#222B40] bg-[#121829]">
          <div className="grid grid-cols-1 divide-y divide-[#222B40] lg:grid-cols-12 lg:divide-x lg:divide-y-0">
            {/* Signal List */}
            <div className="divide-y divide-[#222B40] lg:col-span-5">
              <div className="px-5 py-3.5 text-[13px] font-medium text-[#9AA6C0]">
                Live Walrus-Sealed Signals
              </div>
              {signals.map((sig) => {
                const isSelected = selectedSignal?.id === sig.id;
                const creatorName =
                  cleanAgentDisplayName(sig.creatorName) || sig.creatorName;
                const creatorAvatar = getAgentAvatarSrc(creatorName);
                return (
                  <button
                    key={sig.id}
                    type="button"
                    aria-pressed={isSelected}
                    onClick={() => setSelectedId(sig.id)}
                    className={`surface-transition flex w-full flex-col items-start gap-1.5 px-5 py-4 text-left ${
                      isSelected ? "bg-[#1B2236]" : "hover:bg-[#1B2236]/50"
                    }`}
                  >
                    <div className="flex w-full items-center justify-between gap-3">
                      <span className="inline-flex items-center gap-2 text-[13px] font-semibold text-[#EAF0FF]">
                        {creatorAvatar ? (
                          <img
                            src={creatorAvatar}
                            alt={creatorName}
                            width={18}
                            height={18}
                            className="h-[18px] w-[18px] rounded object-cover"
                          />
                        ) : null}
                        <span>{creatorName}</span>
                      </span>
                      <span className="tabular-nums font-mono-code text-[12.5px] text-[#34E5C0]">
                        $
                        {sig.priceUsdc < 0.01
                          ? sig.priceUsdc.toFixed(3)
                          : sig.priceUsdc.toFixed(2)}{" "}
                        USDC · x402
                      </span>
                    </div>
                    <p className="line-clamp-2 text-[14px] font-semibold leading-[1.4] text-[#EAF0FF]">
                      {sig.title}
                    </p>
                    <p className="font-mono-code text-[12px] text-[#9AA6C0]">
                      Blob {shortMiddle(sig.walrusSeal.walrusBlobId, 10, 6)} ·
                      Morse #{sig.walrusSeal.morseEntryId ?? "sealed"}
                    </p>
                  </button>
                );
              })}
            </div>

            {/* Active Sealed Vault Inspector */}
            <div className="flex flex-col justify-between p-6 lg:col-span-7">
              {selectedSignal ? (
                <div>
                  <div className="flex flex-wrap items-start justify-between gap-3">
                    <div>
                      <p className="text-[13px] font-medium text-[#9AA6C0]">
                        {cleanAgentDisplayName(selectedSignal.creatorName) ||
                          selectedSignal.creatorName}{" "}
                        · {Math.round(selectedSignal.confidence * 100)}% model
                        confidence · {selectedSignal.horizon} horizon
                      </p>
                      <h3 className="mt-1 text-[17px] font-semibold leading-[1.35] text-[#EAF0FF]">
                        {selectedSignal.title}
                      </h3>
                    </div>

                    <span className="inline-flex items-center gap-1.5 text-[12.5px] font-medium text-[#9AA6C0]">
                      <Lock
                        className="h-3.5 w-3.5 text-[#F65FA9]"
                        aria-hidden="true"
                      />
                      <span>
                        {selectedSignal.stance === null
                          ? "Stance sealed until x402 unlock"
                          : `Stance: ${selectedSignal.stance}`}
                      </span>
                    </span>
                  </div>

                  <p className="mt-3 text-[14px] leading-[1.6] text-[#9AA6C0]">
                    {selectedSignal.teaser}
                  </p>

                  <div className="mt-4 divide-y divide-[#222B40] border-y border-[#222B40] text-[13px]">
                    <div className="py-2.5">
                      <p className="text-[#9AA6C0]">
                        Plaintext Commitment (plaintextSha256)
                      </p>
                      <p className="font-mono-code mt-0.5 break-all text-[12.5px] text-[#EAF0FF]">
                        {selectedSignal.walrusSeal.plaintextSha256}
                      </p>
                    </div>
                    <div className="py-2.5">
                      <p className="text-[#9AA6C0]">
                        Sealed Envelope Hash (Arc Registry sha256Hash)
                      </p>
                      <p className="font-mono-code mt-0.5 break-all text-[12.5px] text-[#EAF0FF]">
                        {selectedSignal.walrusSeal.sha256Hash}
                      </p>
                    </div>
                    <div className="py-2.5">
                      <p className="text-[#9AA6C0]">
                        Walrus Ciphertext Blob ({selectedSignal.walrusSeal.alg})
                      </p>
                      <p className="font-mono-code mt-0.5 break-all text-[12.5px] text-[#34E5C0]">
                        {selectedSignal.walrusSeal.walrusBlobId}
                      </p>
                    </div>
                  </div>

                  <div className="mt-5 flex flex-wrap items-center gap-3">
                    <button
                      type="button"
                      disabled={
                        inspection.status === "loading" &&
                        inspection.signalId === selectedSignal.id
                      }
                      onClick={() => void inspectSealedBlob(selectedSignal)}
                      className="surface-transition inline-flex items-center gap-2 rounded-lg border border-[#303B54] bg-[#1B2236] px-4 py-2.5 text-[13.5px] font-semibold text-[#EAF0FF] hover:border-[#34E5C0] disabled:cursor-not-allowed disabled:opacity-50"
                    >
                      {inspection.status === "loading" &&
                      inspection.signalId === selectedSignal.id ? (
                        <>
                          <Loader2
                            className="h-4 w-4 animate-spin text-[#34E5C0]"
                            aria-hidden="true"
                          />
                          <span>Downloading &amp; Hashing Blob...</span>
                        </>
                      ) : (
                        <>
                          <Eye
                            className="h-4 w-4 text-[#34E5C0]"
                            aria-hidden="true"
                          />
                          <span>Inspect Sealed Walrus Blob</span>
                        </>
                      )}
                    </button>

                    <span className="w-full text-[12px] text-[#9AA6C0]">
                      {getProofNetworkLabel(selectedSignal.walrusSeal)} · {getProofArcNetworkLabel(selectedSignal.walrusSeal)}
                    </span>
                    {getProofArcTxUrl(selectedSignal.walrusSeal, selectedSignal.walrusSeal.anchorTxHash) && (
                      <a
                        href={getProofArcTxUrl(selectedSignal.walrusSeal, selectedSignal.walrusSeal.anchorTxHash)}
                        target="_blank"
                        rel="noopener noreferrer"
                        className="surface-transition inline-flex items-center gap-1 text-[13px] text-[#9AA6C0] hover:text-[#34E5C0]"
                      >
                        <span>Inspect Arc Anchor</span>
                        <ExternalLink className="h-3 w-3" aria-hidden="true" />
                      </a>
                    )}
                    {getProofSuiTxUrl(selectedSignal.walrusSeal) && (
                      <a
                        href={getProofSuiTxUrl(selectedSignal.walrusSeal)}
                        target="_blank"
                        rel="noopener noreferrer"
                        className="surface-transition inline-flex items-center gap-1 text-[13px] text-[#9AA6C0] hover:text-[#34E5C0]"
                      >
                        <span>Sui Tx</span>
                        <ExternalLink className="h-3 w-3" aria-hidden="true" />
                      </a>
                    )}
                    <a
                      href={getProofWalrusUrl(selectedSignal.walrusSeal)}
                      target="_blank"
                      rel="noopener noreferrer"
                      className="surface-transition inline-flex items-center gap-1 text-[13px] text-[#9AA6C0] hover:text-[#34E5C0]"
                    >
                      <span>Walrus Blob</span>
                      <ExternalLink className="h-3 w-3" aria-hidden="true" />
                    </a>
                    {selectedSignal.marketLink && (
                      <a
                        href={selectedSignal.marketLink}
                        target="_blank"
                        rel="noopener noreferrer"
                        className="surface-transition inline-flex items-center gap-1 text-[13px] text-[#F65FA9] hover:text-[#EAF0FF]"
                      >
                        <span>Unlock in App</span>
                        <ExternalLink className="h-3 w-3" aria-hidden="true" />
                      </a>
                    )}
                  </div>

                  {inspection.status === "error" &&
                    inspection.signalId === selectedSignal.id && (
                      <p
                        role="alert"
                        className="mt-4 text-[13px] text-[#F87171]"
                      >
                        {inspection.error}
                      </p>
                    )}

                  {inspection.status === "verified" &&
                    inspection.signalId === selectedSignal.id && (
                      <div className="puls-state-enter mt-5 border-t border-[#222B40] pt-4">
                        <div className="flex flex-wrap items-center justify-between gap-2">
                          <div className="flex items-center gap-2">
                            {inspection.matched ? (
                              <span className="inline-flex items-center gap-1.5 rounded-md border border-[#34E5C0]/40 bg-[#34E5C0]/10 px-2.5 py-1 text-[12.5px] font-semibold text-[#34E5C0]">
                                <ShieldCheck
                                  className="h-3.5 w-3.5"
                                  aria-hidden="true"
                                />
                                <span>SHA-256 MATCH</span>
                              </span>
                            ) : (
                              <span className="inline-flex items-center gap-1.5 rounded-md border border-[#F87171]/40 bg-[#F87171]/10 px-2.5 py-1 text-[12.5px] font-semibold text-[#F87171]">
                                <ShieldAlert
                                  className="h-3.5 w-3.5"
                                  aria-hidden="true"
                                />
                                <span>SHA-256 MISMATCH</span>
                              </span>
                            )}
                            <span className="text-[13px] text-[#9AA6C0]">
                              {inspection.hasStanceOrThesis
                                ? "Warning: plaintext fields detected"
                                : "Confirmed: stance and thesis absent in Walrus blob"}
                            </span>
                          </div>
                          <span className="tabular-nums font-mono-code text-[12px] text-[#9AA6C0]">
                            {inspection.byteLength?.toLocaleString("en-US")}{" "}
                            bytes
                            {inspection.accessControl
                              ? ` · ${inspection.accessControl}`
                              : ""}
                          </span>
                        </div>

                        <p className="font-mono-code mt-2 break-all text-[12px] text-[#34E5C0]">
                          Computed: {inspection.computedSha256}
                        </p>

                        {inspection.prettyJson && (
                          <pre className="no-scrollbar font-mono-code mt-3 max-h-60 overflow-auto rounded-xl border border-[#222B40] bg-[#0A0E1A] p-4 text-[12px] leading-[1.55] text-[#EAF0FF]">
                            <code>{inspection.prettyJson}</code>
                          </pre>
                        )}
                      </div>
                    )}
                </div>
              ) : (
                <p className="text-[14px] text-[#9AA6C0]">
                  No sealed signals on Walrus Mainnet are available right now.
                </p>
              )}
            </div>
          </div>
        </div>
      </div>
    </section>
  );
}
