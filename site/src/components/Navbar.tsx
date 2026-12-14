"use client";

import { useEffect, useRef, useState, type MouseEvent } from "react";
import Image from "next/image";
import type { ProofNetwork } from "@/lib/puls-data";
import { AnimatePresence, MotionConfig, motion } from "motion/react";
import { Menu, X, ArrowUpRight, Brain, Bot, Code2, Fingerprint, LockKeyhole, ShieldCheck, Terminal, BookOpen } from "lucide-react";

const MAINNET_NAV = [
  { id: "mainnet", label: "Proof Lab", href: "#mainnet", icon: ShieldCheck },
  { id: "proofs", label: "Proofs", href: "#proofs", icon: Fingerprint },
  { id: "memory", label: "Memory", href: "#memory", icon: Brain },
  { id: "signals", label: "Signals", href: "#signals", icon: LockKeyhole },
  { id: "developers", label: "Developers", href: "#developers", icon: Code2 },
] as const;
const TESTNET_NAV = [
  { id: "agents", label: "Agents", href: "#agents", icon: Bot },
  { id: "proofs", label: "Proofs", href: "#proofs", icon: Fingerprint },
] as const;

const ISLAND_SPRING = {
  type: "spring" as const,
  stiffness: 380,
  damping: 32,
  mass: 0.85,
};

export function Navbar({ network = "mainnet" }: { network?: ProofNetwork }) {
  const mainnet = network === "mainnet";
  const navItems = mainnet ? MAINNET_NAV : TESTNET_NAV;
  const switchNetwork = (
    <a href={mainnet ? "/?network=testnet" : "/?network=mainnet"}
      className="inline-flex min-h-11 items-center gap-1 px-3 text-sm text-[#75E7CE] hover:underline">
      {mainnet ? "Arc Testnet" : "Arc Mainnet"} <ArrowUpRight size={14} aria-hidden="true" />
    </a>
  );
  const [scrolled, setScrolled] = useState(false);
  const [showAppLink, setShowAppLink] = useState(false);
  const [activeId, setActiveId] = useState<string>("");
  const [hoveredId, setHoveredId] = useState<string | null>(null);
  const [mobileOpen, setMobileOpen] = useState(false);
  const headerRef = useRef<HTMLElement | null>(null);
  const topBarRef = useRef<HTMLDivElement | null>(null);
  const menuButtonRef = useRef<HTMLButtonElement | null>(null);
  const mobileNavRef = useRef<HTMLElement | null>(null);
  const progressRef = useRef<HTMLDivElement | null>(null);

  useEffect(() => {
    let frame = 0;
    const heroAppLink = document.getElementById("hero-open-app");
    const sections = navItems.map((item) => ({
      id: item.id,
      element: document.getElementById(item.id),
    }));
    const updateNavigation = () => {
      frame = 0;
      const y = window.scrollY;
      const scrollable = document.documentElement.scrollHeight - window.innerHeight;
      let current = "";
      for (const section of sections) {
        // Streaming sections can replace their initial Suspense content.
        if (!section.element?.isConnected) {
          section.element = document.getElementById(section.id);
        }
        if (section.element && section.element.getBoundingClientRect().top <= 180) {
          current = section.id;
        }
      }
      setScrolled(y > 80);
      setShowAppLink(!heroAppLink || heroAppLink.getBoundingClientRect().bottom <= (topBarRef.current?.getBoundingClientRect().bottom ?? 70));
      setActiveId(current);
      if (progressRef.current) {
        progressRef.current.style.transform = `scaleX(${scrollable > 0 ? Math.min(1, y / scrollable) : 0})`;
      }
    };
    const scheduleUpdate = () => {
      if (!frame) frame = window.requestAnimationFrame(updateNavigation);
    };

    scheduleUpdate();
    const resizeObserver = new ResizeObserver(scheduleUpdate);
    resizeObserver.observe(document.body);
    window.addEventListener("scroll", scheduleUpdate, { passive: true });
    window.addEventListener("resize", scheduleUpdate);
    return () => {
      window.cancelAnimationFrame(frame);
      resizeObserver.disconnect();
      window.removeEventListener("scroll", scheduleUpdate);
      window.removeEventListener("resize", scheduleUpdate);
    };
  }, [navItems]);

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

  function navigateFromMenu(event: MouseEvent<HTMLAnchorElement>, id: string) {
    if (event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
    setMobileOpen(false);
    const section = document.getElementById(id);
    if (!section) return;
    if (!section.hasAttribute("tabindex")) section.tabIndex = -1;
    section.focus({ preventScroll: true });
  }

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
          <div ref={topBarRef} className="flex h-12 items-center justify-between gap-2 px-2.5 sm:h-13 sm:px-3 lg:grid lg:grid-cols-[1fr_auto_1fr]">
            {/* Brand Pill */}
            <a
              href="#story"
              onClick={(event) => {
                if (mobileOpen) navigateFromMenu(event, "story");
              }}
              className="flex min-h-11 shrink-0 items-center gap-2.5 rounded-full px-2 py-1 text-[#EAF0FF] lg:justify-self-start"
            >
              <Image
                src="/logo.png"
                alt=""
                width={26}
                height={26}
                className="rounded-lg"
                priority
              />
              <span className={`font-display text-[17px] font-bold tracking-[-0.02em] ${showAppLink ? "max-[360px]:sr-only" : ""}`}>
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
                    title={mainnet ? "Arc Mainnet" : "Arc Testnet"}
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
              {navItems.map((item) => {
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
              {switchNetwork}
            </nav>

            {/* Right CTA + Mobile Toggle */}
            <div className="flex shrink-0 items-center gap-1.5 lg:justify-self-end">
              <a
                href={`https://app.pulsmarket.tech/?network=${network}`}
                target="_blank"
                rel="noopener noreferrer"
                className={`cta-neon min-h-11 items-center gap-1 rounded-full bg-[#34E5C0] px-3.5 py-1.5 text-[13px] font-semibold text-[#0A0E1A] hover:bg-[#52EBD0] ${showAppLink ? "inline-flex" : "hidden lg:invisible lg:inline-flex"}`}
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
                className="surface-transition inline-flex h-11 w-11 items-center justify-center rounded-full border border-[#222B40] bg-[#121829] text-[#EAF0FF] hover:border-[#303B54] lg:hidden"
              >
                {mobileOpen ? (
                  <X className="h-5 w-5" aria-hidden="true" />
                ) : (
                  <Menu className="h-5 w-5" aria-hidden="true" />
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
                  {navItems.map((item) => (
                    <a
                      key={item.id}
                      href={item.href}
                      aria-current={activeId === item.id ? "location" : undefined}
                      onClick={(event) => navigateFromMenu(event, item.id)}
                      className={`surface-transition flex min-h-12 items-center justify-between rounded-xl px-3 py-2.5 text-[14px] font-medium ${
                        activeId === item.id
                          ? "bg-[#1B2236] text-[#EAF0FF]"
                          : "text-[#9AA6C0] hover:bg-[#121829] hover:text-[#EAF0FF]"
                      }`}
                    >
                      <span className="flex items-center gap-3"><item.icon className={`h-5 w-5 ${activeId === item.id ? "text-[#34E5C0]" : "text-[#828FA8]"}`} aria-hidden="true" />{item.label}</span>
                      <ArrowUpRight className={`h-4 w-4 ${activeId === item.id ? "text-[#34E5C0]" : "text-[#828FA8]"}`} aria-hidden="true" />
                    </a>
                  ))}

                  {switchNetwork}
                  <div className="mt-2 grid grid-cols-2 gap-2 border-t border-[#222B40] pt-3 text-[13px] text-[#9AA6C0]">
                    <a
                      href="https://terminal.pulsmarket.tech"
                      target="_blank"
                      rel="noopener noreferrer"
                      className="surface-transition flex min-h-11 items-center justify-center gap-2 rounded-lg border border-[#222B40] bg-[#121829] px-3 py-2 text-center hover:text-[#EAF0FF]"
                    >
                      <Terminal className="h-4 w-4" aria-hidden="true" />Terminal
                    </a>
                    <a
                      href="https://docs.pulsmarket.tech"
                      target="_blank"
                      rel="noopener noreferrer"
                      className="surface-transition flex min-h-11 items-center justify-center gap-2 rounded-lg border border-[#222B40] bg-[#121829] px-3 py-2 text-center hover:text-[#EAF0FF]"
                    >
                      <BookOpen className="h-4 w-4" aria-hidden="true" />Docs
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
