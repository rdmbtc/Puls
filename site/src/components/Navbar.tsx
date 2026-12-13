"use client";

import { useEffect, useRef, useState } from "react";
import Image from "next/image";
import { AnimatePresence, MotionConfig, motion } from "motion/react";
import { Menu, X, ArrowUpRight } from "lucide-react";

const NAV_ITEMS = [
  { id: "mainnet", label: "Mainnet", href: "#mainnet" },
  { id: "agents", label: "Agents", href: "#agents" },
  { id: "proofs", label: "Proofs", href: "#proofs" },
  { id: "memory", label: "Memory", href: "#memory" },
  { id: "signals", label: "Signals", href: "#signals" },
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
  const headerRef = useRef<HTMLElement | null>(null);
  const menuButtonRef = useRef<HTMLButtonElement | null>(null);
  const mobileNavRef = useRef<HTMLElement | null>(null);
  const progressRef = useRef<HTMLDivElement | null>(null);

  useEffect(() => {
    const onScroll = () => {
      const y = window.scrollY;
      setScrolled(y > 80);
      const scrollable = document.documentElement.scrollHeight - window.innerHeight;
      if (progressRef.current) {
        progressRef.current.style.transform = `scaleX(${scrollable > 0 ? Math.min(1, y / scrollable) : 0})`;
      }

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
    window.addEventListener("resize", onScroll);
    return () => {
      window.removeEventListener("scroll", onScroll);
      window.removeEventListener("resize", onScroll);
    };
  }, []);

  useEffect(() => {
    if (!mobileOpen) return;

    const focusTimer = window.setTimeout(() => {
      mobileNavRef.current?.querySelector<HTMLAnchorElement>("a")?.focus();
    }, 80);
    const closeOnEscape = (event: KeyboardEvent) => {
      if (event.key !== "Escape") return;
      event.preventDefault();
      setMobileOpen(false);
      menuButtonRef.current?.focus();
    };
    const closeOnOutsidePress = (event: PointerEvent) => {
      if (event.target instanceof Node && !headerRef.current?.contains(event.target)) {
        setMobileOpen(false);
      }
    };
    const desktop = window.matchMedia("(min-width: 1024px)");
    const closeOnDesktop = () => {
      if (desktop.matches) setMobileOpen(false);
    };
    window.addEventListener("keydown", closeOnEscape);
    window.addEventListener("pointerdown", closeOnOutsidePress);
    desktop.addEventListener("change", closeOnDesktop);
    return () => {
      window.clearTimeout(focusTimer);
      window.removeEventListener("keydown", closeOnEscape);
      window.removeEventListener("pointerdown", closeOnOutsidePress);
      desktop.removeEventListener("change", closeOnDesktop);
    };
  }, [mobileOpen]);

  const currentHighlight = hoveredId ?? activeId;
  return (
    <MotionConfig reducedMotion="user">
      <header
        ref={headerRef}
        className="pointer-events-none fixed inset-x-0 top-0 z-[60] flex justify-center px-4 pt-3.5 sm:pt-4"
      >
        <motion.div
          layout
          transition={ISLAND_SPRING}
          style={{ borderRadius: mobileOpen ? 24 : 9999 }}
          className={`pointer-events-auto relative w-full border backdrop-blur-xl transition-colors duration-200 ${
            mobileOpen
              ? "max-w-md border-[#303B54] bg-[#0A0E1A]/95 shadow-[0_20px_50px_rgba(0,0,0,0.65)]"
              : "max-w-4xl border-[#303B54] bg-[#121829]/90 shadow-[0_12px_36px_rgba(0,0,0,0.5)]"
          }`}
        >
          <div className="flex h-12 items-center justify-between gap-2 px-2.5 sm:h-13 sm:px-3">
            {/* Brand Pill */}
            <a
              href="#story"
              onClick={() => setMobileOpen(false)}
              className="flex min-h-11 shrink-0 items-center gap-2.5 rounded-full px-2 py-1 text-[#EAF0FF]"
            >
              <Image
                src="/logo.png"
                alt="Puls mark"
                width={26}
                height={26}
                className="rounded-lg"
                priority
              />
              <span className="font-display text-[17px] font-bold tracking-[-0.02em] max-[360px]:hidden">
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
                    title="Arc Mainnet"
                    className="hidden h-1.5 w-1.5 rounded-full bg-[#34E5C0] sm:inline-block"
                  />
                )}
              </AnimatePresence>
            </a>

            {/* Desktop Navigation Links inside the Island */}
            <nav
              aria-label="Primary"
              onMouseLeave={() => setHoveredId(null)}
              className="hidden items-center gap-0.5 lg:flex"
            >
              {NAV_ITEMS.map((item) => {
                const isHighlighted = currentHighlight === item.id;
                return (
                  <a
                    key={item.id}
                    href={item.href}
                    onMouseEnter={() => setHoveredId(item.id)}
                    onFocus={() => setHoveredId(item.id)}
                    onBlur={() => setHoveredId(null)}
                    aria-current={activeId === item.id ? "location" : undefined}
                    className={`relative isolate inline-flex min-h-11 items-center rounded-full px-3 py-1.5 text-[13.5px] font-medium transition-colors duration-150 ${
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
                className="cta-neon inline-flex min-h-11 items-center gap-1 rounded-full bg-[#F65FA9] px-3.5 py-1.5 text-[13px] font-semibold text-[#0A0E1A]"
              >
                <span>Open Puls App</span>
                <ArrowUpRight className="h-3.5 w-3.5" aria-hidden="true" />
              </a>

              <button
                ref={menuButtonRef}
                type="button"
                aria-label={mobileOpen ? "Close menu" : "Open menu"}
                aria-expanded={mobileOpen}
                aria-controls="mobile-navigation"
                onClick={() => setMobileOpen((prev) => !prev)}
                className="inline-flex h-11 w-11 items-center justify-center rounded-full border border-[#222B40] bg-[#121829] text-[#EAF0FF] transition-colors hover:border-[#303B54] lg:hidden"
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
                className="overflow-hidden border-t border-[#222B40] lg:hidden"
              >
                <nav ref={mobileNavRef} id="mobile-navigation" aria-label="Mobile navigation" data-lenis-prevent className="flex max-h-[calc(100dvh-96px)] flex-col gap-1 overflow-y-auto overscroll-contain px-3 py-3">
                  {NAV_ITEMS.map((item) => (
                    <a
                      key={item.id}
                      href={item.href}
                      aria-current={activeId === item.id ? "location" : undefined}
                      onClick={() => setMobileOpen(false)}
                      className={`flex min-h-12 items-center justify-between rounded-xl px-3 py-2.5 text-[14px] font-medium transition-colors ${
                        activeId === item.id
                          ? "bg-[#1B2236] text-[#EAF0FF]"
                          : "text-[#9AA6C0] hover:bg-[#121829] hover:text-[#EAF0FF]"
                      }`}
                    >
                      {item.label}
                      <ArrowUpRight className={`h-4 w-4 ${activeId === item.id ? "text-[#34E5C0]" : "text-[#828FA8]"}`} aria-hidden="true" />
                    </a>
                  ))}

                  <div className="mt-2 grid grid-cols-2 gap-2 border-t border-[#222B40] pt-3 text-[13px] text-[#9AA6C0]">
                    <a
                      href="https://terminal.pulsmarket.tech"
                      target="_blank"
                      rel="noopener noreferrer"
                      className="flex min-h-11 items-center justify-center rounded-lg border border-[#222B40] bg-[#121829] px-3 py-2 text-center hover:text-[#EAF0FF]"
                    >
                      Terminal
                    </a>
                    <a
                      href="https://docs.pulsmarket.tech"
                      target="_blank"
                      rel="noopener noreferrer"
                      className="flex min-h-11 items-center justify-center rounded-lg border border-[#222B40] bg-[#121829] px-3 py-2 text-center hover:text-[#EAF0FF]"
                    >
                      Docs
                    </a>
                  </div>
                </nav>
              </motion.div>
            )}
          </AnimatePresence>
          <div aria-hidden="true" className={`pointer-events-none absolute inset-x-8 bottom-0 h-px overflow-hidden transition-opacity duration-200 ${scrolled && !mobileOpen ? "opacity-100" : "opacity-0"}`}>
            <div ref={progressRef} style={{ transform: "scaleX(0)" }} className="pulse-gradient-bg h-full w-full origin-left" />
          </div>
        </motion.div>
      </header>
    </MotionConfig>
  );
}
