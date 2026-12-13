import { Suspense } from "react";
import { connection } from "next/server";
import { SmoothScrollProvider } from "@/components/SmoothScrollProvider";
import { Navbar } from "@/components/Navbar";
import { ScrollStoryStage } from "@/components/ScrollStoryStage";
import { MainnetProofJourney } from "@/components/MainnetProofJourney";
import { AgentEconomySection } from "@/components/AgentEconomySection";
import { TractionAndProofs } from "@/components/TractionAndProofs";
import { WalrusMemoryEvalSection } from "@/components/WalrusMemoryEvalSection";
import { SignalVaultShowcase } from "@/components/SignalVaultShowcase";
import { DeveloperSection } from "@/components/DeveloperSection";
import { FaqSection } from "@/components/FaqSection";
import { Footer } from "@/components/Footer";
import {
  ARCSCAN_BASE,
  BASELINE_AGENT_PNL,
  BASELINE_AGENT_ROSTER,
  EMPTY_LIVE_SIGNALS,
  EMPTY_MEMORY_EVAL_STATS,
  BASELINE_STATS,
  MORSE_PUBLICATION_SLUG,
  fetchAgentPnl,
  fetchAgentRoster,
  fetchLiveSignals,
  fetchMemoryEvalStats,
  fetchProofFeed,
  fetchPulsStats,
  type ProofFeedResult,
  type PulsStats,
} from "@/lib/puls-data";

const BASELINE_PROOF_FEED: ProofFeedResult = {
  ok: false,
  totalProofs: 0,
  registryAddress: "",
  publicationSlug: MORSE_PUBLICATION_SLUG,
  explorerUrl: ARCSCAN_BASE,
  proofs: [],
  source: "baseline",
};

function HeroMetricsLine({
  stats,
  proofCount,
}: {
  stats: PulsStats;
  proofCount?: number;
}) {
  const displayProofs = proofCount ?? BASELINE_PROOF_FEED.totalProofs;

  return (
    <p className="tabular-nums inline-block max-w-full rounded-2xl border border-[#222B40]/85 bg-[#0A0E1A]/80 px-4 py-2 text-[12px] leading-relaxed text-[#BAC5D9] shadow-[0_10px_28px_rgba(0,0,0,0.45)] backdrop-blur-md sm:rounded-full sm:text-[13px]">
      <span className="font-semibold text-[#EAF0FF]">
        {stats.totalTrades.toLocaleString("en-US")}
      </span>{" "}
      total trades ·{" "}
      <span className="font-semibold text-[#34E5C0]">
        ${Math.round(stats.totalVolumeUsdc).toLocaleString("en-US")}
      </span>{" "}
      USDC volume ·{" "}
      <span className="font-semibold text-[#EAF0FF]">
        {stats.nanopaymentsCount.toLocaleString("en-US")}
      </span>{" "}
      x402 nanopayments ·{" "}
      <span className="font-semibold text-[#34E5C0]">
        {displayProofs.toLocaleString("en-US")}
      </span>{" "}
      proofs in feed{stats.source === "baseline" ? " · Snapshot" : " · Protocol totals"}
    </p>
  );
}

async function LiveHeroMetrics() {
  await connection();
  const [stats, proofFeed] = await Promise.all([
    fetchPulsStats(),
    fetchProofFeed(8),
  ]);
  return (
    <HeroMetricsLine
      stats={stats}
      proofCount={proofFeed.proofs.length}
    />
  );
}

async function LiveProofJourney() {
  await connection();
  const feed = await fetchProofFeed(8);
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
    fetchProofFeed(8),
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
  const memoryStats = await fetchMemoryEvalStats();
  return <WalrusMemoryEvalSection initialStats={memoryStats} />;
}

export default function Home() {
  return (
    <SmoothScrollProvider>
      <div className="min-h-screen bg-[#0A0E1A] text-[#EAF0FF]">
        <Navbar />
        <main id="main-content">
          <ScrollStoryStage
            metricsSlot={
              <Suspense
                fallback={
                  <HeroMetricsLine
                    stats={BASELINE_STATS}
                    proofCount={BASELINE_PROOF_FEED.totalProofs}
                  />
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
                stats={BASELINE_STATS}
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
                stats={BASELINE_STATS}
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
