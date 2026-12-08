import { Suspense } from "react";
import { SmoothScrollProvider } from "@/components/SmoothScrollProvider";
import { Navbar } from "@/components/Navbar";
import { ScrollStoryStage } from "@/components/ScrollStoryStage";
import { AgentEconomySection } from "@/components/AgentEconomySection";
import { TractionAndProofs } from "@/components/TractionAndProofs";
import { DeveloperSection } from "@/components/DeveloperSection";
import { FaqSection } from "@/components/FaqSection";
import { Footer } from "@/components/Footer";
import {
  BASELINE_PROOFS,
  BASELINE_STATS,
  fetchPulsStats,
  fetchRecentProofs,
  type PulsStats,
} from "@/lib/puls-data";

function HeroMetricsLine({ stats }: { stats: PulsStats }) {
  return (
    <p className="tabular-nums text-[14px] text-[#9AA6C0]">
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
      x402 nanopayments
    </p>
  );
}

async function LiveHeroMetrics() {
  const stats = await fetchPulsStats();
  return <HeroMetricsLine stats={stats} />;
}

async function LiveTractionAndProofs() {
  const [stats, proofs] = await Promise.all([
    fetchPulsStats(),
    fetchRecentProofs(),
  ]);
  return <TractionAndProofs stats={stats} proofs={proofs} />;
}

export default function Home() {
  return (
    <SmoothScrollProvider>
      <div className="min-h-screen bg-[#0A0E1A] text-[#EAF0FF]">
        <Navbar />
        <main>
          <ScrollStoryStage
            metricsSlot={
              <Suspense fallback={<HeroMetricsLine stats={BASELINE_STATS} />}>
                <LiveHeroMetrics />
              </Suspense>
            }
          />
          <AgentEconomySection />
          <Suspense
            fallback={
              <TractionAndProofs
                stats={BASELINE_STATS}
                proofs={BASELINE_PROOFS}
              />
            }
          >
            <LiveTractionAndProofs />
          </Suspense>
          <DeveloperSection />
          <FaqSection />
        </main>
        <Footer />
      </div>
    </SmoothScrollProvider>
  );
}
