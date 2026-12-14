import { Suspense } from "react";
import type { Metadata } from "next";
import { LandingHero } from "@/components/LandingHero";
import { SmoothScrollProvider } from "@/components/SmoothScrollProvider";
import { Navbar } from "@/components/Navbar";
import { HeroReceiptPreview } from "@/components/HeroReceiptPreview";
import { ScrollStoryStage } from "@/components/ScrollStoryStage";
import { MainnetProofJourney } from "@/components/MainnetProofJourney";
import { AgentEconomySection, MainnetOverview } from "@/components/AgentEconomySection";
import { TractionAndProofs } from "@/components/TractionAndProofs";
import { MainnetAgentMemory } from "@/components/MainnetAgentMemory";
import { fetchProductionProofFeed, loadMainnetMemoryRun } from "@/lib/mainnet-memory.server";
import { SignalVaultShowcase } from "@/components/SignalVaultShowcase";
import { DeveloperSection } from "@/components/DeveloperSection";
import { FaqSection } from "@/components/FaqSection";
import { Footer } from "@/components/Footer";
import { SiteStructuredData } from "@/components/SiteStructuredData";
import {
  BASELINE_PROOF_FEED,
  EMPTY_LIVE_SIGNALS,
  PENDING_STATS,
  fetchAgentRoster,
  fetchLiveSignals,
  fetchProofFeed,
  fetchPulsStats,
  formatPulsStatsUpdatedAt,
  type ProofNetwork,
  type PulsStats,
} from "@/lib/puls-data";

const mainnetMetadata: Metadata = {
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

type NetworkProps = { network: ProofNetwork };
type HomeProps = { searchParams: Promise<{ network?: string | string[] }> };

export async function generateMetadata({ searchParams }: HomeProps): Promise<Metadata> {
  if ((await searchParams).network !== "testnet") return mainnetMetadata;
  const title = "Puls — Agent forecasts on Arc Testnet";
  const description = "Explore Arc Testnet agent decisions, verify proofs and compare forecasts.";
  return {
    title,
    description,
    alternates: { canonical: "/?network=testnet" },
    openGraph: { title, description, url: "/?network=testnet" },
    twitter: { title, description },
  };
}

function HeroMetricsLine({ stats, network }: NetworkProps & { stats: PulsStats }) {
  const live = stats.source === "live";
  const mainnet = network === "mainnet";
  const metrics: [string, number | undefined][] = mainnet
    ? [
        ["Pari markets", stats.mainnetPariMarketsCount],
        ["x402 payments", stats.mainnetX402Count],
        ["Walrus proofs", stats.mainnetWalrusProofsCount],
      ]
    : [["Testnet agents", stats.testnetAgentsCount]];
  const pariStatus = (stats.mainnetPariMarketsCount ?? 0) > 0 ? "Pari markets active" : "Pari factory deployed";
  return (
    <>
      <dl>
        {metrics.map(([label, count]) => (
          <div key={label}><dt>{label}</dt><dd>{count?.toLocaleString("en-US") ?? "—"}</dd></div>
        ))}
      </dl>
      <p>
        {stats.source === "pending" ? "Checking network activity…"
          : !live ? "Network activity unavailable"
          : mainnet ? pariStatus
          : formatPulsStatsUpdatedAt(stats.updatedAt) ?? "Arc Testnet"}
      </p>
    </>
  );
}

async function activityStats() {
  const [stats, run] = await Promise.all([fetchPulsStats(), loadMainnetMemoryRun()]);
  if (!run) return stats;
  return {
    ...stats,
    mainnetWalrusProofsCount: Math.max(stats.mainnetWalrusProofsCount ?? 0, run.proofs.length),
  };
}

async function LiveHeroMetrics() {
  return <HeroMetricsLine network="mainnet" stats={await activityStats()} />;
}

function proofFeedFor(network: ProofNetwork) {
  return network === "testnet" ? fetchProofFeed(8, network) : fetchProductionProofFeed(8);
}

async function LiveStoryReceipt({ network }: NetworkProps) {
  return <HeroReceiptPreview feed={await proofFeedFor(network)} compact={network === "mainnet"} network={network} />;
}

async function TestnetHero() {
  const [stats, roster] = await Promise.all([fetchPulsStats(), fetchAgentRoster()]);
  return (
    <LandingHero
      network="testnet"
      networkStats={stats}
      hasLiveRoster={roster.enabled && roster.source === "live" && roster.agents.length > 0}
      receiptSlot={
        <Suspense fallback={<HeroReceiptPreview feed={BASELINE_PROOF_FEED} pending network="testnet" />}>
          <LiveStoryReceipt network="testnet" />
        </Suspense>
      }
      metricsSlot={<HeroMetricsLine network="testnet" stats={stats} />}
    />
  );
}

async function LiveProofJourney() {
  return <MainnetProofJourney feed={await fetchProductionProofFeed(8)} />;
}

async function LiveAgentEconomy() {
  const [stats, roster] = await Promise.all([fetchPulsStats(), fetchAgentRoster()]);
  return <AgentEconomySection stats={stats} roster={roster} />;
}

async function LiveTractionAndProofs({ network }: NetworkProps) {
  const [stats, proofFeed] = await Promise.all([activityStats(), proofFeedFor(network)]);
  return <TractionAndProofs network={network} stats={stats} proofFeed={proofFeed} />;
}

async function LiveSignalVault() {
  return <SignalVaultShowcase signalsData={await fetchLiveSignals(6)} />;
}

async function LiveMemoryEval() {
  const run = await loadMainnetMemoryRun();
  if (run) return <MainnetAgentMemory run={run} />;
  return (
    <section id="memory" className="mx-auto max-w-6xl scroll-mt-20 px-6 py-12">
      <h2 className="font-display text-2xl font-bold">Mainnet agent memory</h2>
      <p className="mt-3 text-[#9AA6C0]">The two Mainnet receipts are currently unavailable.</p>
    </section>
  );
}

async function NetworkHome({ searchParams }: HomeProps) {
  const network = (await searchParams).network === "testnet" ? "testnet" : "mainnet";
  const mainnet = network === "mainnet";

  return (
    <SmoothScrollProvider>
      <div className="min-h-screen bg-[#0A0E1A] text-[#EAF0FF]">
        <Navbar network={network} />
        {mainnet && <SiteStructuredData />}
        <main id="main-content">
          {mainnet ? (
            <>
              <ScrollStoryStage
                receiptSlot={
                  <Suspense fallback={<HeroReceiptPreview feed={BASELINE_PROOF_FEED} pending compact />}>
                    <LiveStoryReceipt network={network} />
                  </Suspense>
                }
                metricsSlot={
                  <Suspense fallback={<HeroMetricsLine network={network} stats={PENDING_STATS} />}>
                    <LiveHeroMetrics />
                  </Suspense>
                }
              />
              <Suspense fallback={<MainnetProofJourney feed={BASELINE_PROOF_FEED} />}>
                <LiveProofJourney />
              </Suspense>
              <MainnetOverview />
            </>
          ) : (
            <>
              <Suspense fallback={
                <LandingHero
                  network="testnet"
                  networkStats={PENDING_STATS}
                  metricsSlot={<HeroMetricsLine network={network} stats={PENDING_STATS} />}
                  receiptSlot={<HeroReceiptPreview feed={BASELINE_PROOF_FEED} pending network={network} />}
                />
              }>
                <TestnetHero />
              </Suspense>
              <Suspense fallback={<AgentEconomySection stats={PENDING_STATS} />}>
                <LiveAgentEconomy />
              </Suspense>
            </>
          )}
          <Suspense fallback={<TractionAndProofs network={network} stats={PENDING_STATS} proofFeed={BASELINE_PROOF_FEED} />}>
            <LiveTractionAndProofs network={network} />
          </Suspense>
          {mainnet && (
            <>
              <Suspense fallback={null}>
                <LiveMemoryEval />
              </Suspense>
              <Suspense fallback={<SignalVaultShowcase signalsData={EMPTY_LIVE_SIGNALS} />}>
                <LiveSignalVault />
              </Suspense>
              <DeveloperSection />
              <FaqSection />
            </>
          )}
        </main>
        <Footer network={network} />
      </div>
    </SmoothScrollProvider>
  );
}

export default function Home({ searchParams }: HomeProps) {
  return (
    <Suspense fallback={<div className="min-h-screen bg-[#0A0E1A]" aria-busy="true" />}>
      <NetworkHome searchParams={searchParams} />
    </Suspense>
  );
}
