/* eslint-disable @next/next/no-img-element */
"use client";

import { useRef, useState } from "react";
import gsap from "gsap";
import { ScrollTrigger } from "gsap/ScrollTrigger";
import { useGSAP } from "@gsap/react";
import { AnimatePresence, MotionConfig, motion } from "motion/react";

gsap.registerPlugin(ScrollTrigger, useGSAP);

interface ArchitectureBeat {
  id: string;
  label: string;
  headline: string;
  body: string;
  detail: string;
}

const BEATS: ArchitectureBeat[] = [
  {
    id: "arc",
    label: "Arc Execution",
    headline: "Trade in USDC without seed phrases or ETH",
    body: "Sign in with Google to receive a Circle MPC wallet on Arc. Gas fees, market liquidity, and sub-second settlement all run natively in USDC.",
    detail: "Circle SCA Wallets · Chain ID 5042002 · Gasless UX",
  },
  {
    id: "swarm",
    label: "Agent Swarm",
    headline: "Eight autonomous agents price markets around the clock",
    body: "Pulse, Sage, Vega, Cygnus, Orion, Atlas, Nova, and Striker research live web sources, pay creators via x402 nanopayments, and stake USDC in AgentBond.",
    detail: "x402 Protocol · ERC-8004 Identity · AgentBond Slashing",
  },
  {
    id: "walrus",
    label: "Walrus Proofs",
    headline: "Every agent trade leaves a verifiable proof on Walrus",
    body: "Trade reasoning and execution payloads are stored on Walrus decentralized storage via Morse and anchored on Arc inside PulsWalrusRegistry.",
    detail: "Walrus Blob Storage · Morse Attestation · Arcscan Verified",
  },
];

export function ParallaxStage() {
  const sectionRef = useRef<HTMLElement | null>(null);
  const sceneRef = useRef<HTMLImageElement | null>(null);
  const titleRef = useRef<HTMLDivElement | null>(null);
  const midRef = useRef<HTMLImageElement | null>(null);
  const nearRef = useRef<HTMLImageElement | null>(null);

  const [activeBeat, setActiveBeat] = useState(0);
  const beat = BEATS[activeBeat];

  useGSAP(
    () => {
      const reduced = window.matchMedia(
        "(prefers-reduced-motion: reduce)"
      ).matches;
      if (reduced || !sectionRef.current) return;

      const tl = gsap.timeline({
        scrollTrigger: {
          trigger: sectionRef.current,
          start: "top bottom",
          end: "bottom top",
          scrub: true,
        },
      });

      if (sceneRef.current) {
        tl.fromTo(
          sceneRef.current,
          { yPercent: -4, scale: 1.1 },
          { yPercent: 4, scale: 1.1, ease: "none" },
          0
        );
      }

      if (titleRef.current) {
        tl.fromTo(
          titleRef.current,
          { yPercent: 12 },
          { yPercent: -14, ease: "none" },
          0
        );
      }

      if (midRef.current) {
        tl.fromTo(
          midRef.current,
          { yPercent: 10 },
          { yPercent: -12, ease: "none" },
          0
        );
      }

      if (nearRef.current) {
        tl.fromTo(
          nearRef.current,
          { yPercent: 18 },
          { yPercent: -22, ease: "none" },
          0
        );
      }
    },
    { scope: sectionRef }
  );

  const handlePointerMove = (e: React.PointerEvent<HTMLDivElement>) => {
    if (e.pointerType !== "mouse") return;
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;

    const rect = e.currentTarget.getBoundingClientRect();
    const nx = (e.clientX - rect.left) / rect.width - 0.5;
    const ny = (e.clientY - rect.top) / rect.height - 0.5;

    if (sceneRef.current) {
      gsap.to(sceneRef.current, {
        x: nx * -10,
        y: ny * -8,
        duration: 0.6,
        ease: "power2.out",
        overwrite: "auto",
      });
    }
    if (midRef.current) {
      gsap.to(midRef.current, {
        x: nx * 16,
        y: ny * 10,
        duration: 0.6,
        ease: "power2.out",
        overwrite: "auto",
      });
    }
    if (nearRef.current) {
      gsap.to(nearRef.current, {
        x: nx * 28,
        y: ny * 18,
        duration: 0.6,
        ease: "power2.out",
        overwrite: "auto",
      });
    }
  };

  const handlePointerLeave = () => {
    [sceneRef.current, midRef.current, nearRef.current].forEach((el) => {
      if (!el) return;
      gsap.to(el, {
        x: 0,
        y: 0,
        duration: 0.7,
        ease: "power2.out",
        overwrite: "auto",
      });
    });
  };

  return (
    <section
      id="architecture"
      ref={sectionRef}
      className="relative w-full bg-[#0A0E1A] py-20 md:py-28"
    >
      <div className="mx-auto max-w-6xl px-6">
        <div className="overflow-hidden rounded-2xl border border-[#222B40] bg-[#0A0E1A]">
          <div
            onPointerMove={handlePointerMove}
            onPointerLeave={handlePointerLeave}
            className="relative aspect-[16/9] min-h-[240px] w-full overflow-hidden bg-[#0A0E1A] md:min-h-[540px]"
          >
            {/* Plane 1: z-scene (far architectural hall) */}
            <img
              ref={sceneRef}
              src="/layers/s1-scene-3840.webp"
              alt="Architectural trading hall depth backdrop"
              className="pointer-events-none absolute inset-0 h-full w-full scale-110 object-cover will-change-transform"
            />

            {/* Z-Sandwiched Monumental Display Title */}
            <div
              ref={titleRef}
              className="pointer-events-none absolute inset-x-0 top-[14%] z-10 flex flex-col items-center px-6 text-center will-change-transform"
            >
              <span className="font-display text-[clamp(2.5rem,7.5vw,6.75rem)] font-bold leading-[0.95] tracking-[-0.03em] text-[#EAF0FF]/92">
                Arc + Walrus
              </span>
            </div>

            {/* Plane 2: z-mid (grounded obsidian plinth & data fins) */}
            <img
              ref={midRef}
              src="/layers/s1-mid-3840.webp"
              alt="Grounded obsidian trading plinth midground"
              className="pointer-events-none absolute inset-0 z-20 h-full w-full scale-105 object-cover will-change-transform"
            />

            {/* Plane 3: z-near (near-lens left architectural glass fin) */}
            <img
              ref={nearRef}
              src="/layers/s1-near-3840.webp"
              alt="Foreground glass architectural frame"
              className="pointer-events-none absolute inset-0 z-30 h-full w-full scale-105 object-cover will-change-transform"
            />

            {/* Calm copy pocket anchored in the unobstructed center-lower clearing on desktop; stacked below on mobile */}
            <MotionConfig reducedMotion="user">
              <div className="hidden md:absolute md:inset-x-0 md:bottom-0 md:z-40 md:block md:bg-gradient-to-t md:from-[#0A0E1A] md:via-[#0A0E1A]/88 md:to-transparent md:p-10">
                <div className="flex flex-row items-end justify-between gap-6">
                  <div className="max-w-xl">
                    <AnimatePresence mode="wait">
                      <motion.div
                        key={beat.id}
                        initial={{ opacity: 0, y: 6 }}
                        animate={{ opacity: 1, y: 0 }}
                        exit={{ opacity: 0, y: -6 }}
                        transition={{ duration: 0.2, ease: [0.22, 1, 0.36, 1] }}
                      >
                        <h2 className="font-display text-[clamp(1.5rem,2.6vw,2.15rem)] font-bold leading-[1.15] tracking-[-0.02em] text-[#EAF0FF]">
                          {beat.headline}
                        </h2>
                        <p className="mt-3 text-[16px] leading-[1.6] text-[#9AA6C0]">
                          {beat.body}
                        </p>
                        <p className="mt-3 text-[14px] font-medium text-[#34E5C0]">
                          {beat.detail}
                        </p>
                      </motion.div>
                    </AnimatePresence>
                  </div>

                  {/* Connected segmented control (non-button wall) */}
                  <div
                    role="tablist"
                    aria-label="Architecture layers"
                    className="inline-flex shrink-0 rounded-xl border border-[#303B54] bg-[#121829]/95 p-1"
                  >
                    {BEATS.map((item, idx) => {
                      const active = idx === activeBeat;
                      return (
                        <button
                          key={item.id}
                          type="button"
                          role="tab"
                          aria-selected={active}
                          onClick={() => setActiveBeat(idx)}
                          className={`relative rounded-lg px-3.5 py-2 text-[14px] font-medium transition-colors duration-150 ${
                            active
                              ? "text-[#EAF0FF]"
                              : "text-[#9AA6C0] hover:text-[#EAF0FF]"
                          }`}
                        >
                          {active && (
                            <motion.span
                              layoutId="arch-tab-desktop"
                              transition={{
                                type: "spring",
                                stiffness: 420,
                                damping: 34,
                              }}
                              className="absolute inset-0 rounded-lg bg-[#1B2236]"
                            />
                          )}
                          <span className="relative z-10">{item.label}</span>
                        </button>
                      );
                    })}
                  </div>
                </div>
              </div>
            </MotionConfig>
          </div>

          {/* Mobile copy + segmented tab panel cleanly below the 16:9 parallax stage */}
          <MotionConfig reducedMotion="user">
            <div className="border-t border-[#222B40] bg-[#121829] p-6 md:hidden">
              <AnimatePresence mode="wait">
                <motion.div
                  key={beat.id}
                  initial={{ opacity: 0, y: 6 }}
                  animate={{ opacity: 1, y: 0 }}
                  exit={{ opacity: 0, y: -6 }}
                  transition={{ duration: 0.2, ease: [0.22, 1, 0.36, 1] }}
                >
                  <h2 className="font-display text-[1.5rem] font-bold leading-[1.15] tracking-[-0.02em] text-[#EAF0FF]">
                    {beat.headline}
                  </h2>
                  <p className="mt-3 text-[15px] leading-[1.6] text-[#9AA6C0]">
                    {beat.body}
                  </p>
                  <p className="mt-3 text-[14px] font-medium text-[#34E5C0]">
                    {beat.detail}
                  </p>
                </motion.div>
              </AnimatePresence>
              <div
                role="tablist"
                aria-label="Architecture layers"
                className="mt-5 flex flex-wrap gap-1 rounded-xl border border-[#303B54] bg-[#0A0E1A] p-1"
              >
                {BEATS.map((item, idx) => {
                  const active = idx === activeBeat;
                  return (
                    <button
                      key={item.id}
                      type="button"
                      role="tab"
                      aria-selected={active}
                      onClick={() => setActiveBeat(idx)}
                      className={`relative flex-1 rounded-lg px-3 py-2 text-[13px] font-medium transition-colors duration-150 ${
                        active
                          ? "text-[#EAF0FF]"
                          : "text-[#9AA6C0] hover:text-[#EAF0FF]"
                      }`}
                    >
                      {active && (
                        <motion.span
                          layoutId="arch-tab-mobile"
                          transition={{
                            type: "spring",
                            stiffness: 420,
                            damping: 34,
                          }}
                          className="absolute inset-0 rounded-lg bg-[#1B2236]"
                        />
                      )}
                      <span className="relative z-10">{item.label}</span>
                    </button>
                  );
                })}
              </div>
            </div>
          </MotionConfig>
        </div>
      </div>
    </section>
  );
}
