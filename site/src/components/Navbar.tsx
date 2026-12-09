"use client";

import { useEffect, useState } from "react";
import Image from "next/image";
import { AnimatePresence, MotionConfig, motion } from "motion/react";
import { Menu, X, ArrowUpRight } from "lucide-react";

const NAV_ITEMS = [
  { id: "story", label: "Story", href: "#story" },
  { id: "agents", label: "Agents", href: "#agents" },
  { id: "proofs", label: "Proofs", href: "#proofs" },
  { id: "signals", label: "Signals", href: "#signals" },
  { id: "developers", label: "Developers", href: "#developers" },
] as const;

const EASE_OUT = [0.22, 1, 0.36, 1] as const;

export function Navbar() {
  const [scrolled, setScrolled] = useState(false);
  const [activeId, setActiveId] = useState<string>("");
  const [mobileOpen, setMobileOpen] = useState(false);

  useEffect(() => {
    const onScroll = () => {
      const y = window.scrollY;
      setScrolled(y > 80);

      let current = "";
      for (const item of NAV_ITEMS) {
        const el = document.getElementById(item.id);
        if (!el) continue;
        const rect = el.getBoundingClientRect();
        if (rect.top <= 180) {
          current = item.id;
        }
      }
      setActiveId(current);
    };

    onScroll();
    window.addEventListener("scroll", onScroll, { passive: true });
    return () => window.removeEventListener("scroll", onScroll);
  }, []);

  const visible = scrolled || mobileOpen;

  return (
    <MotionConfig reducedMotion="user">
      <header
        aria-hidden={!visible}
        inert={!visible ? true : undefined}
        className={`fixed inset-x-0 top-0 z-50 border-b border-[#222B40]/90 bg-[#0A0E1A]/90 backdrop-blur-md transition-[opacity,transform] duration-250 ease-[cubic-bezier(0.22,1,0.36,1)] ${
          visible
            ? "pointer-events-auto translate-y-0 opacity-100"
            : "pointer-events-none -translate-y-2 opacity-0"
        }`}
      >
        <div className="mx-auto flex h-14 max-w-6xl items-center justify-between gap-4 px-6">
          <a
            href="#"
            onClick={() => setMobileOpen(false)}
            className="flex shrink-0 items-center gap-2.5 rounded-md text-[#EAF0FF]"
          >
            <Image
              src="/logo.png"
              alt="Puls mark"
              width={24}
              height={24}
              className="rounded-md"
              priority
            />
            <span className="font-display text-[17px] font-bold tracking-[-0.02em]">
              Puls
            </span>
          </a>

          <nav aria-label="Primary" className="hidden items-center gap-1 md:flex">
            {NAV_ITEMS.map((item) => {
              const isActive = activeId === item.id;
              return (
                <a
                  key={item.id}
                  href={item.href}
                  className={`relative rounded-lg px-3 py-1.5 text-[13.5px] font-medium transition-colors duration-150 ${
                    isActive
                      ? "bg-[#1B2236] text-[#EAF0FF]"
                      : "text-[#9AA6C0] hover:text-[#EAF0FF]"
                  }`}
                >
                  {item.label}
                </a>
              );
            })}
          </nav>

          <div className="flex shrink-0 items-center gap-2">
            <a
              href="https://app.pulsmarket.tech"
              target="_blank"
              rel="noopener noreferrer"
              className="surface-transition inline-flex items-center gap-1.5 rounded-lg bg-[#34E5C0] px-3.5 py-1.5 text-[13px] font-semibold text-[#0A0E1A] hover:bg-[#52EBD0]"
            >
              <span>Launch App</span>
              <ArrowUpRight className="h-3.5 w-3.5" aria-hidden="true" />
            </a>

            <button
              type="button"
              aria-label={mobileOpen ? "Close menu" : "Open menu"}
              aria-expanded={mobileOpen}
              onClick={() => setMobileOpen((prev) => !prev)}
              className="inline-flex h-8 w-8 items-center justify-center rounded-lg border border-[#222B40] bg-[#121829] text-[#EAF0FF] transition-colors hover:border-[#303B54] md:hidden"
            >
              {mobileOpen ? (
                <X className="h-4 w-4" aria-hidden="true" />
              ) : (
                <Menu className="h-4 w-4" aria-hidden="true" />
              )}
            </button>
          </div>
        </div>

        <AnimatePresence initial={false}>
          {mobileOpen && (
            <motion.div
              key="mobile-nav-drawer"
              initial={{ opacity: 0, y: -6 }}
              animate={{ opacity: 1, y: 0 }}
              exit={{ opacity: 0, y: -6 }}
              transition={{ duration: 0.18, ease: EASE_OUT }}
              className="border-t border-[#222B40] bg-[#0A0E1A] md:hidden"
            >
              <div className="mx-auto flex max-w-6xl flex-col gap-1 px-6 py-3">
                {NAV_ITEMS.map((item) => (
                  <a
                    key={item.id}
                    href={item.href}
                    onClick={() => setMobileOpen(false)}
                    className={`rounded-lg px-3 py-2 text-[14px] font-medium transition-colors ${
                      activeId === item.id
                        ? "bg-[#1B2236] text-[#EAF0FF]"
                        : "text-[#9AA6C0] hover:bg-[#121829] hover:text-[#EAF0FF]"
                    }`}
                  >
                    {item.label}
                  </a>
                ))}

                <div className="mt-2 grid grid-cols-2 gap-2 border-t border-[#222B40] pt-3 text-[13px] text-[#9AA6C0]">
                  <a
                    href="https://terminal.pulsmarket.tech"
                    target="_blank"
                    rel="noopener noreferrer"
                    className="rounded-lg border border-[#222B40] bg-[#121829] px-3 py-2 text-center hover:text-[#EAF0FF]"
                  >
                    Terminal
                  </a>
                  <a
                    href="https://docs.pulsmarket.tech"
                    target="_blank"
                    rel="noopener noreferrer"
                    className="rounded-lg border border-[#222B40] bg-[#121829] px-3 py-2 text-center hover:text-[#EAF0FF]"
                  >
                    Docs
                  </a>
                </div>
              </div>
            </motion.div>
          )}
        </AnimatePresence>
      </header>
    </MotionConfig>
  );
}
