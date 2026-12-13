/* eslint-disable @next/next/no-img-element */
"use client";

import { useEffect, useRef, useState, type MouseEvent } from "react";
import {
  ArrowDown, ArrowRight, ArrowUpRight, Check, ChevronLeft, ChevronRight,
  Copy, Database, FileCheck2, Fingerprint, FlaskConical, Loader2,
  RotateCcw, ShieldAlert, ShieldCheck,
} from "lucide-react";
import {
  cleanAgentDisplayName, getAgentAvatarSrc, getProofArcNetworkLabel,
  getProofArcTxUrl, getProofStorageNetwork, getProofSuiTxUrl, getProofWalrusUrl,
  type ProofFeedResult,
} from "@/lib/puls-data";
import { describeReceiptQuestion } from "@/lib/receipt-question";
import { computeSha256Hex, fetchWalrusBlobBytes, normalizeHexHash, tamperSingleByte } from "@/components/walrus-crypto";
import { useLenisRef } from "@/components/SmoothScrollProvider";
import styles from "./MainnetProofJourney.module.css";

type IntegrityState = {
  blobId: string;
  status: "checking" | "mutating" | "match" | "mismatch" | "error";
  hash?: string;
  originalHash?: string;
  originalBytes?: ArrayBuffer;
  tampered?: boolean;
  byteOffset?: number;
  alteredByte?: number;
  error?: string;
};

function CopyValue({ value, label }: { value: string; label: string }) {
  const [message, setMessage] = useState("");
  const [copiedValue, setCopiedValue] = useState("");
  const copied = copiedValue === value;
  return <>
    <button type="button" aria-label={`Copy ${label}`} onClick={async () => {
      try {
        await navigator.clipboard.writeText(value);
        setCopiedValue(value);
        setMessage(`${label} copied`);
      } catch {
        setCopiedValue("");
        setMessage("Copy unavailable. Select the displayed value to copy it.");
      }
    }} className={styles.copyButton}>
      {copied ? <Check size={14} aria-hidden="true" /> : <Copy size={14} aria-hidden="true" />}
      {copied ? "Copied" : "Copy"}
    </button>
    <span role="status" className="sr-only">{message}</span>
  </>;
}

function HashValue({ value, reference }: { value?: string; reference?: string }) {
  return <code className={styles.hashValue}>
    {value ? value.replace(/^0x/, "").match(/.{1,4}/g)?.map((chunk, index) => (
      <span key={index} className={reference && chunk !== reference.replace(/^0x/, "").slice(index * 4, index * 4 + 4) ? styles.changedHash : undefined}>{chunk}</span>
    )) : <span className={styles.hashPlaceholder}>Run the check to calculate the fingerprint</span>}
  </code>;
}

export function MainnetProofJourney({ feed }: { feed: ProofFeedResult }) {
  const [selectedBlob, setSelectedBlob] = useState("");
  const [integrity, setIntegrity] = useState<IntegrityState | null>(null);
  const requestRef = useRef(0);
  const lenisRef = useLenisRef();
  const proofs = feed.proofs;
  const proofIndex = Math.max(0, proofs.findIndex((item) => item.blobId === selectedBlob));
  const proof = proofs[proofIndex];
  const suiUrl = proof ? getProofSuiTxUrl(proof) : undefined;
  const arcUrl = proof?.anchorTxHash ? getProofArcTxUrl(proof, proof.anchorTxHash) : undefined;
  const actor = proof ? cleanAgentDisplayName(proof.actor) || proof.actor : "Awaiting a receipt";
  const avatar = proof ? getAgentAvatarSrc(actor) : null;
  const question = describeReceiptQuestion(
    proof?.question || proof?.marketSlug.replaceAll("-", " ") || "The next receipt appears here when the mainnet feed is available.",
  );
  const current = integrity?.blobId === proof?.blobId ? integrity : null;
  const checking = current?.status === "checking";
  const busy = checking || current?.status === "mutating";
  const expected = normalizeHexHash(proof?.sha256Hash);
  const bytes = current?.originalBytes ? new Uint8Array(current.originalBytes) : undefined;
  const previewOffset = current?.tampered ? Math.max(0, (current.byteOffset ?? 0) - 5) : 0;
  const previewBytes = bytes ? Array.from(bytes.slice(previewOffset, previewOffset + 12)) : [];
  const changedDigits = current?.hash ? Array.from(current.hash.replace(/^0x/, "")).filter((char, i) => char !== expected.replace(/^0x/, "")[i]).length : 0;
  const networks = [
    { name: "Walrus", role: "Reasoning stored", icon: Database, label: proof ? getProofStorageNetwork(proof) === "mainnet" ? "Mainnet" : getProofStorageNetwork(proof) === "testnet" ? "Testnet" : "Network not recorded" : "Awaiting receipt", href: proof ? getProofWalrusUrl(proof) : undefined },
    { name: "Sui", role: "Publication receipt", icon: FileCheck2, label: suiUrl ? new URL(suiUrl).pathname.split("/")[1] === "mainnet" ? "Mainnet" : "Testnet" : "Network not recorded", href: suiUrl },
    { name: "Arc", role: "Settlement anchor", icon: Fingerprint, label: proof ? getProofArcNetworkLabel(proof).replace(/^Arc /, "") : "Network not recorded", href: arcUrl },
  ];

  useEffect(() => () => { requestRef.current += 1; }, []);

  function selectReceipt(blobId: string) {
    requestRef.current += 1;
    setSelectedBlob(blobId);
    setIntegrity(null);
  }

  async function checkIntegrity() {
    if (!proof?.sha256Hash || busy) return;
    const request = ++requestRef.current;
    const blobId = proof.blobId;
    setIntegrity({ blobId, status: "checking" });
    try {
      const fetched = await fetchWalrusBlobBytes(blobId, { network: getProofStorageNetwork(proof) });
      const hash = await computeSha256Hex(fetched.bytes);
      if (request !== requestRef.current) return;
      setIntegrity({ blobId, status: hash === normalizeHexHash(proof.sha256Hash) ? "match" : "mismatch", hash, originalHash: hash, originalBytes: fetched.bytes, tampered: false });
    } catch (error) {
      if (request !== requestRef.current) return;
      setIntegrity({ blobId, status: "error", error: error instanceof Error ? error.message : "Could not retrieve this receipt. Try again." });
    }
  }

  async function toggleTamper() {
    if (!proof || !current?.originalBytes?.byteLength || !current.originalHash || busy) return;
    const request = ++requestRef.current;
    const snapshot = current;
    setIntegrity({ ...snapshot, status: "mutating" });
    try {
      const altered = !snapshot.tampered;
      const mutation = altered ? tamperSingleByte(snapshot.originalBytes!) : undefined;
      const hash = mutation ? await computeSha256Hex(mutation.tamperedBytes) : snapshot.originalHash!;
      if (request !== requestRef.current) return;
      setIntegrity({ ...snapshot, status: hash === expected ? "match" : "mismatch", hash, tampered: altered, byteOffset: mutation?.byteOffset, alteredByte: mutation ? new Uint8Array(mutation.tamperedBytes)[mutation.byteOffset] : undefined });
    } catch (error) {
      if (request !== requestRef.current) return;
      setIntegrity({ ...snapshot, status: "error", error: error instanceof Error ? error.message : "Could not calculate the modified fingerprint. Try the check again." });
    }
  }

  function openFullVerifier(event: MouseEvent<HTMLAnchorElement>) {
    if (!proof || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
    event.preventDefault();
    const url = new URL(window.location.href);
    url.searchParams.set("proof", proof.blobId);
    url.hash = "proofs";
    window.history.replaceState(null, "", url);
    window.dispatchEvent(new Event("hashchange"));
    const target = document.getElementById("proofs");
    if (!target) return;
    const reduced = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    if (lenisRef?.current) lenisRef.current.scrollTo(target, { offset: -100, immediate: reduced });
    else target.scrollIntoView({ behavior: reduced ? "instant" : "smooth", block: "start" });
  }

  return <section id="mainnet" aria-labelledby="mainnet-title" className={styles.section}>
    <div className={styles.wrap}>
      <div className={styles.heading}>
        <div>
          <p className={styles.eyebrow}><span />THE PROOF IS IN THE BYTES</p>
          <h2 id="mainnet-title" className="font-display">One byte changes <span>everything.</span></h2>
        </div>
        <p className={styles.intro}>A real agent. A real receipt. Check the original, then change one byte and watch its fingerprint change.</p>
      </div>

      <div className={`${styles.lab} app-frame`} data-state={current?.tampered ? "tampered" : current?.status || "idle"}>
        <div className={styles.toolbar}>
          <span className={styles.labName}><FlaskConical size={16} aria-hidden="true" />PULS <span>/</span> PROOF LAB</span>
          <span className={styles.walletNote}><span />No wallet required</span>
        </div>

        <ol className={styles.trail} aria-label="Receipt evidence trail">
          {networks.map((item, index) => {
            const Icon = item.icon;
            const content = <><span className={styles.nodeIcon}><Icon size={19} aria-hidden="true" /></span><span className={styles.nodeText}><span className={styles.nodeTitle}>{item.name}<span>{item.label}</span></span><span className={styles.nodeRole}>{item.role}</span></span>{item.href && <ArrowUpRight size={15} className={styles.nodeArrow} aria-hidden="true" />}</>;
            return <li key={item.name} className={styles.trailNode}>{index > 0 && <span className={styles.connector} aria-hidden="true"><ArrowRight size={13} /></span>}{item.href ? <a href={item.href} target="_blank" rel="noopener noreferrer" aria-label={`Open ${item.name} evidence: ${item.label}`}>{content}</a> : <div className={styles.unavailableNode}>{content}</div>}</li>;
          })}
        </ol>

        <div className={styles.workbench}>
          <div className={styles.receipt}>
            <div className={styles.receiptTop}><span className={styles.microLabel}>SELECTED RECEIPT</span><span className={styles.receiptCount}>{proofs.length ? `${String(proofIndex + 1).padStart(2, "0")} / ${String(proofs.length).padStart(2, "0")}` : "—"}</span></div>
            <div className={styles.actor}>
              {avatar ? <img src={avatar} alt="" width={36} height={36} loading="lazy" /> : <span className={styles.avatarFallback}><Fingerprint size={18} aria-hidden="true" /></span>}
              <div><p>{actor}</p><span>{proof?.collection?.replaceAll("-", " ") || "Verifiable agent receipt"}</span></div>
              <span className={styles.side}>{proof?.side || "RECEIPT"}</span>
            </div>
            <h3 className={styles.question}>{question.title}</h3>
            {question.snapshot && <p className={styles.questionDetail}><time dateTime={question.snapshot.dateTime}>{question.snapshot.label}</time></p>}
            {question.rule && <p className={styles.questionDetail}>{question.rule}</p>}
            <div className={styles.blobLabel}><span>Walrus Blob ID</span>{proof && <CopyValue key={proof.blobId} value={proof.blobId} label="Blob ID" />}</div>
            <p className={styles.blobValue}>{proof?.blobId || "Awaiting mainnet feed"}</p>
            <div className={styles.receiptNav}><span>{feed.source === "live" && proofs.length ? <><span className={styles.liveDot} />Live receipt feed</> : "Mainnet receipt feed"}</span><div><button type="button" aria-label="Previous receipt" disabled={proofIndex === 0} onClick={() => selectReceipt(proofs[proofIndex - 1].blobId)}><ChevronLeft size={16} aria-hidden="true" /></button><button type="button" aria-label="Next receipt" disabled={proofIndex >= proofs.length - 1} onClick={() => selectReceipt(proofs[proofIndex + 1].blobId)}><ChevronRight size={16} aria-hidden="true" /></button></div></div>
          </div>

          <div className={styles.experiment} aria-busy={busy}>
            <div className={styles.experimentTitle}><span className={styles.microLabel}>SHA-256 FINGERPRINT</span><span className={styles.algorithm}><Fingerprint size={13} aria-hidden="true" />Browser WebCrypto</span></div>
            <div className={styles.hashRow}><div className={styles.hashLabel}><span><span className={styles.hashDot} />Published commitment</span>{expected && <CopyValue value={expected} label="SHA-256 hash" />}</div><HashValue value={expected || undefined} /></div>
            <div className={styles.hashRow}><div className={styles.hashLabel}><span><span className={`${styles.hashDot} ${styles.computedDot}`} />{current?.tampered ? "After changing one byte" : "Computed from Walrus bytes"}</span><span className={styles.comparisonLabel}>{busy ? "CALCULATING" : current?.status === "match" ? "MATCH" : current?.hash ? `${changedDigits} / 64 CHANGED` : "AWAITING CHECK"}</span></div><HashValue value={current?.hash} reference={expected} /></div>
            <div className={styles.bytePreview} aria-label={current?.tampered ? "Byte preview with one changed byte" : "Original byte preview"}><span className={styles.byteCaption}>{bytes ? `${bytes.byteLength.toLocaleString("en-US")} BYTES` : "ORIGINAL BYTES"}</span><div aria-hidden="true">{Array.from({ length: 12 }, (_, i) => <span key={i} className={current?.tampered && current.byteOffset === i + previewOffset ? styles.changedByte : undefined}>{previewBytes[i] === undefined ? "··" : (current?.tampered && current.byteOffset === i + previewOffset ? current.alteredByte! : previewBytes[i]).toString(16).padStart(2, "0")}</span>)}</div></div>
          </div>
        </div>

        <div className={styles.actionBar}>
          <div className={styles.result} role="status" aria-live="polite">
            {busy ? <Loader2 size={21} className="animate-spin" aria-hidden="true" /> : current?.status === "match" ? <ShieldCheck size={21} aria-hidden="true" /> : current?.status === "mismatch" || current?.status === "error" ? <ShieldAlert size={21} aria-hidden="true" /> : <Fingerprint size={21} aria-hidden="true" />}
            <div><p>{checking ? "Checking original bytes…" : current?.status === "mutating" ? "Recalculating the fingerprint…" : current?.tampered ? "One byte changed. A different fingerprint." : current?.status === "match" ? "SHA-256 matches" : current?.status === "mismatch" ? "The bytes do not match" : current?.status === "error" ? "Could not complete the check" : "Your browser is the verifier."}</p><span>{current?.error || (current?.tampered ? "Local experiment only. The stored receipt stays intact." : current?.status === "match" ? "Original bytes verified. Arc confirmation is a separate check." : "Fetch the original bytes. Compare the hash yourself.")}</span></div>
          </div>
          <div className={styles.actions}>
            {current?.originalBytes && (current.originalHash === expected || current.tampered) && <button type="button" onClick={() => void toggleTamper()} disabled={busy || !bytes?.byteLength} className={styles.tamperButton}>{current.tampered ? <RotateCcw size={15} aria-hidden="true" /> : <FlaskConical size={15} aria-hidden="true" />}{current.tampered ? "Restore original" : "Change one byte"}</button>}
            <button type="button" disabled={!proof?.sha256Hash || busy} onClick={() => void checkIntegrity()} className={styles.verifyButton}>{checking ? <Loader2 size={16} className="animate-spin" aria-hidden="true" /> : <ShieldCheck size={16} aria-hidden="true" />}{checking ? "Verifying receipt…" : current ? "Check integrity again" : "Check integrity"}</button>
          </div>
        </div>
      </div>

      <div className={styles.sectionFooter}><p>Storage, publication and settlement keep their own network records.</p><a href={proof ? `/?proof=${encodeURIComponent(proof.blobId)}#proofs` : "#proofs"} onClick={openFullVerifier}>Inspect the full proof<ArrowDown size={15} aria-hidden="true" /></a></div>
    </div>
  </section>;
}
