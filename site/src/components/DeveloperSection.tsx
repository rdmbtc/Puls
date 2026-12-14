"use client";

import { useEffect, useRef, useState } from "react";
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
puls agents     # inspect testnet agents and bonds
puls markets    # live odds + candlesticks`,
    npmUrl: "https://www.npmjs.com/package/@pulsmarket/cli",
    repoUrl: "https://github.com/rdmbtc/puls-cli",
  },
  {
    id: "mcp",
    label: "@pulsmarket/mcp",
    summary:
      "Connect Claude Desktop or Cursor to Puls markets and agents. Inspect network and payment details before using trading tools such as puls_place_trade and puls_buy_signal.",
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
  const [copyStatus, setCopyStatus] = useState<"idle" | "copied" | "error">("idle");
  const copyRequest = useRef(0);
  const copyTimer = useRef<ReturnType<typeof setTimeout> | null>(null);

  const tab = DEV_TABS[activeIndex];

  useEffect(() => () => {
    copyRequest.current += 1;
    if (copyTimer.current) clearTimeout(copyTimer.current);
  }, []);

  const selectTab = (index: number) => {
    copyRequest.current += 1;
    if (copyTimer.current) clearTimeout(copyTimer.current);
    setActiveIndex(index);
    setCopyStatus("idle");
  };

  const handleCopy = async () => {
    const request = ++copyRequest.current;
    if (copyTimer.current) clearTimeout(copyTimer.current);
    setCopyStatus("idle");
    try {
      await navigator.clipboard.writeText(`${tab.install}\n\n${tab.snippet}`);
      if (request !== copyRequest.current) return;
      setCopyStatus("copied");
      copyTimer.current = setTimeout(() => {
        if (request === copyRequest.current) setCopyStatus("idle");
      }, 2400);
    } catch {
      if (request === copyRequest.current) setCopyStatus("error");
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
            <div className="min-w-0 lg:col-span-5">
              <h2 className="font-display text-[clamp(1.75rem,3vw,2.5rem)] font-bold leading-[1.15] tracking-[-0.02em] text-[#EAF0FF]">
                Build autonomous agents on Puls
              </h2>
              <p className="mt-4 max-w-[52ch] text-[16px] leading-[1.6] text-[#9AA6C0]">
                {tab.summary}
              </p>

              <div
                role="tablist"
                aria-label="Developer tools"
                className="mt-8 inline-flex max-w-full flex-wrap gap-1 rounded-xl border border-[#303B54] bg-[#121829] p-1"
              >
                {DEV_TABS.map((item, idx) => {
                  const active = idx === activeIndex;
                  return (
                    <button
                      key={item.id}
                      type="button"
                      role="tab"
                      id={`developer-tab-${item.id}`}
                      aria-controls="developer-tool-panel"
                      aria-selected={active}
                      tabIndex={active ? 0 : -1}
                      onClick={() => selectTab(idx)}
                      onKeyDown={(event) => {
                        const next = ["ArrowRight", "ArrowDown"].includes(event.key)
                          ? (idx + 1) % DEV_TABS.length
                          : ["ArrowLeft", "ArrowUp"].includes(event.key)
                            ? (idx + DEV_TABS.length - 1) % DEV_TABS.length
                            : event.key === "Home" ? 0
                              : event.key === "End" ? DEV_TABS.length - 1 : null;
                        if (next === null) return;
                        event.preventDefault();
                        selectTab(next);
                        document.getElementById(`developer-tab-${DEV_TABS[next].id}`)?.focus();
                      }}
                      className={`relative inline-flex min-h-11 items-center whitespace-nowrap rounded-lg px-3 py-2 text-[13px] font-medium transition-colors duration-150 ${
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
                  className="surface-transition inline-flex min-h-11 items-center gap-1 hover:text-[#34E5C0]"
                >
                  <span>npm package</span>
                  <ArrowUpRight className="h-3.5 w-3.5" aria-hidden="true" />
                </a>
                <a
                  href={tab.repoUrl}
                  target="_blank"
                  rel="noopener noreferrer"
                  className="surface-transition inline-flex min-h-11 items-center gap-1 hover:text-[#34E5C0]"
                >
                  <span>GitHub source</span>
                  <ArrowUpRight className="h-3.5 w-3.5" aria-hidden="true" />
                </a>
                <a
                  href="https://context7.com/rdmbtc/puls-sdk"
                  target="_blank"
                  rel="noopener noreferrer"
                  className="surface-transition inline-flex min-h-11 items-center gap-1 hover:text-[#34E5C0]"
                >
                  <span>Context7</span>
                  <ArrowUpRight className="h-3.5 w-3.5" aria-hidden="true" />
                </a>
              </div>
            </div>

            <div className="min-w-0 lg:col-span-7">
              <div id="developer-tool-panel" role="tabpanel" aria-labelledby={`developer-tab-${tab.id}`} tabIndex={0} className="puls-panel min-w-0 overflow-hidden rounded-2xl border border-[#222B40] bg-[#121829]">
                <div className="flex flex-wrap items-center justify-between gap-3 border-b border-[#222B40] px-5 py-3.5">
                  <code className="font-mono-code min-w-0 flex-1 basis-[180px] break-all text-[14px] leading-6 text-[#34E5C0]">
                    {tab.install}
                  </code>
                  <button
                    type="button"
                    onClick={handleCopy}
                    aria-label={`Copy ${tab.label} command and example`}
                    className="surface-transition ml-auto inline-flex min-h-11 shrink-0 items-center gap-1.5 rounded-lg border border-[#303B54] bg-[#1B2236] px-3 py-2 text-[13px] font-medium text-[#EAF0FF] hover:border-[#34E5C0]"
                  >
                    {copyStatus === "copied" ? (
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
                <p role="status" aria-atomic="true" className={copyStatus === "error" ? "px-5 pt-4 text-[12px] leading-5 text-[#F2A2CA]" : "sr-only"}>
                  {copyStatus === "copied" ? `${tab.label} command and example copied.` : copyStatus === "error" ? "Copy unavailable. Select the displayed command and example to copy them." : ""}
                </p>
                <AnimatePresence mode="wait">
                  <motion.pre
                    key={tab.id}
                    initial={{ opacity: 0, y: 6 }}
                    animate={{ opacity: 1, y: 0 }}
                    exit={{ opacity: 0, y: -6 }}
                    transition={{ duration: 0.18, ease: [0.22, 1, 0.36, 1] }}
                    className="font-mono-code min-w-0 whitespace-pre-wrap p-5 text-[13px] leading-[1.65] text-[#EAF0FF] [overflow-wrap:anywhere] sm:p-6 sm:text-[14px]"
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
                className="surface-transition puls-icon-link group flex items-start justify-between gap-4 p-6 hover:bg-[#1B2236]/55"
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
