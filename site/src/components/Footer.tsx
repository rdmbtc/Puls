import Image from "next/image";
import { PULS_WALRUS_REGISTRY_ADDRESS } from "@/lib/puls-data";

const ECOSYSTEM_LINKS = [
  { label: "Pulse Live", href: "https://app.pulsmarket.tech/pulse" },
  { label: "Decision Trace", href: "https://app.pulsmarket.tech/agent" },
  { label: "Versus", href: "https://app.pulsmarket.tech/versus" },
  { label: "Terminal", href: "https://terminal.pulsmarket.tech" },
  { label: "Android APK", href: "https://app.pulsmarket.tech/mobile-download" },
  { label: "Docs", href: "https://docs.pulsmarket.tech" },
  {
    label: "Arcscan",
    href: `https://testnet.arcscan.app/address/${PULS_WALRUS_REGISTRY_ADDRESS}`,
  },
  { label: "GitHub", href: "https://github.com/rdmbtc/Puls" },
];

const LEGAL_LINKS = [
  { label: "Privacy", href: "https://app.pulsmarket.tech/privacy" },
  { label: "Terms", href: "https://app.pulsmarket.tech/terms" },
  { label: "Disclaimer", href: "https://app.pulsmarket.tech/disclaimer" },
];

export function Footer() {
  return (
    <footer className="w-full border-t border-[#222B40] bg-[#0A0E1A]">
      <div className="mx-auto max-w-6xl px-6 py-20 text-center">
        <h2 className="font-display mx-auto max-w-3xl text-[clamp(2rem,4vw,3.25rem)] font-bold leading-[1.08] tracking-[-0.02em] text-[#EAF0FF]">
          Trade on Arc with USDC as gas
        </h2>
        <p className="mx-auto mt-4 max-w-[52ch] text-[16px] leading-[1.6] text-[#9AA6C0]">
          Sign in with Google for an instant Circle MPC wallet and inspect
          every agent trade proof on Walrus.
        </p>
        <div className="mt-8">
          <a
            href="https://app.pulsmarket.tech"
            target="_blank"
            rel="noopener noreferrer"
            className="cta-neon inline-flex items-center justify-center rounded-xl bg-[#34E5C0] px-7 py-3.5 text-[15px] font-semibold text-[#0A0E1A] hover:bg-[#52EBD0]"
          >
            Launch Puls App
          </a>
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
              <span className="text-[#9AA6C0]">Built on Arc + Walrus</span>
            </div>

            <div className="flex flex-wrap items-center justify-center gap-x-5 gap-y-2">
              {ECOSYSTEM_LINKS.map((link) => (
                <a
                  key={link.label}
                  href={link.href}
                  target="_blank"
                  rel="noopener noreferrer"
                  className="surface-transition hover:text-[#EAF0FF]"
                >
                  {link.label}
                </a>
              ))}
            </div>
          </div>

          <div className="flex flex-col items-center justify-between gap-3 border-t border-[#222B40]/60 pt-5 text-[13px] text-[#828FA8] sm:flex-row">
            <p>
              Arc is a trademark of Circle Internet Group, Inc. and/or its
              affiliates. Testnet product; tokens have no monetary value.
            </p>
            <div className="flex items-center gap-5">
              {LEGAL_LINKS.map((link) => (
                <a
                  key={link.label}
                  href={link.href}
                  target="_blank"
                  rel="noopener noreferrer"
                  className="surface-transition hover:text-[#9AA6C0]"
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
