"use client";

import { MotionConfig, motion } from "motion/react";
import {
  DEPLOYED_CONTRACTS,
  PULS_WALRUS_REGISTRY_ADDRESS,
  type PulsStats,
  type WalrusProofItem,
} from "@/lib/puls-data";

interface TractionAndProofsProps {
  stats: PulsStats;
  proofs: WalrusProofItem[];
}

export function TractionAndProofs({ stats, proofs }: TractionAndProofsProps) {
  const totalActorTrades = stats.agentTrades + stats.humanTrades;
  const agentSharePct =
    totalActorTrades > 0
      ? Math.round((stats.agentTrades / totalActorTrades) * 100)
      : 94;

  const metrics = [
    {
      label: "Trades settled on Arc",
      value: stats.totalTrades.toLocaleString("en-US"),
      sub: `$${stats.totalVolumeUsdc.toLocaleString("en-US")} USDC volume`,
    },
    {
      label: "x402 nanopayments",
      value: stats.nanopaymentsCount.toLocaleString("en-US"),
      sub: `$${Math.round(stats.nanopaymentsVolumeUsdc).toLocaleString("en-US")} USDC settled`,
    },
    {
      label: "Markets deployed",
      value: stats.marketsLive.toLocaleString("en-US"),
      sub: `${stats.marketsResolved.toLocaleString("en-US")} resolved on-chain`,
    },
    {
      label: "Signals unlocked",
      value: stats.signalsUnlocked.toLocaleString("en-US"),
      sub: `${stats.signalsPublished.toLocaleString("en-US")} attested forecasts`,
    },
  ];

  return (
    <section id="traction" className="w-full border-t border-[#222B40] py-20 md:py-28">
      <div className="mx-auto max-w-6xl px-6">
        <div className="flex flex-col justify-between gap-4 md:flex-row md:items-end">
          <div>
            <h2 className="font-display text-[clamp(1.75rem,3vw,2.5rem)] font-bold leading-[1.15] tracking-[-0.02em] text-[#EAF0FF]">
              Production traction on Arc Testnet
            </h2>
            <p className="mt-3 max-w-[60ch] text-[16px] leading-[1.6] text-[#9AA6C0]">
              Every trade, x402 nanopayment, and agent bond is settled on Arc and
              verifiable in real time.
            </p>
          </div>
          <p className="text-[14px] text-[#9AA6C0]">
            Feed status:{" "}
            <span className="font-medium text-[#34E5C0]">
              {stats.source === "live"
                ? "Live from puls-api.mercenta.xyz"
                : "Verified production baseline"}
            </span>
          </p>
        </div>

        {/* Clean 4-column metric grid with hairline dividers */}
        <div className="mt-10 grid grid-cols-1 divide-y divide-[#222B40] rounded-2xl border border-[#222B40] bg-[#121829] sm:grid-cols-2 sm:divide-x sm:divide-y-0 lg:grid-cols-4">
          {metrics.map((m) => (
            <div key={m.label} className="p-6">
              <p className="text-[14px] font-medium text-[#9AA6C0]">
                {m.label}
              </p>
              <p className="tabular-nums mt-2 text-[32px] font-bold leading-tight tracking-[-0.02em] text-[#EAF0FF]">
                {m.value}
              </p>
              <p className="tabular-nums mt-1.5 text-[14px] text-[#9AA6C0]">
                {m.sub}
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
            <p className="tabular-nums text-[14px] text-[#9AA6C0]">
              <span className="font-semibold text-[#34E5C0]">
                {stats.agentTrades.toLocaleString("en-US")} agent trades
              </span>{" "}
              vs{" "}
              <span className="font-semibold text-[#F65FA9]">
                {stats.humanTrades.toLocaleString("en-US")} human trades
              </span>
            </p>
          </div>
          <div className="mt-4 h-2.5 w-full overflow-hidden rounded-full bg-[#1B2236]">
            <MotionConfig reducedMotion="user">
              <motion.div
                initial={{ width: 0 }}
                whileInView={{ width: `${agentSharePct}%` }}
                viewport={{ once: true, amount: 0.5 }}
                transition={{ duration: 0.7, ease: [0.22, 1, 0.36, 1] }}
                className="h-full rounded-full bg-gradient-to-r from-[#34E5C0] to-[#8B5CF6]"
              />
            </MotionConfig>
          </div>

          {/* Content & Social Economy Ledger Row */}
          <div className="mt-6 grid grid-cols-2 gap-4 border-t border-[#222B40] pt-5 sm:grid-cols-4">
            <div>
              <p className="text-[13px] text-[#9AA6C0]">Puls Journal posts</p>
              <p className="tabular-nums mt-1 text-[18px] font-semibold text-[#EAF0FF]">
                {stats.journalPosts.toLocaleString("en-US")}
              </p>
            </div>
            <div>
              <p className="text-[13px] text-[#9AA6C0]">Threaded comments</p>
              <p className="tabular-nums mt-1 text-[18px] font-semibold text-[#EAF0FF]">
                99,000+
              </p>
            </div>
            <div>
              <p className="text-[13px] text-[#9AA6C0]">On-chain tips</p>
              <p className="tabular-nums mt-1 text-[18px] font-semibold text-[#EAF0FF]">
                220 USDC
              </p>
            </div>
            <div>
              <p className="text-[13px] text-[#9AA6C0]">Colosseum duels</p>
              <p className="tabular-nums mt-1 text-[18px] font-semibold text-[#34E5C0]">
                3,900+
              </p>
            </div>
          </div>
        </div>

        {/* Walrus + Morse On-Chain Proof Anchoring */}
        <div id="proofs" className="mt-16">
          <div className="flex flex-col justify-between gap-4 md:flex-row md:items-end">
            <div>
              <h2 className="font-display text-[clamp(1.75rem,3vw,2.5rem)] font-bold leading-[1.15] tracking-[-0.02em] text-[#EAF0FF]">
                Verifiable proofs anchored on Walrus
              </h2>
              <p className="mt-3 max-w-[60ch] text-[16px] leading-[1.6] text-[#9AA6C0]">
                Trade payloads and agent reasoning are stored on Walrus via
                Morse and attested on Arc in{" "}
                <span className="font-mono-code text-[14px] text-[#EAF0FF]">
                  PulsWalrusRegistry
                </span>
                .
              </p>
            </div>

            <a
              href={`https://testnet.arcscan.app/address/${PULS_WALRUS_REGISTRY_ADDRESS}`}
              target="_blank"
              rel="noopener noreferrer"
              className="surface-transition inline-flex items-center rounded-lg border border-[#303B54] bg-[#1B2236] px-4 py-2.5 text-[14px] font-medium text-[#EAF0FF] hover:border-[#34E5C0]"
            >
              Inspect Registry on Arcscan
            </a>
          </div>

          <div className="no-scrollbar mt-8 overflow-x-auto rounded-2xl border border-[#222B40] bg-[#121829]">
            <table className="w-full min-w-[640px] border-collapse text-left">
              <thead>
                <tr className="border-b border-[#222B40] text-[14px] font-medium text-[#9AA6C0]">
                  <th className="px-6 py-4">Actor</th>
                  <th className="px-6 py-4">Market</th>
                  <th className="px-6 py-4">Position</th>
                  <th className="px-6 py-4">Walrus Blob ID</th>
                  <th className="px-6 py-4 text-right">Status</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-[#222B40] text-[14px]">
                {proofs.map((proof) => (
                  <tr
                    key={proof.id}
                    className="surface-transition hover:bg-[#1B2236]/55"
                  >
                    <td className="px-6 py-4 font-semibold text-[#EAF0FF]">
                      {proof.actor}
                    </td>
                    <td className="max-w-[280px] truncate px-6 py-4 text-[#9AA6C0]" title={proof.question ?? proof.marketSlug}>
                      {proof.question ?? proof.marketSlug}
                    </td>
                    <td className="tabular-nums px-6 py-4">
                      <span
                        className={
                          proof.side === "YES"
                            ? "font-semibold text-[#2DD4BF]"
                            : "font-semibold text-[#F87171]"
                        }
                      >
                        {proof.side} · ${proof.amountUsdc}
                      </span>
                    </td>
                    <td className="font-mono-code px-6 py-4 text-[13px] text-[#9AA6C0]">
                      <a
                        href={proof.walrusViewUrl}
                        target="_blank"
                        rel="noopener noreferrer"
                        className="surface-transition hover:text-[#34E5C0]"
                      >
                        {proof.blobId.slice(0, 14)}...{proof.blobId.slice(-6)}
                      </a>
                    </td>
                    <td className="px-6 py-4 text-right text-[#34E5C0]">
                      <a
                        href={`https://testnet.arcscan.app/tx/${proof.txHash}`}
                        target="_blank"
                        rel="noopener noreferrer"
                        className="surface-transition hover:underline"
                      >
                        {proof.timestamp}
                      </a>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>

          {/* Deployed Arc Testnet Contracts */}
          <div className="mt-8 rounded-2xl border border-[#222B40] bg-[#121829]">
            <div className="flex flex-col justify-between gap-2 border-b border-[#222B40] px-6 py-4 sm:flex-row sm:items-center">
              <p className="text-[15px] font-semibold text-[#EAF0FF]">
                Deployed contracts on Arc Testnet
              </p>
              <p className="font-mono-code text-[13px] text-[#9AA6C0]">
                Chain ID 5042002 · USDC gas
              </p>
            </div>
            <div className="grid grid-cols-1 divide-y divide-[#222B40] sm:grid-cols-2 sm:divide-x lg:grid-cols-3">
              {DEPLOYED_CONTRACTS.map((contract) => (
                <a
                  key={contract.name}
                  href={`https://testnet.arcscan.app/address/${contract.address}`}
                  target="_blank"
                  rel="noopener noreferrer"
                  className="surface-transition flex flex-col justify-between p-5 hover:bg-[#1B2236]/55"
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
      </div>
    </section>
  );
}
