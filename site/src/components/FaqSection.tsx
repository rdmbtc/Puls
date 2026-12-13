"use client";

import { useState } from "react";
import { ChevronDown } from "lucide-react";

import { FAQ_ITEMS } from "@/lib/faq";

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
            Circle wallets, USDC on Arc, mainnet proofs, and autonomous agents.
          </p>
        </div>

        <div className="mt-10 overflow-hidden divide-y divide-[#222B40] rounded-2xl border border-[#222B40] bg-[#121829]">
          {FAQ_ITEMS.map((item, idx) => {
            const isOpen = openIndex === idx;
            return (
              <div key={item.q} className={`transition-colors duration-200 ${isOpen ? "bg-[#1B2236]/45" : ""}`}>
                <h3>
                <button
                  type="button"
                  id={`faq-question-${idx}`}
                  aria-expanded={isOpen}
                  aria-controls={`faq-answer-${idx}`}
                  onClick={() => setOpenIndex(isOpen ? null : idx)}
                  onKeyDown={(event) => {
                    const next = event.key === "ArrowDown" ? (idx + 1) % FAQ_ITEMS.length : event.key === "ArrowUp" ? (idx + FAQ_ITEMS.length - 1) % FAQ_ITEMS.length : event.key === "Home" ? 0 : event.key === "End" ? FAQ_ITEMS.length - 1 : null;
                    if (next === null) return;
                    event.preventDefault();
                    document.getElementById(`faq-question-${next}`)?.focus();
                  }}
                  className="group flex min-h-16 w-full items-center justify-between gap-4 px-5 py-5 text-left transition-colors hover:bg-[#1B2236]/40 sm:px-6"
                >
                  <span className="text-[15.5px] font-semibold leading-relaxed text-[#EAF0FF]">
                    {item.q}
                  </span>
                  <span className={`flex h-8 w-8 shrink-0 items-center justify-center rounded-full border transition-colors duration-200 ${isOpen ? "border-[#303B54] bg-[#1B2236] text-[#34E5C0]" : "border-transparent text-[#9AA6C0] group-hover:border-[#303B54]"}`}>
                    <ChevronDown className={`h-4 w-4 transition-transform duration-200 motion-reduce:transition-none ${isOpen ? "rotate-180" : ""}`} aria-hidden="true" />
                  </span>
                </button>
                </h3>

                <div
                  id={`faq-answer-${idx}`}
                  role="region"
                  aria-labelledby={`faq-question-${idx}`}
                  aria-hidden={!isOpen}
                  className={`grid transition-[grid-template-rows,opacity] duration-200 ease-[cubic-bezier(0.22,1,0.36,1)] motion-reduce:transition-none ${
                    isOpen ? "grid-rows-[1fr] opacity-100" : "grid-rows-[0fr] opacity-0"
                  }`}
                >
                  <div className="overflow-hidden">
                    <p className="max-w-[78ch] px-5 pb-6 text-[15px] leading-[1.75] text-[#9AA6C0] sm:px-6">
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
