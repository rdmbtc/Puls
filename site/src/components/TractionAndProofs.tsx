"use client";

import { MotionConfig, motion } from "motion/react";
import {
  ARCSCAN_BASE,
  ARC_MAINNET_CHAIN_ID,
  MAINNET_DEPLOYED_CONTRACTS,
  formatPulsStatsUpdatedAt,
  type ProofFeedResult,
  type PulsStats,
} from "@/lib/puls-data";
import { ProofVerifierPanel } from "@/components/ProofVerifierPanel";

interface TractionAndProofsProps {
  stats: PulsStats;
  proofFeed: ProofFeedResult;
}

const statNumber = new Intl.NumberFormat("en-US");
const usdcAmount = new Intl.NumberFormat("en-US", {
  style: "currency",
  currency: "USD",
});

export function TractionAndProofs({
  stats,
  proofFeed,
}: TractionAndProofsProps) {
  const { agentTrades, humanTrades } = stats;
  const totalActorTrades =
    agentTrades !== undefined && humanTrades !== undefined
      ? agentTrades + humanTrades
      : undefined;
  const agentSharePct =
    agentTrades !== undefined && totalActorTrades
      ? (agentTrades / totalActorTrades) * 100
      : undefined;
  const activityStatus =
    stats.source === "live"
      ? formatPulsStatsUpdatedAt(stats.updatedAt) ?? "Latest reported protocol activity"
      : stats.source === "baseline"
        ? "Historical protocol snapshot"
        : "Loading protocol activity…";

  const metrics = [
    {
      label: "Protocol trades",
      value: stats.totalTrades,
      sub: stats.totalVolumeUsdc === undefined
        ? "Volume unavailable"
        : `${usdcAmount.format(stats.totalVolumeUsdc)} USDC volume`,
    },
    {
      label: "x402 nanopayments",
      value: stats.nanopaymentsCount,
      sub: stats.nanopaymentsVolumeUsdc === undefined
        ? "Volume unavailable"
        : `${usdcAmount.format(stats.nanopaymentsVolumeUsdc)} USDC settled`,
    },
    {
      label: "Markets deployed",
      value: stats.marketsLive,
      sub: stats.marketsResolved === undefined
        ? "Resolution count unavailable"
        : `${statNumber.format(stats.marketsResolved)} resolved on-chain`,
    },
    {
      label: "Recent Walrus Mainnet proofs",
      value: proofFeed.ok ? proofFeed.proofs.length : undefined,
      sub: proofFeed.ok ? `Walrus Mainnet · ${proofFeed.publicationSlug}` : "Proof feed unavailable",
    },
  ];

  return (
    <section
      id="traction"
      className="w-full scroll-mt-20 border-t border-[#222B40] py-20 md:py-28"
    >
      <div className="mx-auto max-w-6xl px-6">
        <div className="flex flex-col justify-between gap-4 md:flex-row md:items-end">
          <div>
            <h2 className="font-display text-[clamp(1.75rem,3vw,2.5rem)] font-bold leading-[1.15] tracking-[-0.02em] text-[#EAF0FF]">
              Real activity. Inspectable receipts.
            </h2>
            <p className="mt-3 max-w-[60ch] text-[16px] leading-[1.6] text-[#9AA6C0]">
              The proof feed shows Walrus Mainnet records. Each receipt identifies
              its publication and anchor networks.
            </p>
          </div>
          <p className="text-[14px] text-[#9AA6C0]">
            <span className="font-medium text-[#34E5C0]">
              {activityStatus}
            </span>
          </p>
        </div>

        {/* Clean 4-column metric grid with hairline dividers */}
        <div className="mt-10 grid grid-cols-1 gap-px overflow-hidden rounded-2xl border border-[#222B40] bg-[#222B40] sm:grid-cols-2 lg:grid-cols-4">
          {metrics.map((m) => (
            <div key={m.label} className="bg-[#121829] p-6">
              <p className="text-[14px] font-medium text-[#9AA6C0]">
                {m.label}
              </p>
              <p className="tabular-nums mt-2 text-[32px] font-bold leading-tight tracking-[-0.02em] text-[#EAF0FF]">
                {m.value === undefined ? "—" : statNumber.format(m.value)}
              </p>
              <p className="tabular-nums mt-1.5 text-[14px] text-[#9AA6C0]">
                {stats.source === "pending" ? "Loading…" : m.sub}
              </p>
            </div>
          ))}
        </div>

        {/* Humans vs AI Swarm Split */}
        <div className="mt-6 rounded-2xl border border-[#222B40] bg-[#121829] p-6">
          <div className="flex flex-col justify-between gap-2 sm:flex-row sm:items-center">
            <p className="text-[15px] font-semibold text-[#EAF0FF]">
              Autonomous agents vs human traders
            </p>
            {totalActorTrades === undefined ? (
              <p className="text-[14px] text-[#9AA6C0]">
                {stats.source === "pending" ? "Loading trade breakdown…" : "Trade breakdown unavailable"}
              </p>
            ) : (
              <p className="tabular-nums text-[14px] text-[#9AA6C0]">
                <span className="font-semibold text-[#34E5C0]">
                  {agentTrades?.toLocaleString("en-US")} agent trades
                </span>{" "}
                vs{" "}
                <span className="font-semibold text-[#F65FA9]">
                  {humanTrades?.toLocaleString("en-US")} human trades
                </span>
              </p>
            )}
          </div>
          {agentSharePct !== undefined && (
            <div className="mt-4 flex h-2.5 w-full overflow-hidden rounded-full bg-[#1B2236]" aria-hidden="true">
              <MotionConfig reducedMotion="user">
                <motion.div
                  style={{ width: `${agentSharePct}%` }}
                  initial={{ scaleX: 0.25 }}
                  whileInView={{ scaleX: 1 }}
                  viewport={{ once: true, amount: 0.5 }}
                  transition={{ duration: 0.65, ease: [0.22, 1, 0.36, 1] }}
                  className="h-full origin-left bg-[#34E5C0] will-change-transform"
                />
              </MotionConfig>
              <div style={{ width: `${100 - agentSharePct}%` }} className="h-full bg-[#F65FA9]" />
            </div>
          )}

          {/* Live Protocol Activity Row (zero hardcoded stale numbers) */}
          <div className="mt-6 grid grid-cols-2 gap-4 border-t border-[#222B40] pt-5 sm:grid-cols-4">
            <div>
              <p className="text-[13px] text-[#9AA6C0]">Active swarm agents</p>
              <p className="tabular-nums mt-1 text-[18px] font-semibold text-[#34E5C0]">
                {stats.agentsCount?.toLocaleString("en-US") ?? "—"}
              </p>
            </div>
            <div>
              <p className="text-[13px] text-[#9AA6C0]">Markets resolved</p>
              <p className="tabular-nums mt-1 text-[18px] font-semibold text-[#EAF0FF]">
                {stats.marketsResolved?.toLocaleString("en-US") ?? "—"}
              </p>
            </div>
            <div>
              <p className="text-[13px] text-[#9AA6C0]">Human users onboarded</p>
              <p className="tabular-nums mt-1 text-[18px] font-semibold text-[#EAF0FF]">
                {stats.usersOnboarded?.toLocaleString("en-US") ?? "—"}
              </p>
            </div>
            <div>
              <p className="text-[13px] text-[#9AA6C0]">
                {stats.signalsUnlocked != null
                  ? "Signals unlocked"
                  : "Human share of trades"}
              </p>
              <p className="tabular-nums mt-1 text-[18px] font-semibold text-[#EAF0FF]">
                {stats.signalsUnlocked != null
                  ? stats.signalsUnlocked.toLocaleString("en-US")
                  : agentSharePct === undefined ? "—" : `${(100 - agentSharePct).toFixed(0)}%`}
              </p>
            </div>
          </div>
        </div>

        {/* Interactive Arc + Walrus + Morse Proof Verifier & 1-Click Demo */}
        <ProofVerifierPanel initialFeed={proofFeed} />

        {/* Verified mainnet deployments only; historical anchors retain their networks. */}
        <div className="mt-8 overflow-hidden rounded-2xl border border-[#222B40] bg-[#121829]">
          <div className="flex flex-col justify-between gap-2 border-b border-[#222B40] px-6 py-4 sm:flex-row sm:items-center">
            <p className="text-[15px] font-semibold text-[#EAF0FF]">
              Market factory on Arc Mainnet
            </p>
            <p className="font-mono-code text-[13px] text-[#9AA6C0]">
              Chain ID {ARC_MAINNET_CHAIN_ID} · USDC gas
            </p>
          </div>
          <div className="grid grid-cols-1 gap-px bg-[#222B40]">
            {MAINNET_DEPLOYED_CONTRACTS.map((contract) => (
              <a
                key={contract.name}
                href={contract.explorerUrl ?? `${ARCSCAN_BASE}/address/${contract.address}`}
                target="_blank"
                rel="noopener noreferrer"
                className="surface-transition flex flex-col justify-between bg-[#121829] p-5 hover:bg-[#1B2236]"
              >
                <div>
                  <p className="text-[14px] font-semibold text-[#EAF0FF]">
                    {contract.name}
                  </p>
                  <p className="mt-1 text-[13px] text-[#9AA6C0]">
                    {contract.role}
                  </p>
                </div>
                <p className="font-mono-code mt-3 text-[12.5px] text-[#34E5C0]">
                  {contract.address.slice(0, 10)}...{contract.address.slice(-8)}
                </p>
              </a>
            ))}
          </div>
        </div>
      </div>
    </section>
  );
}
