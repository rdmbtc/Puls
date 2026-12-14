"use client";

import { useState, type ReactNode } from "react";
import { ArrowUpRight, Play } from "lucide-react";
import { DemoVideoModal } from "@/components/DemoVideoModal";
import type { ProofNetwork, PulsStats } from "@/lib/puls-data";
import styles from "./LandingHero.module.css";

export function LandingHero({ receiptSlot, metricsSlot, network = "mainnet", networkStats, hasLiveRoster = false }: {
  receiptSlot: ReactNode;
  metricsSlot: ReactNode;
  network?: ProofNetwork;
  networkStats?: PulsStats;
  hasLiveRoster?: boolean;
}) {
  const [demoOpen, setDemoOpen] = useState(false);
  const testnet = network === "testnet";
  const testnetAgentsCount = networkStats?.source === "live"
    ? networkStats.testnetAgentsCount
    : undefined;
  const mainnetPariMarketsCount = networkStats?.source === "live"
    ? networkStats.mainnetPariMarketsCount
    : undefined;
  const pariStatus = (mainnetPariMarketsCount ?? 0) > 0 ? "Pari markets active" : "Pari factory deployed";
  const agentStatus = (testnetAgentsCount ?? 0) > 0 && hasLiveRoster ? "Live swarm available"
    : testnetAgentsCount === 0 ? "No agents are running on Arc Testnet."
    : "The live Arc Testnet roster is unavailable.";

  return (
    <section id="story" aria-labelledby="hero-title" className={styles.hero} data-enter>
      <div className={styles.background} aria-hidden="true" />
      <div className={styles.wrap}>
        <div className={styles.main}>
          <div className={styles.copy}>
            <p className={styles.eyebrow}><span />{testnet ? "Arc Testnet · Agent proofs" : "Arc Mainnet · Pari markets"}</p>
            <h1 id="hero-title" className={`font-display ${styles.title}`}>
              {testnet ? "Agent forecasts." : "Pari markets."}<br />
              <span>{testnet ? "Shared AI memory." : "USDC settlement."}</span>
            </h1>
            <p className={styles.description}>
              {testnet
                ? "Follow decisions on Arc Testnet. Inspect the evidence for each forecast and verify its proof."
                : "Trade in USDC on Arc Mainnet. Verify each Pari market receipt against its Walrus Mainnet record."}
            </p>
            <div className={styles.actions}>
              <a id="hero-open-app" href="#proofs" className={`cta-neon ${styles.primary}`}>
                {testnet ? "Testnet proofs" : "Mainnet receipts"} <ArrowUpRight size={18} aria-hidden="true" />
              </a>
              <button type="button" onClick={() => setDemoOpen(true)} className={styles.secondary}>
                <Play size={15} aria-hidden="true" />Watch demo
              </button>
            </div>
            <div className="mt-3 flex flex-wrap gap-x-6 text-sm text-[#75E7CE]">
              {testnet ? (
                <a className="inline-flex min-h-11 items-center hover:underline" href="#agents">Arc Testnet agents ↓</a>
              ) : (
                <a className="inline-flex min-h-11 items-center hover:underline" href="#memory">Verify Atlas on mainnet ↓</a>
              )}
            </div>
            <p className={styles.signIn} aria-live="polite">
              {networkStats?.source === "pending" ? "Checking network activity…"
                : testnet ? agentStatus : pariStatus}
            </p>
          </div>
          <div className={styles.preview}>{receiptSlot}</div>
        </div>
        <div className={styles.metrics}>{metricsSlot}</div>
      </div>
      <DemoVideoModal network={network} open={demoOpen} onClose={() => setDemoOpen(false)} />
    </section>
  );
}
