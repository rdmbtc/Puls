"use client";

import {
  ARCSCAN_BASE,
  ARC_MAINNET_CHAIN_ID,
  MAINNET_DEPLOYED_CONTRACTS,
  formatPulsStatsUpdatedAt,
  proofMatchesNetwork,
  type ProofFeedResult,
  type ProofNetwork,
  type PulsStats,
} from "@/lib/puls-data";
import { ProofVerifierPanel } from "@/components/ProofVerifierPanel";

interface TractionAndProofsProps {
  stats: PulsStats;
  proofFeed: ProofFeedResult;
  network?: ProofNetwork;
}

const statNumber = new Intl.NumberFormat("en-US");

export function TractionAndProofs({
  stats,
  proofFeed,
  network = "mainnet",
}: TractionAndProofsProps) {
  const mainnet = network === "mainnet";
  const live = stats.source === "live";
  const activityStatus = live
    ? formatPulsStatsUpdatedAt(stats.updatedAt) ?? "Latest network activity"
    : stats.source === "pending" ? "Checking network activity…" : "Live statistics unavailable";

  const proofs = proofFeed.proofs.filter((proof) => proofMatchesNetwork(proof, network));
  const filteredFeed = {
    ...proofFeed,
    proofs,
    totalProofs: proofs.length,
  };
  const testnetAgentsCount = live ? stats.testnetAgentsCount : undefined;
  const mainnetPariMarketsCount = live ? stats.mainnetPariMarketsCount : undefined;
  const reportedProofs = stats.mainnetWalrusProofsCount;
  const mainnetWalrusProofsCount = mainnet && proofFeed.ok
    ? Math.max(reportedProofs ?? 0, proofs.length)
    : reportedProofs;
  const networkMetrics = [
    {
      label: "Testnet agents",
      value: testnetAgentsCount,
      sub: (testnetAgentsCount ?? 0) > 0
        ? "Arc Testnet"
        : testnetAgentsCount === 0
          ? "No agents running on Arc Testnet"
          : "Arc Testnet count unavailable",
    },
    {
      label: "Mainnet Pari markets",
      value: mainnetPariMarketsCount,
      sub: "Arc Mainnet · Pari-mutuel",
    },
    {
      label: "Mainnet Walrus proofs",
      value: mainnetWalrusProofsCount,
      sub: "Walrus Mainnet · Morse",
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
              Activity by network
            </h2>
            <p className="mt-3 max-w-[60ch] text-[16px] leading-[1.6] text-[#9AA6C0]">
              {mainnet ? "Inspect Arc Mainnet receipts below." : "Inspect Arc Testnet proofs below."}
            </p>
          </div>
          <p className="text-[14px] text-[#9AA6C0]">
            <span className="font-medium text-[#34E5C0]">
              {activityStatus}
            </span>
          </p>
        </div>

        <div className="mt-10 grid grid-cols-1 gap-px overflow-hidden rounded-2xl border border-[#222B40] bg-[#222B40] sm:grid-cols-3">
          {networkMetrics.map((m) => (
            <div key={m.label} className="bg-[#121829] p-6">
              <p className="text-[14px] font-medium text-[#9AA6C0]">
                {m.label}
              </p>
              <p className="tabular-nums mt-2 text-[32px] font-bold leading-tight tracking-[-0.02em] text-[#EAF0FF]">
                {m.value === undefined ? "—" : statNumber.format(m.value)}
              </p>
              <p className="mt-1.5 text-[14px] text-[#9AA6C0]">
                {stats.source === "pending" ? "Loading network stats…" : m.sub}
              </p>
            </div>
          ))}
        </div>

        <ProofVerifierPanel key={network} initialFeed={filteredFeed} network={network} />

        {mainnet && (
        <div id="deployment" className="mt-8 scroll-mt-20 overflow-hidden rounded-2xl border border-[#222B40] bg-[#121829]">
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
        )}
      </div>
    </section>
  );
}
