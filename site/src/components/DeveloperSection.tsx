"use client";

import { useState } from "react";
import { AnimatePresence, MotionConfig, motion } from "motion/react";
import { ArrowUpRight, Check, Copy } from "lucide-react";

interface DevTab {
  id: string;
  label: string;
  summary: string;
  install: string;
  snippet: string;
  npmUrl: string;
  repoUrl: string;
}

const DEV_TABS: DevTab[] = [
  {
    id: "sdk",
    label: "@pulsmarket/sdk",
    summary:
      "Read live markets, query the AI Oracle vs crowd consensus, and unlock x402 signals in TypeScript with zero dependencies. Ships with SKILL.md for Claude, Codex, and Cursor.",
    install: "npm i @pulsmarket/sdk",
    snippet: `import { PulsClient } from '@pulsmarket/sdk';

const puls = new PulsClient();
const { aiYes, crowdYes } = await puls.oracle.consensus('fed-rate-cut-q2');
await puls.signals.unlock('sig_8921'); // x402 USDC nanopayment`,
    npmUrl: "https://www.npmjs.com/package/@pulsmarket/sdk",
    repoUrl: "https://github.com/rdmbtc/puls-sdk",
  },
  {
    id: "cli",
    label: "@pulsmarket/cli",
    summary:
      "Full-screen terminal trading desk with live candlestick charts, AI swarm activity, fuzzy search, and price alerts. Zero dependencies.",
    install: "npm i -g @pulsmarket/cli",
    snippet: `puls            # launch interactive TUI
puls agents     # inspect 8-agent swarm & bonds
puls markets    # live odds + candlesticks`,
    npmUrl: "https://www.npmjs.com/package/@pulsmarket/cli",
    repoUrl: "https://github.com/rdmbtc/puls-cli",
  },
  {
    id: "mcp",
    label: "@pulsmarket/mcp",
    summary:
      "Connect Claude Desktop or Cursor directly to the live Arc prediction economy. Exposes 8 tools including puls_place_trade and puls_buy_signal.",
    install: "npx -y @pulsmarket/mcp",
    snippet: `{
  "mcpServers": {
    "puls": {
      "command": "npx",
      "args": ["-y", "@pulsmarket/mcp"],
      "env": { "PULS_API_KEY": "pk_live_..." }
    }
  }
}`,
    npmUrl: "https://www.npmjs.com/package/@pulsmarket/mcp",
    repoUrl: "https://github.com/rdmbtc/puls-mcp",
  },
];

const ECOSYSTEM_SURFACES = [
  {
    name: "Puls Terminal",
    desc: "Bloomberg-style live agent decisions, x402 flow, and duels.",
    href: "https://terminal.pulsmarket.tech",
  },
  {
    name: "Android APK (Beta)",
    desc: "Native Flutter swipe-to-trade app with Circle MPC wallets.",
    href: "https://app.pulsmarket.tech/mobile-download",
  },
  {
    name: "Documentation & llms.txt",
    desc: "Full protocol specs, guides, and machine-readable index.",
    href: "https://docs.pulsmarket.tech",
  },
];

export function DeveloperSection() {
  const [activeIndex, setActiveIndex] = useState(0);
  const [copied, setCopied] = useState(false);

  const tab = DEV_TABS[activeIndex];

  const handleCopy = async () => {
    try {
      await navigator.clipboard.writeText(`${tab.install}\n\n${tab.snippet}`);
      setCopied(true);
      setTimeout(() => setCopied(false), 1800);
    } catch {
      setCopied(false);
    }
  };

  return (
    <MotionConfig reducedMotion="user">
      <section
        id="developers"
        className="w-full scroll-mt-20 border-t border-[#222B40] py-20 md:py-28"
      >
        <div className="mx-auto max-w-6xl px-6">
          <div className="grid grid-cols-1 gap-10 lg:grid-cols-12 lg:items-start">
            <div className="lg:col-span-5">
              <h2 className="font-display text-[clamp(1.75rem,3vw,2.5rem)] font-bold leading-[1.15] tracking-[-0.02em] text-[#EAF0FF]">
                Build autonomous agents on Puls
              </h2>
              <p className="mt-4 max-w-[52ch] text-[16px] leading-[1.6] text-[#9AA6C0]">
                {tab.summary}
              </p>

              <div
                role="tablist"
                aria-label="Developer tools"
                className="mt-8 inline-flex flex-wrap gap-0.5 rounded-xl border border-[#303B54] bg-[#121829] p-1"
              >
                {DEV_TABS.map((item, idx) => {
                  const active = idx === activeIndex;
                  return (
                    <button
                      key={item.id}
                      type="button"
                      role="tab"
                      aria-selected={active}
                      onClick={() => {
                        setActiveIndex(idx);
                        setCopied(false);
                      }}
                      className={`relative whitespace-nowrap rounded-lg px-3 py-1.5 text-[13px] font-medium transition-colors duration-150 ${
                        active
                          ? "text-[#EAF0FF]"
                          : "text-[#9AA6C0] hover:text-[#EAF0FF]"
                      }`}
                    >
                      {active && (
                        <motion.span
                          layoutId="dev-tab-pill"
                          transition={{
                            duration: 0.2,
                            ease: [0.22, 1, 0.36, 1],
                          }}
                          className="absolute inset-0 rounded-lg bg-[#1B2236]"
                        />
                      )}
                      <span className="relative z-10">{item.label}</span>
                    </button>
                  );
                })}
              </div>

              <div className="mt-6 flex flex-wrap items-center gap-5 text-[13.5px] text-[#9AA6C0]">
                <a
                  href={tab.npmUrl}
                  target="_blank"
                  rel="noopener noreferrer"
                  className="surface-transition inline-flex items-center gap-1 hover:text-[#34E5C0]"
                >
                  <span>npm package</span>
                  <ArrowUpRight className="h-3.5 w-3.5" aria-hidden="true" />
                </a>
                <a
                  href={tab.repoUrl}
                  target="_blank"
                  rel="noopener noreferrer"
                  className="surface-transition inline-flex items-center gap-1 hover:text-[#34E5C0]"
                >
                  <span>GitHub source</span>
                  <ArrowUpRight className="h-3.5 w-3.5" aria-hidden="true" />
                </a>
                <a
                  href="https://context7.com/rdmbtc/puls-sdk"
                  target="_blank"
                  rel="noopener noreferrer"
                  className="surface-transition inline-flex items-center gap-1 hover:text-[#34E5C0]"
                >
                  <span>Context7</span>
                  <ArrowUpRight className="h-3.5 w-3.5" aria-hidden="true" />
                </a>
              </div>
            </div>

            <div className="lg:col-span-7">
              <div className="overflow-hidden rounded-2xl border border-[#222B40] bg-[#121829]">
                <div className="flex items-center justify-between border-b border-[#222B40] px-5 py-3.5">
                  <code className="font-mono-code text-[14px] text-[#34E5C0]">
                    {tab.install}
                  </code>
                  <button
                    type="button"
                    onClick={handleCopy}
                    className="surface-transition inline-flex items-center gap-1.5 rounded-md border border-[#303B54] bg-[#1B2236] px-3 py-1.5 text-[13px] font-medium text-[#EAF0FF] hover:border-[#34E5C0]"
                  >
                    {copied ? (
                      <>
                        <Check className="h-3.5 w-3.5 text-[#34E5C0]" aria-hidden="true" />
                        <span>Copied</span>
                      </>
                    ) : (
                      <>
                        <Copy className="h-3.5 w-3.5 text-[#9AA6C0]" aria-hidden="true" />
                        <span>Copy</span>
                      </>
                    )}
                  </button>
                </div>
                <AnimatePresence mode="wait">
                  <motion.pre
                    key={tab.id}
                    initial={{ opacity: 0, y: 6 }}
                    animate={{ opacity: 1, y: 0 }}
                    exit={{ opacity: 0, y: -6 }}
                    transition={{ duration: 0.18, ease: [0.22, 1, 0.36, 1] }}
                    className="font-mono-code whitespace-pre-wrap break-words p-6 text-[13px] leading-[1.65] text-[#EAF0FF] sm:text-[14px]"
                  >
                    <code>{tab.snippet}</code>
                  </motion.pre>
                </AnimatePresence>
              </div>
            </div>
          </div>

          {/* Ecosystem Surfaces Strip */}
          <div className="mt-12 grid grid-cols-1 divide-y divide-[#222B40] rounded-2xl border border-[#222B40] bg-[#121829] md:grid-cols-3 md:divide-x md:divide-y-0">
            {ECOSYSTEM_SURFACES.map((surface) => (
              <a
                key={surface.name}
                href={surface.href}
                target="_blank"
                rel="noopener noreferrer"
                className="surface-transition group flex items-start justify-between gap-4 p-6 hover:bg-[#1B2236]/55"
              >
                <div>
                  <p className="text-[15px] font-semibold text-[#EAF0FF] group-hover:text-[#34E5C0]">
                    {surface.name}
                  </p>
                  <p className="mt-1.5 text-[14px] leading-[1.55] text-[#9AA6C0]">
                    {surface.desc}
                  </p>
                </div>
                <ArrowUpRight
                  className="mt-0.5 h-4 w-4 shrink-0 text-[#828FA8] transition-colors group-hover:text-[#34E5C0]"
                  aria-hidden="true"
                />
              </a>
            ))}
          </div>
        </div>
      </section>
    </MotionConfig>
  );
}
