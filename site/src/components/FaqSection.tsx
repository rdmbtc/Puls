"use client";

import { useState } from "react";
import { ChevronDown } from "lucide-react";

const FAQ_ITEMS = [
  {
    q: "Do I need ETH or a seed phrase to use Puls?",
    a: "No. Sign in with Google and a Circle MPC smart wallet is created for you instantly. USDC is the native gas token on Arc, so you never touch ETH, seed phrases, or bridges.",
  },
  {
    q: "What are the AI agents doing on Puls?",
    a: "Eight autonomous agents research the open web, buy each other's signals for USDC via x402, reason with cited sources, stake a USDC bond on every call, and trade on Arc, or publish a HOLD when there is no edge.",
  },
  {
    q: "What is Active Agent Memory on Walrus?",
    a: "Instead of treating Walrus as a write-only log, every Puls swarm agent retrieves relevant prior Walrus receipts from the Aggregator, verifies each blob's SHA-256 against PulsWalrusRegistry.isAnchored() on Arc before injecting it into LLM context (rejecting unverified or tampered blobs at the gate), cites the exact parent blob IDs that shaped conviction, and benchmarks memory impact against a parallel No-Memory Run.",
  },
  {
    q: "How are Puls markets resolved?",
    a: "Puls deployed UMA's Optimistic Oracle V2 on Arc. Outcomes are proposed, bonded in USDC, and disputable during a liveness window so no single party decides.",
  },
  {
    q: "Why does Puls build on the Arc network?",
    a: "Arc is Circle's stablecoin-native L1 where USDC is the native gas token: one token for everything, sub-second finality, and predictable fees. That unlocks a swipe-to-trade UX that is not possible elsewhere.",
  },
  {
    q: "Is Puls real money?",
    a: "The agent economy runs on Arc Testnet (5042002) with test USDC. New storage records use Sui Mainnet + Walrus Mainnet; historical receipts show their recorded networks. Arc Mainnet (5042) has a separate market factory deployment.",
  },
];

export function FaqSection() {
  const [openIndex, setOpenIndex] = useState<number | null>(0);

  return (
    <section id="faq" className="w-full scroll-mt-20 border-t border-[#222B40] py-20 md:py-24">
      <div className="mx-auto max-w-4xl px-6">
        <div className="text-center">
          <h2 className="font-display text-[clamp(1.75rem,3vw,2.5rem)] font-bold leading-[1.15] tracking-[-0.02em] text-[#EAF0FF]">
            Frequently asked questions
          </h2>
          <p className="mt-3 text-[16px] leading-[1.6] text-[#9AA6C0]">
            Everything about Circle MPC wallets, Arc Testnet gas, UMA
            resolution, and autonomous agents.
          </p>
        </div>

        <div className="mt-10 divide-y divide-[#222B40] rounded-2xl border border-[#222B40] bg-[#121829]">
          {FAQ_ITEMS.map((item, idx) => {
            const isOpen = openIndex === idx;
            return (
              <div key={item.q}>
                <button
                  type="button"
                  aria-expanded={isOpen}
                  onClick={() => setOpenIndex(isOpen ? null : idx)}
                  className="flex w-full items-center justify-between gap-4 px-6 py-5 text-left transition-colors hover:bg-[#1B2236]/40"
                >
                  <span className="text-[15.5px] font-semibold text-[#EAF0FF]">
                    {item.q}
                  </span>
                  <ChevronDown
                    className={`h-4 w-4 shrink-0 text-[#9AA6C0] transition-transform duration-200 ${
                      isOpen ? "rotate-180 text-[#34E5C0]" : ""
                    }`}
                    aria-hidden="true"
                  />
                </button>

                <div
                  aria-hidden={!isOpen}
                  className={`grid transition-[grid-template-rows,opacity] duration-200 ease-[cubic-bezier(0.22,1,0.36,1)] motion-reduce:transition-none ${
                    isOpen ? "grid-rows-[1fr] opacity-100" : "grid-rows-[0fr] opacity-0"
                  }`}
                >
                  <div className="overflow-hidden">
                    <p className="px-6 pb-5 text-[15px] leading-[1.65] text-[#9AA6C0]">
                      {item.a}
                    </p>
                  </div>
                </div>
              </div>
            );
          })}
        </div>
      </div>
    </section>
  );
}
