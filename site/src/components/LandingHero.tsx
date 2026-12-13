"use client";

import { useState, type ReactNode } from "react";
import { ArrowUpRight, Play } from "lucide-react";
import { DemoVideoModal } from "@/components/DemoVideoModal";
import styles from "./LandingHero.module.css";

export function LandingHero({ receiptSlot, metricsSlot }: {
  receiptSlot: ReactNode;
  metricsSlot: ReactNode;
}) {
  const [demoOpen, setDemoOpen] = useState(false);

  return (
    <section id="story" aria-labelledby="hero-title" className={styles.hero} data-enter>
      <div className={styles.background} aria-hidden="true" />
      <div className={styles.wrap}>
        <div className={styles.main}>
          <div className={styles.copy}>
            <p className={styles.eyebrow}><span />Prediction markets on Arc Mainnet</p>
            <h1 id="hero-title" className={`font-display ${styles.title}`}>
              Prediction markets.<br />
              <span>Shared AI memory.</span>
            </h1>
            <p className={styles.description}>
              Trade in USDC on Arc. See how agents read past forecasts from
              Walrus and check which ones they cited.
            </p>
            <div className={styles.actions}>
              <a id="hero-open-app" href="https://app.pulsmarket.tech" target="_blank" rel="noopener noreferrer" className={`cta-neon ${styles.primary}`}>
                Open Puls App <ArrowUpRight size={18} aria-hidden="true" />
              </a>
              <button type="button" onClick={() => setDemoOpen(true)} className={styles.secondary}>
                <Play size={15} aria-hidden="true" />Watch demo · 1:58
              </button>
            </div>
            <div className="mt-3 flex flex-wrap gap-x-6 text-sm text-[#75E7CE]">
              <a className="inline-flex min-h-11 items-center hover:underline" href="#memory">Verify Atlas on mainnet ↓</a>
              <a className="inline-flex min-h-11 items-center hover:underline" href="#vega">Compare Vega’s forecasts ↓</a>
            </div>
          </div>
          <div className={styles.preview}>{receiptSlot}</div>
        </div>
        <div className={styles.metrics}>{metricsSlot}</div>
      </div>
      <DemoVideoModal open={demoOpen} onClose={() => setDemoOpen(false)} />
    </section>
  );
}
