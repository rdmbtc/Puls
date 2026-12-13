import { Suspense } from "react";
import type { Metadata } from "next";
import { connection } from "next/server";
import { SmoothScrollProvider } from "@/components/SmoothScrollProvider";
import { Navbar } from "@/components/Navbar";
import { HeroReceiptPreview } from "@/components/HeroReceiptPreview";
import { ScrollStoryStage } from "@/components/ScrollStoryStage";
import { MainnetProofJourney } from "@/components/MainnetProofJourney";
import { AgentEconomySection } from "@/components/AgentEconomySection";
import { TractionAndProofs } from "@/components/TractionAndProofs";
import { WalrusMemoryEvalSection } from "@/components/WalrusMemoryEvalSection";
import { MainnetAgentMemory } from "@/components/MainnetAgentMemory";
import VegaCollectiveMemory from "@/components/VegaCollectiveMemory";
import { fetchProductionProofFeed, loadMainnetMemoryRun } from "@/lib/mainnet-memory.server";
import { SignalVaultShowcase } from "@/components/SignalVaultShowcase";
import { DeveloperSection } from "@/components/DeveloperSection";
import { FaqSection } from "@/components/FaqSection";
import { Footer } from "@/components/Footer";
import { SiteStructuredData } from "@/components/SiteStructuredData";
import {
  ARCSCAN_BASE,
  BASELINE_AGENT_PNL,
  BASELINE_AGENT_ROSTER,
  EMPTY_LIVE_SIGNALS,
  EMPTY_MEMORY_EVAL_STATS,
  MORSE_PUBLICATION_SLUG,
  PENDING_STATS,
  fetchAgentPnl,
  fetchAgentRoster,
  fetchLiveSignals,
  fetchMemoryEvalStats,
  fetchPulsStats,
  formatPulsStatsUpdatedAt,
  type ProofFeedResult,
  type PulsStats,
} from "@/lib/puls-data";

export const metadata: Metadata = {
  alternates: { canonical: "/" },
  robots: {
    index: true,
    follow: true,
    googleBot: {
      index: true,
      follow: true,
      "max-image-preview": "large",
      "max-snippet": -1,
      "max-video-preview": -1,
    },
  },
};

const BASELINE_PROOF_FEED: ProofFeedResult = {
  ok: false,
  totalProofs: 0,
  registryAddress: "",
  publicationSlug: MORSE_PUBLICATION_SLUG,
  explorerUrl: ARCSCAN_BASE,
  proofs: [],
  source: "baseline",
};

function HeroMetricsLine({ stats }: { stats: PulsStats }) {
  return (
    <>
      <dl>
        <div><dt>Total trades</dt><dd>{stats.totalTrades?.toLocaleString("en-US") ?? "—"}</dd></div>
        <div>
          <dt>USDC volume</dt>
          <dd>
            {stats.totalVolumeUsdc?.toLocaleString("en-US", { style: "currency", currency: "USD" }) ?? "—"}
          </dd>
        </div>
        <div><dt>x402 payments</dt><dd>{stats.nanopaymentsCount?.toLocaleString("en-US") ?? "—"}</dd></div>
      </dl>
      <p>
        {stats.source === "pending"
          ? "Loading protocol activity…"
          : stats.source === "baseline"
            ? "Historical protocol snapshot"
          : formatPulsStatsUpdatedAt(stats.updatedAt) ?? "Latest reported protocol activity"}
      </p>
    </>
  );
}

async function LiveHeroMetrics() {
  await connection();
  const stats = await fetchPulsStats();
  return <HeroMetricsLine stats={stats} />;
}

async function LiveStoryReceipt() {
  await connection();
  const feed = await fetchProductionProofFeed(8);
  return <HeroReceiptPreview feed={feed} compact />;
}

async function LiveProofJourney() {
  await connection();
  const feed = await fetchProductionProofFeed(8);
  return <MainnetProofJourney feed={feed} />;
}

async function LiveAgentEconomy() {
  await connection();
  const [stats, roster, pnl] = await Promise.all([
    fetchPulsStats(),
    fetchAgentRoster(),
    fetchAgentPnl("all"),
  ]);
  return <AgentEconomySection stats={stats} roster={roster} pnl={pnl} />;
}

async function LiveTractionAndProofs() {
  await connection();
  const [stats, proofFeed] = await Promise.all([
    fetchPulsStats(),
    fetchProductionProofFeed(8),
  ]);
  return <TractionAndProofs stats={stats} proofFeed={proofFeed} />;
}

async function LiveSignalVault() {
  await connection();
  const signalsData = await fetchLiveSignals(6);
  return <SignalVaultShowcase signalsData={signalsData} />;
}

async function LiveMemoryEval() {
  await connection();
  const run = await loadMainnetMemoryRun();
  if (run) return <MainnetAgentMemory run={run} />;
  const memoryStats = await fetchMemoryEvalStats();
  return <WalrusMemoryEvalSection initialStats={memoryStats} />;
}

export default function Home() {
  return (
    <SmoothScrollProvider>
      <div className="min-h-screen bg-[#0A0E1A] text-[#EAF0FF]">
        <Navbar />
        <SiteStructuredData />
        <main id="main-content">
          <ScrollStoryStage
            receiptSlot={
              <Suspense fallback={<HeroReceiptPreview feed={BASELINE_PROOF_FEED} pending compact />}>
                <LiveStoryReceipt />
              </Suspense>
            }
            metricsSlot={
              <Suspense
                fallback={
                  <HeroMetricsLine stats={PENDING_STATS} />
                }
              >
                <LiveHeroMetrics />
              </Suspense>
            }
          />
          <Suspense fallback={<MainnetProofJourney feed={BASELINE_PROOF_FEED} />}>
            <LiveProofJourney />
          </Suspense>
          <Suspense
            fallback={
              <AgentEconomySection
                stats={PENDING_STATS}
                roster={BASELINE_AGENT_ROSTER}
                pnl={BASELINE_AGENT_PNL}
              />
            }
          >
            <LiveAgentEconomy />
          </Suspense>
          <Suspense
            fallback={
              <TractionAndProofs
                stats={PENDING_STATS}
                proofFeed={BASELINE_PROOF_FEED}
              />
            }
          >
            <LiveTractionAndProofs />
          </Suspense>
          <Suspense
            fallback={
              <WalrusMemoryEvalSection
                initialStats={EMPTY_MEMORY_EVAL_STATS}
              />
            }
          >
            <LiveMemoryEval />
          </Suspense>
          <VegaCollectiveMemory />
          <Suspense
            fallback={<SignalVaultShowcase signalsData={EMPTY_LIVE_SIGNALS} />}
          >
            <LiveSignalVault />
          </Suspense>
          <DeveloperSection />
          <FaqSection />
        </main>
        <Footer />
      </div>
    </SmoothScrollProvider>
  );
}
