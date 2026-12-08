"use client";

import { useEffect, useState } from "react";
import Image from "next/image";
import { AnimatePresence, MotionConfig, motion } from "motion/react";
import { Menu, X, ArrowUpRight } from "lucide-react";

const NAV_ITEMS = [
  { id: "story", label: "Story", href: "#story" },
  { id: "agents", label: "Agents", href: "#agents" },
  { id: "traction", label: "Traction", href: "#traction" },
  { id: "proofs", label: "Proofs", href: "#proofs" },
  { id: "developers", label: "Developers", href: "#developers" },
] as const;

const ISLAND_SPRING = {
  type: "spring" as const,
  stiffness: 380,
  damping: 32,
  mass: 0.85,
};

export function Navbar() {
  const [scrolled, setScrolled] = useState(false);
  const [activeId, setActiveId] = useState<string>("");
  const [hoveredId, setHoveredId] = useState<string | null>(null);
  const [mobileOpen, setMobileOpen] = useState(false);

  useEffect(() => {
    const onScroll = () => {
      const y = window.scrollY;
      setScrolled(y > 80);

      // Determine active section based on scroll position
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

  const currentHighlight = hoveredId ?? activeId;
  const visible = scrolled || mobileOpen;

  return (
    <MotionConfig reducedMotion="user">
      <header
        aria-hidden={!visible}
        inert={!visible ? true : undefined}
        className={`pointer-events-none fixed inset-x-0 top-0 z-50 flex justify-center px-4 pt-3.5 transition-[opacity,transform] duration-300 ease-[cubic-bezier(0.22,1,0.36,1)] sm:pt-4 ${
          visible
            ? "translate-y-0 opacity-100"
            : "-translate-y-3 opacity-0"
        }`}
      >
          <motion.div
            layout
            transition={ISLAND_SPRING}
            style={{ borderRadius: mobileOpen ? 24 : 9999 }}
            className={`${visible ? "pointer-events-auto" : "pointer-events-none"} w-full border backdrop-blur-xl transition-colors duration-200 ${
              mobileOpen
                ? "max-w-md border-[#303B54] bg-[#0A0E1A]/95 shadow-[0_20px_50px_rgba(0,0,0,0.65)]"
                : "max-w-3xl border-[#303B54] bg-[#121829]/90 shadow-[0_12px_36px_rgba(0,0,0,0.5)]"
            }`}
          >
          <div className="flex h-12 items-center justify-between gap-2 px-2.5 sm:h-13 sm:px-3">
            {/* Brand Pill */}
            <a
              href="#"
              onClick={() => setMobileOpen(false)}
              className="flex shrink-0 items-center gap-2.5 rounded-full px-2 py-1 text-[#EAF0FF] focus:outline-none"
            >
              <Image
                src="/logo.png"
                alt="Puls mark"
                width={26}
                height={26}
                className="rounded-lg"
                priority
              />
              <span className="font-display text-[17px] font-bold tracking-[-0.02em]">
                Puls
              </span>
              <AnimatePresence>
                {scrolled && (
                  <motion.span
                    key="arc-live-dot"
                    initial={{ opacity: 0, scale: 0.6 }}
                    animate={{ opacity: 1, scale: 1 }}
                    exit={{ opacity: 0, scale: 0.6 }}
                    transition={{ duration: 0.2 }}
                    title="Arc Testnet Live"
                    className="hidden h-1.5 w-1.5 rounded-full bg-[#34E5C0] sm:inline-block"
                  />
                )}
              </AnimatePresence>
            </a>

            {/* Desktop Navigation Links inside the Island */}
            <nav
              aria-label="Primary"
              onMouseLeave={() => setHoveredId(null)}
              className="hidden items-center gap-0.5 md:flex"
            >
              {NAV_ITEMS.map((item) => {
                const isHighlighted = currentHighlight === item.id;
                return (
                  <a
                    key={item.id}
                    href={item.href}
                    onMouseEnter={() => setHoveredId(item.id)}
                    className={`relative rounded-full px-3 py-1.5 text-[13.5px] font-medium transition-colors duration-150 ${
                      isHighlighted
                        ? "text-[#EAF0FF]"
                        : "text-[#9AA6C0] hover:text-[#EAF0FF]"
                    }`}
                  >
                    {isHighlighted && (
                      <motion.span
                        layoutId="island-active-pill"
                        transition={ISLAND_SPRING}
                        className="absolute inset-0 -z-10 rounded-full border border-[#303B54]/80 bg-[#1B2236]"
                      />
                    )}
                    {item.label}
                  </a>
                );
              })}
            </nav>

            {/* Right CTA + Mobile Toggle */}
            <div className="flex shrink-0 items-center gap-1.5">
              <a
                href="https://app.pulsmarket.tech"
                target="_blank"
                rel="noopener noreferrer"
                className="cta-neon inline-flex items-center gap-1 rounded-full bg-[#F65FA9] px-3.5 py-1.5 text-[13px] font-semibold text-[#0A0E1A]"
              >
                <span>Launch App</span>
                <ArrowUpRight className="h-3.5 w-3.5" aria-hidden="true" />
              </a>

              <button
                type="button"
                aria-label={mobileOpen ? "Close menu" : "Open menu"}
                aria-expanded={mobileOpen}
                onClick={() => setMobileOpen((prev) => !prev)}
                className="inline-flex h-8 w-8 items-center justify-center rounded-full border border-[#222B40] bg-[#121829] text-[#EAF0FF] transition-colors hover:border-[#303B54] md:hidden"
              >
                {mobileOpen ? (
                  <X className="h-4 w-4" aria-hidden="true" />
                ) : (
                  <Menu className="h-4 w-4" aria-hidden="true" />
                )}
              </button>
            </div>
          </div>

          {/* Expandable Mobile Island Drawer */}
          <AnimatePresence initial={false}>
            {mobileOpen && (
              <motion.div
                key="mobile-island-drawer"
                initial={{ opacity: 0, height: 0 }}
                animate={{ opacity: 1, height: "auto" }}
                exit={{ opacity: 0, height: 0 }}
                transition={{ duration: 0.24, ease: [0.22, 1, 0.36, 1] }}
                className="overflow-hidden border-t border-[#222B40] md:hidden"
              >
                <div className="flex flex-col gap-1 px-3 py-3">
                  {NAV_ITEMS.map((item) => (
                    <a
                      key={item.id}
                      href={item.href}
                      onClick={() => setMobileOpen(false)}
                      className={`rounded-xl px-3 py-2.5 text-[14px] font-medium transition-colors ${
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
        </motion.div>
      </header>
    </MotionConfig>
  );
}
