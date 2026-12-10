import { Suspense } from "react";
import { SmoothScrollProvider } from "@/components/SmoothScrollProvider";
import { Navbar } from "@/components/Navbar";
import { ScrollStoryStage } from "@/components/ScrollStoryStage";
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
  BASELINE_LIVE_SIGNALS,
  BASELINE_MEMORY_EVAL_STATS,
  BASELINE_PROOFS,
  BASELINE_STATS,
  MORSE_PUBLICATION_SLUG,
  PULS_WALRUS_REGISTRY_ADDRESS,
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
  ok: true,
  totalProofs: BASELINE_STATS.totalProofs ?? 853,
  registryAddress: PULS_WALRUS_REGISTRY_ADDRESS,
  publicationSlug: MORSE_PUBLICATION_SLUG,
  explorerUrl: `${ARCSCAN_BASE}/address/${PULS_WALRUS_REGISTRY_ADDRESS}`,
  proofs: BASELINE_PROOFS,
  source: "baseline",
};

function HeroMetricsLine({
  stats,
  proofCount,
}: {
  stats: PulsStats;
  proofCount?: number;
}) {
  const displayProofs =
    proofCount ?? stats.totalProofs ?? BASELINE_PROOF_FEED.totalProofs;

  return (
    <p className="tabular-nums inline-block rounded-full border border-[#222B40]/85 bg-[#0A0E1A]/80 px-4 py-1.5 text-[14px] text-[#9AA6C0] shadow-[0_10px_28px_rgba(0,0,0,0.45)] backdrop-blur-md">
      <span className="font-semibold text-[#EAF0FF]">
        {stats.totalTrades.toLocaleString("en-US")}
      </span>{" "}
      trades settled ·{" "}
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
      Walrus proofs
    </p>
  );
}

async function LiveHeroMetrics() {
  const [stats, proofFeed] = await Promise.all([
    fetchPulsStats(),
    fetchProofFeed(8),
  ]);
  return (
    <HeroMetricsLine
      stats={stats}
      proofCount={stats.totalProofs ?? proofFeed.totalProofs}
    />
  );
}

async function LiveAgentEconomy() {
  const [stats, roster, pnl] = await Promise.all([
    fetchPulsStats(),
    fetchAgentRoster(),
    fetchAgentPnl("all"),
  ]);
  return <AgentEconomySection stats={stats} roster={roster} pnl={pnl} />;
}

async function LiveTractionAndProofs() {
  const [stats, proofFeed] = await Promise.all([
    fetchPulsStats(),
    fetchProofFeed(8),
  ]);
  return <TractionAndProofs stats={stats} proofFeed={proofFeed} />;
}

async function LiveSignalVault() {
  const signalsData = await fetchLiveSignals(6);
  return <SignalVaultShowcase signalsData={signalsData} />;
}

async function LiveMemoryEval() {
  const memoryStats = await fetchMemoryEvalStats();
  return <WalrusMemoryEvalSection initialStats={memoryStats} />;
}

export default function Home() {
  return (
    <SmoothScrollProvider>
      <div className="min-h-screen bg-[#0A0E1A] text-[#EAF0FF]">
        <Navbar />
        <main>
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
                initialStats={BASELINE_MEMORY_EVAL_STATS}
              />
            }
          >
            <LiveMemoryEval />
          </Suspense>
          <Suspense
            fallback={<SignalVaultShowcase signalsData={BASELINE_LIVE_SIGNALS} />}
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
