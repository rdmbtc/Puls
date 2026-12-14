import Image from "next/image";
import { ArrowDown, Database, FileText, Fingerprint } from "lucide-react";
import {
  cleanAgentDisplayName, getAgentAvatarSrc, getProofArcNetworkLabel,
  getProofStorageNetwork, getProofSuiTxUrl, type ProofFeedResult, type ProofNetwork,
} from "@/lib/puls-data";
import { describeReceiptQuestion } from "@/lib/receipt-question";
import styles from "./LandingHero.module.css";
import compactStyles from "./HeroReceiptPreview.module.css";

export function HeroReceiptPreview({ feed, pending = false, compact = false, network = "mainnet" }: {
  feed: ProofFeedResult;
  pending?: boolean;
  compact?: boolean;
  network?: ProofNetwork;
}) {
  const proof = feed.proofs[0];
  const proofLink = proof
    ? `/?network=${network}&proof=${encodeURIComponent(proof.blobId)}#proofs`
    : network === "testnet" ? "#proofs" : "#mainnet";
  const actor = proof ? cleanAgentDisplayName(proof.actor) || "Puls agent" : "Agent reasoning";
  const avatar = proof ? getAgentAvatarSrc(actor) : null;
  const question = describeReceiptQuestion(
    proof?.question || proof?.marketSlug?.replaceAll("-", " ") || "",
  );

  if (compact) {
    return (
      <article className={`${styles.receipt} ${compactStyles.receipt}`} aria-labelledby="story-receipt-title" aria-busy={pending}>
        <div className={`${styles.receiptToolbar} ${compactStyles.toolbar}`}>
          <span><Fingerprint size={14} aria-hidden="true" />Agent receipt</span>
          <span className={styles.receiptStatus}>
            {proof && <span />}{proof ? "Published record" : pending ? "Loading feed" : "Receipt unavailable"}
          </span>
        </div>
        <div className={compactStyles.body}>
          {avatar && <Image src={avatar} alt="" width={28} height={28} className={compactStyles.avatar} />}
          <div>
            <h3 id="story-receipt-title" className={compactStyles.title}>
              {question.title || (proof ? "Published agent receipt" : "Agent reasoning and evidence")}
            </h3>
            {proof && <p className={compactStyles.actor}>{actor}{proof.morseEntryId ? ` · Morse #${proof.morseEntryId}` : ""}</p>}
          </div>
        </div>
        <a href={proofLink} className={`${styles.receiptAction} ${compactStyles.action}`}>
          {proof ? "Inspect this receipt" : "Open Proof Lab"}
          <ArrowDown size={16} aria-hidden="true" />
        </a>
      </article>
    );
  }

  const hash = proof?.sha256Hash?.trim().replace(/^0x/i, "");
  const hashGroups = hash && /^[0-9a-f]{64}$/i.test(hash) ? hash.match(/.{8}/g) : null;
  const storage = proof ? getProofStorageNetwork(proof) : undefined;
  const publication = proof ? getProofSuiTxUrl(proof) : undefined;

  return (
    <article className={`${styles.receipt} app-frame`} aria-labelledby="hero-receipt-title" aria-busy={pending}>
      <div className={styles.receiptToolbar}>
        <span><Fingerprint size={16} aria-hidden="true" />Agent receipt</span>
        <span className={styles.receiptStatus}><span />{proof ? "Published record" : pending ? "Loading feed" : "Proof explorer"}</span>
      </div>
      <div className={styles.receiptBody}>
        <div className={styles.actor}>
          {avatar ? <Image src={avatar} alt="" width={42} height={42} className={styles.avatar} /> : <span className={styles.avatarFallback}><FileText size={21} aria-hidden="true" /></span>}
          <div><p>{actor}</p><span>{proof?.morseEntryId ? `Morse #${proof.morseEntryId}` : "A decision trail you can inspect"}</span></div>
          {proof && <span className={styles.side} data-side={proof.side}>{proof.side}</span>}
        </div>
        <h2 id="hero-receipt-title" className={styles.receiptTitle}>
          {question.title || "See what an agent leaves behind."}
        </h2>
        {question.snapshot && (
          <p className={styles.receiptTime}>
            <time dateTime={question.snapshot.dateTime}>{question.snapshot.label}</time>
          </p>
        )}
        {!proof && (
          <p className={styles.receiptIntro}>
            {pending ? "Loading the latest published receipt…" : "The receipt feed is temporarily unavailable."}
          </p>
        )}
        <dl className={styles.evidence} aria-label="Receipt evidence">
          <div><Database size={17} aria-hidden="true" /><dt>Reasoning</dt><dd>{storage ? `Walrus ${storage === "mainnet" ? "Mainnet" : "Testnet"}` : proof ? "Network unavailable" : "Walrus"}</dd></div>
          <div><FileText size={17} aria-hidden="true" /><dt>Publication</dt><dd>{publication ? `Sui ${new URL(publication).pathname.split("/")[1] === "mainnet" ? "Mainnet" : "Testnet"}` : proof ? "Receipt unavailable" : "Sui"}</dd></div>
          <div><Fingerprint size={17} aria-hidden="true" /><dt>Settlement</dt><dd>{proof ? getProofArcNetworkLabel(proof) : "Arc"}</dd></div>
        </dl>
        <div className={styles.fingerprint}>
          <p>Published SHA-256</p>
          {hashGroups ? (
            <code className={styles.hashValue}>{hashGroups.map((group, index) => <span key={index}>{group}</span>)}</code>
          ) : (
            <p className={styles.hashPlaceholder}>
              {pending ? "Loading fingerprint…" : proof ? "Fingerprint unavailable" : "Choose a receipt in the Proof Lab"}
            </p>
          )}
        </div>
      </div>
      <a href={proofLink} className={styles.receiptAction}>
        Open Proof Lab <span>No wallet required <ArrowDown size={17} aria-hidden="true" /></span>
      </a>
    </article>
  );
}
