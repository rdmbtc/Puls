import Image from "next/image";
import { ArrowUpRight, Fingerprint } from "lucide-react";
import { ARCSCAN_BASE, ARC_TESTNET_EXPLORER_BASE, MAINNET_DEPLOYED_CONTRACTS, type ProofNetwork } from "@/lib/puls-data";

const ECOSYSTEM_LINKS = [
  { label: "Pulse Live", href: "https://app.pulsmarket.tech/pulse?network=testnet", testnetOnly: true },
  { label: "Decision Trace", href: "https://app.pulsmarket.tech/agent?network=testnet", testnetOnly: true },
  { label: "Versus", href: "https://app.pulsmarket.tech/versus?network=testnet", testnetOnly: true },
  { label: "Terminal", href: "https://terminal.pulsmarket.tech" },
  { label: "Android APK", href: "https://app.pulsmarket.tech/mobile-download" },
  { label: "Docs", href: "https://docs.pulsmarket.tech" },
  {
    label: "Arcscan",
    href: `${ARCSCAN_BASE}/address/${MAINNET_DEPLOYED_CONTRACTS[0].address}`,
  },
  { label: "GitHub", href: "https://github.com/rdmbtc/Puls" },
];

const LEGAL_LINKS = [
  { label: "Privacy", href: "https://app.pulsmarket.tech/privacy" },
  { label: "Terms", href: "https://app.pulsmarket.tech/terms" },
  { label: "Disclaimer", href: "https://app.pulsmarket.tech/disclaimer" },
];

export function Footer({ network = "mainnet" }: { network?: ProofNetwork }) {
  const testnet = network === "testnet";
  return (
    <footer className="w-full border-t border-[#222B40] bg-[#0A0E1A]">
      <div className="mx-auto max-w-6xl px-6 py-20 md:py-28">
        <div className="grid items-end gap-9 md:grid-cols-[1.1fr_0.9fr] md:gap-14">
          <div>
            <p className="mb-5 flex items-center gap-2.5 text-[12px] font-medium tracking-[0.12em] text-[#9AA6C0]">
              <span className="h-px w-7 bg-[#F65FA9]" aria-hidden="true" />
              YOUR NEXT MOVE
            </p>
            <h2 className="font-display text-[clamp(2.4rem,4.7vw,4rem)] font-bold leading-[1.08] tracking-[-0.025em] text-[#EAF0FF]">
              {testnet ? "Explore Arc Testnet." : "Trade on Arc Mainnet."}
              <br />
              Follow the <span className="text-[#F2A2CA]">proof.</span>
            </h2>
          </div>
          <div className="min-w-0">
            <p className="max-w-[43ch] text-[16px] leading-[1.75] text-[#9AA6C0]">
              {testnet
                ? "Review testnet forecasts, compare sources and verify the recorded hashes."
                : "Use USDC for trades and gas. Inspect each market’s rules and settlement receipts."}
            </p>
            <div className="mt-7 flex flex-col gap-3 sm:flex-row">
              <a
                href={`https://app.pulsmarket.tech/?network=${network}`}
                target="_blank"
                rel="noopener noreferrer"
                className="cta-neon group inline-flex min-h-12 items-center justify-center gap-3 rounded-xl bg-[#34E5C0] px-6 text-[14px] font-semibold text-[#0A0E1A] hover:bg-[#52EBD0]"
              >
                Open Puls App
                <ArrowUpRight className="h-4 w-4 transition-transform duration-200 group-hover:translate-x-0.5 group-hover:-translate-y-0.5 motion-reduce:transform-none" aria-hidden="true" />
              </a>
              <a href={testnet ? "#proofs" : "#mainnet"} className="surface-transition inline-flex min-h-12 items-center justify-center gap-2 rounded-xl border border-[#303B54] bg-[#121829] px-5 text-[14px] font-medium text-[#EAF0FF] hover:border-[#F65FA9] hover:bg-[#1B2236]">
                <Fingerprint className="h-4 w-4 text-[#F65FA9]" aria-hidden="true" />
                Try Proof Lab
              </a>
            </div>
            <p className="mt-4 text-[12px] text-[#828FA8]">Proof Lab is open to everyone. No wallet needed.</p>
          </div>
        </div>
      </div>

      <div className="border-t border-[#222B40]">
        <div className="mx-auto flex max-w-6xl flex-col gap-6 px-6 py-8 text-[14px] text-[#9AA6C0]">
          <div className="flex flex-col items-center justify-between gap-4 md:flex-row">
            <div className="flex items-center gap-2.5">
              <Image
                src="/logo.png"
                alt="Puls mark"
                width={22}
                height={22}
                loading="eager"
                className="rounded-md"
              />
              <span className="font-display font-semibold text-[#EAF0FF]">
                Puls
              </span>
              <span className="text-[#828FA8]">·</span>
              <span className="text-[#9AA6C0]">Arc · Walrus · Sui</span>
            </div>

            <div className="flex flex-wrap items-center justify-center gap-x-5 gap-y-2">
              {ECOSYSTEM_LINKS.filter((link) => testnet || !link.testnetOnly).map((link) => (
                <a
                  key={link.label}
                  href={testnet && link.label === "Arcscan" ? ARC_TESTNET_EXPLORER_BASE : link.href}
                  target="_blank"
                  rel="noopener noreferrer"
                  className="surface-transition inline-flex min-h-11 items-center hover:text-[#EAF0FF]"
                >
                  {link.label}
                </a>
              ))}
            </div>
          </div>

          <div className="flex flex-col items-center justify-between gap-3 border-t border-[#222B40]/60 pt-5 text-[13px] text-[#828FA8] sm:flex-row">
            <p className="max-w-[75ch] leading-6">
              Arc is a trademark of Circle Internet Group, Inc. and/or its
              affiliates. Trading involves risk. Review each market before trading.
            </p>
            <div className="flex shrink-0 items-center gap-5">
              {LEGAL_LINKS.map((link) => (
                <a
                  key={link.label}
                  href={link.href}
                  target="_blank"
                  rel="noopener noreferrer"
                  className="surface-transition inline-flex min-h-11 items-center hover:text-[#9AA6C0]"
                >
                  {link.label}
                </a>
              ))}
            </div>
          </div>
        </div>
      </div>
    </footer>
  );
}
