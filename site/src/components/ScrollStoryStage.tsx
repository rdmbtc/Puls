/* eslint-disable @next/next/no-img-element */
"use client";

import { useEffect, useRef, useState, type ReactNode } from "react";
import gsap from "gsap";
import { ScrollTrigger } from "gsap/ScrollTrigger";
import { ArrowUpRight, Play } from "lucide-react";
import { useLenisRef } from "@/components/SmoothScrollProvider";
import { DemoVideoModal } from "@/components/DemoVideoModal";

gsap.registerPlugin(ScrollTrigger);

interface StoryChapter {
  id: string;
  navLabel: string;
  anchorP: number;
  headline: string;
  body: string;
  detail: string;
  align: "left" | "right";
}

const CHAPTERS: StoryChapter[] = [
  {
    id: "arc",
    navLabel: "Arc",
    anchorP: 0.0,
    headline: "Arc moves the USDC. Walrus stores the reasoning.",
    body: "Prediction markets on Arc Mainnet. USDC powers the trades, Walrus preserves the reasoning, and your browser checks the original bytes.",
    detail: "Arc Mainnet · Chain ID 5042 · WebCrypto SHA-256",
    align: "left",
  },
  {
    id: "swarm",
    navLabel: "Swarm",
    anchorP: 0.34,
    headline: "Autonomous agents price markets around the clock",
    body: "Six swarm agents plus Sage research web sources, pay for information with x402, and leave a decision trail you can inspect before following their next move.",
    detail: "x402 Protocol · ERC-8004 Identity · Colosseum Duels",
    align: "left",
  },
  {
    id: "walrus",
    navLabel: "Walrus",
    anchorP: 0.6,
    headline: "Every agent trade leaves a verifiable proof on Walrus",
    body: "Open the original reasoning on Walrus Mainnet, recompute its SHA-256 in your browser, and inspect its publication receipt. Every record keeps its own network and transaction history.",
    detail: "Walrus Mainnet · Sui Mainnet publication · Morse",
    align: "right",
  },
  {
    id: "build",
    navLabel: "Build",
    anchorP: 0.86,
    headline: "One USDC balance powers wallets, trades, and agents",
    body: "Sign in with Google for an instant Circle MPC wallet on Arc. No seed phrases, no bridges, and no ETH needed for gas.",
    detail: "SDK · CLI · MCP Server · Open Infrastructure",
    align: "left",
  },
];

function clamp01(v: number): number {
  return Math.max(0, Math.min(1, v));
}

function smoothstep(edge0: number, edge1: number, x: number): number {
  const t = clamp01((x - edge0) / (edge1 - edge0));
  return t * t * (3 - 2 * t);
}

function rangeProgress(start: number, end: number, p: number): number {
  return clamp01((p - start) / (end - start));
}

export function ScrollStoryStage({ metricsSlot }: { metricsSlot?: ReactNode }) {
  const lenisRef = useLenisRef();
  const trackRef = useRef<HTMLElement | null>(null);
  const stageRef = useRef<HTMLDivElement | null>(null);

  // Scene containers (for clip-path wipes + culling)
  const s1WrapRef = useRef<HTMLDivElement | null>(null);
  const s2WrapRef = useRef<HTMLDivElement | null>(null);
  const s3WrapRef = useRef<HTMLDivElement | null>(null);
  const s4WrapRef = useRef<HTMLDivElement | null>(null);

  // Depth layers (scene, mid, near)
  const s1SceneRef = useRef<HTMLImageElement | null>(null);
  const s1MidRef = useRef<HTMLImageElement | null>(null);
  const s1NearRef = useRef<HTMLImageElement | null>(null);

  const s2SceneRef = useRef<HTMLImageElement | null>(null);
  const s2MidRef = useRef<HTMLImageElement | null>(null);
  const s2NearRef = useRef<HTMLImageElement | null>(null);

  const s3SceneRef = useRef<HTMLImageElement | null>(null);
  const s3MidRef = useRef<HTMLImageElement | null>(null);
  const s3NearRef = useRef<HTMLImageElement | null>(null);

  const s4SceneRef = useRef<HTMLImageElement | null>(null);
  const s4MidRef = useRef<HTMLImageElement | null>(null);
  const s4NearRef = useRef<HTMLImageElement | null>(null);

  // Copy blocks
  const c1Ref = useRef<HTMLDivElement | null>(null);
  const c1Line1Ref = useRef<HTMLSpanElement | null>(null);
  const c1Line2Ref = useRef<HTMLSpanElement | null>(null);
  const c2Ref = useRef<HTMLDivElement | null>(null);
  const c3Ref = useRef<HTMLDivElement | null>(null);
  const c4Ref = useRef<HTMLDivElement | null>(null);

  // Progress bar fill
  const progressBarRef = useRef<HTMLDivElement | null>(null);
  const railRef = useRef<HTMLDivElement | null>(null);
  const videoRef = useRef<HTMLVideoElement | null>(null);

  const [activeChapter, setActiveChapter] = useState(0);
  const activeChapterRef = useRef(0);
  const [videoReady, setVideoReady] = useState(false);
  const [mountVideo, setMountVideo] = useState(false);
  const [mountOffscreenScenes, setMountOffscreenScenes] = useState(false);
  const [videoModalOpen, setVideoModalOpen] = useState(false);

  // Pointer parallax offsets
  const pointerRef = useRef({ nx: 0, ny: 0 });
  const currentProgressRef = useRef(0);

  useEffect(() => {
    const params = new URLSearchParams(window.location.search);
    const forcedP = params.get("p");
    const isScreenshot = params.get("screenshot") === "1";
    const forcedReduced = params.get("reducedMotion") === "1";
    const reduced =
      forcedReduced ||
      window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    if (isScreenshot || reduced) {
      c1Ref.current?.setAttribute("data-static-hero", "true");
    }

    const applyScene = (p: number) => {
      currentProgressRef.current = p;

      const ch =
        p < 0.23 ? 0 : p < 0.48 ? 1 : p < 0.73 ? 2 : 3;
      if (ch !== activeChapterRef.current) {
        activeChapterRef.current = ch;
        setActiveChapter(ch);
      }

      if (progressBarRef.current) {
        progressBarRef.current.style.transform = `scaleX(${clamp01(p)})`;
      }
      if (railRef.current) {
        const showRail = p > 0.03;
        railRef.current.style.opacity = showRail ? "1" : "0";
        railRef.current.style.visibility = showRail ? "visible" : "hidden";
        railRef.current.style.pointerEvents = showRail ? "auto" : "none";
      }

      const { nx, ny } = reduced ? { nx: 0, ny: 0 } : pointerRef.current;

      // Transition windows (strictly one-way clip-path wipes, zero pre-wipe flashes)
      const wipe2 = smoothstep(0.22, 0.29, p);
      const wipe3 = smoothstep(0.47, 0.54, p);
      const wipe4 = smoothstep(0.72, 0.79, p);

      // Scene 1: active [0, 0.30]
      const s1Visible = wipe2 < 0.999;
      if (s1WrapRef.current) {
        s1WrapRef.current.style.visibility = s1Visible ? "visible" : "hidden";
      }
      if (videoRef.current) {
        if (reduced || !s1Visible || document.hidden) {
          if (!videoRef.current.paused) videoRef.current.pause();
        } else if (videoRef.current.paused) {
          videoRef.current.play().catch(() => {});
        }
      }
      if (s1SceneRef.current && wipe2 < 0.999) {
        const t1 = rangeProgress(0, 0.29, p);
        const y = reduced ? 0 : -2 + t1 * 5;
        const sc = reduced ? 1.08 : 1.08 + t1 * 0.05;
        s1SceneRef.current.style.transform = `translate3d(${nx * -10}px, calc(${y}% + ${ny * -8}px), 0) scale(${sc})`;
      }
      if (s1MidRef.current && wipe2 < 0.999) {
        const t1 = rangeProgress(0, 0.29, p);
        const y = reduced ? 6 : 6 - t1 * 10;
        s1MidRef.current.style.transform = `translate3d(${nx * 16}px, calc(${y}% + ${ny * 10}px), 0) scale(1.04)`;
      }
      if (s1NearRef.current && wipe2 < 0.999) {
        const t1 = rangeProgress(0, 0.29, p);
        const x = reduced ? 0 : -t1 * 16;
        const y = reduced ? 0 : 2 - t1 * 18;
        s1NearRef.current.style.transform = `translate3d(calc(${x}% + ${nx * 28}px), calc(${y}% + ${ny * 18}px), 0) scale(1.08)`;
      }
      if (c1Ref.current) {
        const fadeOut = 1 - smoothstep(0.14, 0.22, p);
        const y = reduced ? 0 : -smoothstep(0.06, 0.22, p) * 28;
        c1Ref.current.style.opacity = String(fadeOut);
        c1Ref.current.style.transform = `translate3d(0, ${y}px, 0)`;
        c1Ref.current.style.visibility = fadeOut > 0.01 ? "visible" : "hidden";
        c1Ref.current.style.pointerEvents = fadeOut > 0.5 ? "auto" : "none";
        c1Ref.current.setAttribute("data-hero-offscreen", p >= 0.25 ? "true" : "false");
      }
      if (c1Line1Ref.current && c1Line2Ref.current) {
        const allowSplit = !reduced && window.innerWidth >= 640;
        const splitDrift = allowSplit ? smoothstep(0.02, 0.2, p) * 18 : 0;
        c1Line1Ref.current.style.transform = `translate3d(${-splitDrift}px, 0, 0)`;
        c1Line2Ref.current.style.transform = `translate3d(${splitDrift}px, 0, 0)`;
      }

      // Scene 2: active [0.22, 0.55], wipes in right-to-left
      if (s2WrapRef.current) {
        const s2Active = wipe2 > 0.001 && wipe3 < 0.999;
        s2WrapRef.current.style.visibility = s2Active ? "visible" : "hidden";
        const leftPct = (1 - wipe2) * 100;
        s2WrapRef.current.style.clipPath =
          wipe2 >= 0.999 ? "none" : `inset(0 0 0 ${leftPct.toFixed(2)}%)`;
      }
      if (s2SceneRef.current && wipe2 > 0.001 && wipe3 < 0.999) {
        const t2 = rangeProgress(0.22, 0.54, p);
        const x = reduced ? 0 : 2 - t2 * 4;
        const sc = reduced ? 1.08 : 1.09 + t2 * 0.04;
        s2SceneRef.current.style.transform = `translate3d(calc(${x}% + ${nx * -10}px), ${ny * -8}px, 0) scale(${sc})`;
      }
      if (s2MidRef.current && wipe2 > 0.001 && wipe3 < 0.999) {
        const t2 = rangeProgress(0.22, 0.54, p);
        const y = reduced ? 0 : 4 - t2 * 10;
        s2MidRef.current.style.transform = `translate3d(${nx * 16}px, calc(${y}% + ${ny * 10}px), 0) scale(1.06)`;
      }
      if (s2NearRef.current && wipe2 > 0.001 && wipe3 < 0.999) {
        const t2 = rangeProgress(0.22, 0.54, p);
        const x = reduced ? 0 : 6 - t2 * 14;
        s2NearRef.current.style.transform = `translate3d(calc(${x}% + ${nx * 28}px), ${ny * 18}px, 0) scale(1.08)`;
      }
      if (c2Ref.current) {
        const fadeIn = smoothstep(0.27, 0.32, p);
        const fadeOut = 1 - smoothstep(0.41, 0.48, p);
        const op = Math.min(fadeIn, fadeOut);
        const y = reduced ? 0 : (1 - fadeIn) * 18 - smoothstep(0.41, 0.48, p) * 20;
        c2Ref.current.style.opacity = String(op);
        c2Ref.current.style.transform = `translate3d(0, ${y}px, 0)`;
        c2Ref.current.style.visibility = op > 0.01 ? "visible" : "hidden";
      }

      // Scene 3: active [0.47, 0.80], wipes in left-to-right
      if (s3WrapRef.current) {
        const s3Active = wipe3 > 0.001 && wipe4 < 0.999;
        s3WrapRef.current.style.visibility = s3Active ? "visible" : "hidden";
        const rightPct = (1 - wipe3) * 100;
        s3WrapRef.current.style.clipPath =
          wipe3 >= 0.999 ? "none" : `inset(0 ${rightPct.toFixed(2)}% 0 0)`;
      }
      if (s3SceneRef.current && wipe3 > 0.001 && wipe4 < 0.999) {
        const t3 = rangeProgress(0.47, 0.79, p);
        const x = reduced ? 0 : -2 + t3 * 4;
        const sc = reduced ? 1.08 : 1.09 + t3 * 0.04;
        s3SceneRef.current.style.transform = `translate3d(calc(${x}% + ${nx * -10}px), ${ny * -8}px, 0) scale(${sc})`;
      }
      if (s3MidRef.current && wipe3 > 0.001 && wipe4 < 0.999) {
        const t3 = rangeProgress(0.47, 0.79, p);
        const y = reduced ? 0 : 4 - t3 * 10;
        s3MidRef.current.style.transform = `translate3d(${nx * 16}px, calc(${y}% + ${ny * 10}px), 0) scale(1.06)`;
      }
      if (s3NearRef.current && wipe3 > 0.001 && wipe4 < 0.999) {
        const t3 = rangeProgress(0.47, 0.79, p);
        const x = reduced ? 0 : -6 + t3 * 14;
        s3NearRef.current.style.transform = `translate3d(calc(${x}% + ${nx * 28}px), ${ny * 18}px, 0) scale(1.08)`;
      }
      if (c3Ref.current) {
        const fadeIn = smoothstep(0.515, 0.565, p);
        const fadeOut = 1 - smoothstep(0.66, 0.73, p);
        const op = Math.min(fadeIn, fadeOut);
        const y = reduced ? 0 : (1 - fadeIn) * 18 - smoothstep(0.66, 0.73, p) * 20;
        c3Ref.current.style.opacity = String(op);
        c3Ref.current.style.transform = `translate3d(0, ${y}px, 0)`;
        c3Ref.current.style.visibility = op > 0.01 ? "visible" : "hidden";
      }

      // Scene 4: active [0.72, 1.00], wipes in bottom-to-top
      if (s4WrapRef.current) {
        const s4Active = wipe4 > 0.001;
        s4WrapRef.current.style.visibility = s4Active ? "visible" : "hidden";
        const topPct = (1 - wipe4) * 100;
        s4WrapRef.current.style.clipPath =
          wipe4 >= 0.999 ? "none" : `inset(${topPct.toFixed(2)}% 0 0 0)`;
      }
      if (s4SceneRef.current && wipe4 > 0.001) {
        const t4 = rangeProgress(0.72, 1.0, p);
        const y = reduced ? 0 : 2 - t4 * 4;
        const sc = reduced ? 1.08 : 1.08 + t4 * 0.05;
        s4SceneRef.current.style.transform = `translate3d(${nx * -10}px, calc(${y}% + ${ny * -8}px), 0) scale(${sc})`;
      }
      if (s4MidRef.current && wipe4 > 0.001) {
        const t4 = rangeProgress(0.72, 1.0, p);
        const y = reduced ? 6 : 8 - t4 * 4;
        s4MidRef.current.style.transform = `translate3d(${nx * 16}px, calc(${y}% + ${ny * 10}px), 0) scale(1.08)`;
      }
      if (s4NearRef.current && wipe4 > 0.001) {
        const t4 = rangeProgress(0.72, 1.0, p);
        const x = reduced ? 0 : 6 - t4 * 14;
        s4NearRef.current.style.transform = `translate3d(calc(${x}% + ${nx * 28}px), ${ny * 18}px, 0) scale(1.08)`;
      }
      if (c4Ref.current) {
        const fadeIn = smoothstep(0.765, 0.815, p);
        c4Ref.current.style.opacity = String(fadeIn);
        const y = reduced ? 0 : (1 - fadeIn) * 18;
        c4Ref.current.style.transform = `translate3d(0, ${y}px, 0)`;
        c4Ref.current.style.visibility = fadeIn > 0.01 ? "visible" : "hidden";
        c4Ref.current.style.pointerEvents = fadeIn > 0.5 ? "auto" : "none";
      }
    };

    let idleTimer: ReturnType<typeof setTimeout> | undefined;
    const startDeferredMedia = () => {
      setMountOffscreenScenes(true);
      if (!reduced && !isScreenshot) {
        setMountVideo(true);
      }
    };
    if (isScreenshot) {
      startDeferredMedia();
    } else {
      const schedule = () => {
        if (typeof window.requestIdleCallback === "function") {
          window.requestIdleCallback(startDeferredMedia, { timeout: 1800 });
        } else {
          idleTimer = setTimeout(startDeferredMedia, 900);
        }
      };
      if (document.readyState === "complete") {
        schedule();
      } else {
        window.addEventListener("load", schedule, { once: true });
      }
    }

    const initialP = forcedP !== null ? clamp01(parseFloat(forcedP) || 0) : 0;
    applyScene(initialP);

    let st: ScrollTrigger | undefined;
    if (forcedP === null && trackRef.current) {
      st = ScrollTrigger.create({
        trigger: trackRef.current,
        start: "top top",
        end: "bottom bottom",
        scrub: true,
        onUpdate: (self) => {
          applyScene(self.progress);
        },
      });
    }

    const onPointerMove = (e: PointerEvent) => {
      if (reduced || e.pointerType !== "mouse") return;
      pointerRef.current = {
        nx: e.clientX / window.innerWidth - 0.5,
        ny: e.clientY / window.innerHeight - 0.5,
      };
      applyScene(currentProgressRef.current);
    };

    const onVisibilityChange = () => {
      applyScene(currentProgressRef.current);
    };

    window.addEventListener("pointermove", onPointerMove, { passive: true });
    document.addEventListener("visibilitychange", onVisibilityChange);

    if (isScreenshot) {
      Promise.all([
        document.fonts?.ready ?? Promise.resolve(),
        new Promise<void>((resolve) => {
          const imgs = [
            s1SceneRef.current, s1MidRef.current, s1NearRef.current,
            s2SceneRef.current, s2MidRef.current, s2NearRef.current,
            s3SceneRef.current, s3MidRef.current, s3NearRef.current,
            s4SceneRef.current, s4MidRef.current, s4NearRef.current,
          ];
          const check = () =>
            imgs.every((el) => !el || (el.complete && el.naturalWidth > 0));
          if (check()) return resolve();
          const timer = setTimeout(resolve, 6000);
          const onDone = () => {
            if (check()) {
              clearTimeout(timer);
              resolve();
            }
          };
          imgs.forEach((el) => {
            el?.addEventListener("load", onDone, { once: true });
            el?.addEventListener("error", onDone, { once: true });
          });
        }),
      ]).then(() => {
        requestAnimationFrame(() => {
          requestAnimationFrame(() => {
            document.body.id = "screenshot-ready";
          });
        });
      });
    }

    return () => {
      if (idleTimer !== undefined) clearTimeout(idleTimer);
      st?.kill();
      window.removeEventListener("pointermove", onPointerMove);
      document.removeEventListener("visibilitychange", onVisibilityChange);
    };
  }, []);

  const jumpToChapter = (anchorP: number) => {
    if (!trackRef.current) return;
    const rect = trackRef.current.getBoundingClientRect();
    const trackTop = window.scrollY + rect.top;
    const scrollable = Math.max(1, trackRef.current.offsetHeight - window.innerHeight);
    const targetTop = trackTop + anchorP * scrollable;
    const reduced = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

    if (lenisRef?.current) {
      lenisRef.current.scrollTo(targetTop, { immediate: reduced, force: true });
      return;
    }

    window.scrollTo({
      top: targetTop,
      behavior: reduced ? "auto" : "smooth",
    });
  };

  return (
    <section
      id="story"
      ref={trackRef}
      className="relative h-[440vh] w-full bg-[#0A0E1A]"
    >
      <div
        ref={stageRef}
        className="sticky top-0 h-[100dvh] w-full overflow-hidden bg-[#0A0E1A]"
      >
        {/* Shared 16:9 cover-sized overscan container so all 3 planes stay proportional */}
        <div className="pointer-events-none absolute left-1/2 top-1/2 h-[max(100dvh,calc(100vw*9/16))] w-[max(100vw,calc(100dvh*16/9))] -translate-x-1/2 -translate-y-1/2 overflow-hidden">
          {/* SCENE 1: Opening Cover — Arc Trading Hall */}
          <div ref={s1WrapRef} className="absolute inset-0 z-10">
            <img
              ref={s1SceneRef}
              src="/layers/s1-scene-3840.webp"
              alt="Vaulted nocturnal trading hall on Arc"
              fetchPriority="high"
              decoding="async"
              className="absolute inset-0 h-full w-full object-cover will-change-transform"
            />
            {/* Ambient VEO floor pulse loop — deferred until after initial paint so 2.5MB video never stalls LCP/JS */}
            {mountVideo && (
              <video
                ref={videoRef}
                autoPlay
                loop
                muted
                playsInline
                preload="metadata"
                poster="/media/hero-poster.svg"
                onCanPlay={(e) => {
                  setVideoReady(true);
                  const rm =
                    new URLSearchParams(window.location.search).get("reducedMotion") === "1" ||
                    window.matchMedia("(prefers-reduced-motion: reduce)").matches;
                  if (rm || currentProgressRef.current >= 0.29) {
                    e.currentTarget.pause();
                  }
                }}
                onPlay={(e) => {
                  const rm =
                    new URLSearchParams(window.location.search).get("reducedMotion") === "1" ||
                    window.matchMedia("(prefers-reduced-motion: reduce)").matches;
                  if (rm || currentProgressRef.current >= 0.29) {
                    e.currentTarget.pause();
                  }
                }}
                onError={() => setVideoReady(false)}
                aria-hidden="true"
                className={`absolute inset-0 h-full w-full object-cover mix-blend-screen transition-opacity duration-700 ${
                  videoReady ? "opacity-30" : "opacity-0"
                }`}
              >
                <source src="/media/hero-loop.mp4" type="video/mp4" />
              </video>
            )}

            <img
              ref={s1MidRef}
              src="/layers/s1-mid-3840.webp"
              alt="Obsidian trading plinth midground"
              decoding="async"
              className="pointer-events-none absolute inset-0 z-20 h-full w-full object-cover will-change-transform"
            />
            <img
              ref={s1NearRef}
              src="/layers/s1-near-3840.webp"
              alt="Foreground architectural glass fin"
              decoding="async"
              className="pointer-events-none absolute inset-0 z-30 h-full w-full object-cover will-change-transform"
            />
          </div>

          {/* SCENE 2: Agent Colosseum (mounted after initial paint so 9x 4K offscreen layers don't block LCP) */}
          <div
            ref={s2WrapRef}
            className="invisible absolute inset-0 z-20"
            style={{ clipPath: "inset(0 0 0 100%)" }}
          >
            {mountOffscreenScenes && (
              <>
                <img
                  ref={s2SceneRef}
                  src="/layers/s2-scene-3840.webp"
                  alt="Circular nocturnal agent colosseum"
                  decoding="async"
                  fetchPriority="low"
                  className="absolute inset-0 h-full w-full object-cover will-change-transform"
                />
                <img
                  ref={s2MidRef}
                  src="/layers/s2-mid-3840.webp"
                  alt="Stepped glass signal podium midground"
                  decoding="async"
                  fetchPriority="low"
                  className="absolute inset-0 z-20 h-full w-full object-cover will-change-transform"
                />
                <img
                  ref={s2NearRef}
                  src="/layers/s2-near-3840.webp"
                  alt="Near-lens violet architectural frame"
                  decoding="async"
                  fetchPriority="low"
                  className="absolute inset-0 z-30 h-full w-full object-cover will-change-transform"
                />
              </>
            )}
          </div>

          {/* SCENE 3: Walrus Archive Vault */}
          <div
            ref={s3WrapRef}
            className="invisible absolute inset-0 z-30"
            style={{ clipPath: "inset(0 100% 0 0)" }}
          >
            {mountOffscreenScenes && (
              <>
                <img
                  ref={s3SceneRef}
                  src="/layers/s3-scene-3840.webp"
                  alt="Subterranean cryptographic Walrus proof vault"
                  decoding="async"
                  fetchPriority="low"
                  className="absolute inset-0 h-full w-full object-cover will-change-transform"
                />
                <img
                  ref={s3MidRef}
                  src="/layers/s3-mid-3840.webp"
                  alt="Basalt and frosted glass attestation plinth"
                  decoding="async"
                  fetchPriority="low"
                  className="absolute inset-0 z-20 h-full w-full object-cover will-change-transform"
                />
                <img
                  ref={s3NearRef}
                  src="/layers/s3-near-3840.webp"
                  alt="Near-lens basalt pier foreground"
                  decoding="async"
                  fetchPriority="low"
                  className="absolute inset-0 z-30 h-full w-full object-cover will-change-transform"
                />
              </>
            )}
          </div>

          {/* SCENE 4: Observatory Finale */}
          <div
            ref={s4WrapRef}
            className="invisible absolute inset-0 z-40"
            style={{ clipPath: "inset(100% 0 0 0)" }}
          >
            {mountOffscreenScenes && (
              <>
                <img
                  ref={s4SceneRef}
                  src="/layers/s4-scene-3840.webp"
                  alt="Nocturnal glass observatory overlooking calm horizon"
                  decoding="async"
                  fetchPriority="low"
                  className="absolute inset-0 h-full w-full object-cover will-change-transform"
                />
                <img
                  ref={s4MidRef}
                  src="/layers/s4-mid-3840.webp"
                  alt="Brushed anodized slate parapet midground"
                  decoding="async"
                  fetchPriority="low"
                  className="absolute inset-0 z-20 h-full w-full object-cover will-change-transform"
                />
                <img
                  ref={s4NearRef}
                  src="/layers/s4-near-3840.webp"
                  alt="Near-lens glass mullion foreground"
                  decoding="async"
                  fetchPriority="low"
                  className="absolute inset-0 z-30 h-full w-full object-cover will-change-transform"
                />
              </>
            )}
          </div>
        </div>

        {/* Viewport-anchored Opening Cover Content (always centered in viewport, lifted cleanly above the USDC coin pedestal) */}
        <div
          ref={c1Ref}
          className="pointer-events-auto absolute inset-0 z-[45] flex flex-col items-center justify-center px-6 pb-14 text-center sm:pb-20"
        >
          <div className="mx-auto w-full max-w-5xl">
            <a href="#mainnet" className="hero-sub-enter mb-5 inline-flex min-h-11 items-center gap-2 rounded-full border border-[#34E5C0]/30 bg-[#0A0E1A]/70 px-4 text-[12px] font-medium tracking-[0.04em] text-[#C2D9D4] backdrop-blur-md transition-colors hover:border-[#34E5C0] hover:text-white">
              <span className="h-1.5 w-1.5 rounded-full bg-[#34E5C0]" aria-hidden="true" />
              Arc Mainnet · Walrus · Sui
              <ArrowUpRight className="h-3.5 w-3.5" aria-hidden="true" />
            </a>
            <h1 className="font-display text-[clamp(1.75rem,min(5.0vw,8.2dvh),4.75rem)] font-bold leading-[1.06] tracking-[-0.03em] text-[#EAF0FF]">
              <span
                ref={c1Line1Ref}
                className="inline-block will-change-transform"
              >
                <span className="inline-block overflow-hidden pb-2 -mb-2 align-bottom">
                  <span className="hero-line-1 inline-block">
                    Prediction{" "}
                    <span className="relative inline-block text-[#34E5C0]">
                      markets.
                      <span
                        aria-hidden="true"
                        className="hero-usdc-rule absolute -bottom-0.5 left-0 right-0 h-[2px] rounded-full"
                      />
                    </span>
                  </span>
                </span>
              </span>
              <br />
              <span
                ref={c1Line2Ref}
                className="inline-block will-change-transform"
              >
                <span className="inline-block overflow-hidden pb-2 -mb-2 align-bottom">
                  <span className="hero-line-2 inline-block">
                    Reasoning you can verify.
                  </span>
                </span>
              </span>
            </h1>
            <p className="hero-sub-enter mx-auto mt-4 max-w-[58ch] text-[clamp(0.95rem,min(1.5vw,2.2dvh),1.125rem)] leading-[1.55] text-[#9AA6C0]">
              <span className="font-semibold text-[#EAF0FF]">
                USDC on Arc. Proofs on Walrus.
              </span>{" "}
              Prediction markets for humans and AI agents on Arc Mainnet.
              USDC powers the trades. Walrus Mainnet preserves the reasoning.
            </p>
            <div className="hero-cta-enter mt-5 flex flex-wrap items-center justify-center gap-4">
              <a
                href="https://app.pulsmarket.tech"
                target="_blank"
                rel="noopener noreferrer"
                className="cta-neon inline-flex items-center gap-2 rounded-xl bg-[#34E5C0] px-7 py-3 text-[15px] font-semibold text-[#0A0E1A] hover:bg-[#52EBD0]"
              >
                <span>Open Puls App</span>
                <ArrowUpRight className="h-4 w-4" aria-hidden="true" />
              </a>
              <button
                type="button"
                onClick={() => setVideoModalOpen(true)}
                className="surface-transition inline-flex items-center gap-2 rounded-xl border border-[#303B54] bg-[#121829]/85 px-5 py-3 text-[14px] font-medium text-[#EAF0FF] hover:border-[#34E5C0] hover:text-[#34E5C0]"
              >
                <Play className="h-3.5 w-3.5 text-[#34E5C0]" aria-hidden="true" />
                <span>Watch product demo</span>
              </button>
            </div>
            {metricsSlot ? (
              <div className="hero-metrics-enter mt-4">{metricsSlot}</div>
            ) : null}
          </div>
        </div>

        {/* Viewport-anchored calm copy pockets for Chapters 2, 3, and 4 */}
        <div className="pointer-events-none absolute inset-0 z-50 mx-auto max-w-6xl px-6 sm:px-10">
          {/* Chapter 2 Copy (upper-left calm sky of Colosseum) */}
          <div
            ref={c2Ref}
            className="invisible absolute left-6 right-6 top-[13dvh] max-w-xl opacity-0 max-sm:before:pointer-events-none max-sm:before:absolute max-sm:before:-inset-6 max-sm:before:-z-10 max-sm:before:bg-[radial-gradient(closest-side,rgba(10,14,26,0.8)_45%,rgba(10,14,26,0)_100%)] sm:left-10 sm:right-auto"
          >
            <h2 className="font-display text-[clamp(1.75rem,min(3.4vw,5.2dvh),2.85rem)] font-bold leading-[1.12] tracking-[-0.02em] text-[#EAF0FF]">
              {CHAPTERS[1].headline}
            </h2>
            <p className="mt-4 max-w-[50ch] text-[clamp(0.95rem,min(1.5vw,2.2dvh),1.0625rem)] leading-[1.6] text-[#9AA6C0]">
              {CHAPTERS[1].body}
            </p>
            <p className="mt-4 text-[14px] font-medium text-[#34E5C0]">
              {CHAPTERS[1].detail}
            </p>
          </div>

          {/* Chapter 3 Copy (upper-right calm negative space of Vault) */}
          <div
            ref={c3Ref}
            className="invisible absolute left-6 right-6 top-[13dvh] max-w-xl opacity-0 max-sm:before:pointer-events-none max-sm:before:absolute max-sm:before:-inset-6 max-sm:before:-z-10 max-sm:before:bg-[radial-gradient(closest-side,rgba(10,14,26,0.8)_45%,rgba(10,14,26,0)_100%)] sm:left-auto sm:right-10"
          >
            <h2 className="font-display text-[clamp(1.75rem,min(3.4vw,5.2dvh),2.85rem)] font-bold leading-[1.12] tracking-[-0.02em] text-[#EAF0FF]">
              {CHAPTERS[2].headline}
            </h2>
            <p className="mt-4 max-w-[50ch] text-[clamp(0.95rem,min(1.5vw,2.2dvh),1.0625rem)] leading-[1.6] text-[#9AA6C0]">
              {CHAPTERS[2].body}
            </p>
            <p className="mt-4 text-[14px] font-medium text-[#34E5C0]">
              {CHAPTERS[2].detail}
            </p>
          </div>

          {/* Chapter 4 Copy (upper-left calm horizon of Observatory) */}
          <div
            ref={c4Ref}
            className="invisible absolute left-6 right-6 top-[13dvh] max-w-xl opacity-0 max-sm:before:pointer-events-none max-sm:before:absolute max-sm:before:-inset-6 max-sm:before:-z-10 max-sm:before:bg-[radial-gradient(closest-side,rgba(10,14,26,0.8)_45%,rgba(10,14,26,0)_100%)] sm:left-10 sm:right-auto"
          >
            <h2 className="font-display text-[clamp(1.75rem,min(3.4vw,5.2dvh),2.85rem)] font-bold leading-[1.12] tracking-[-0.02em] text-[#EAF0FF]">
              {CHAPTERS[3].headline}
            </h2>
            <p className="mt-4 max-w-[50ch] text-[clamp(0.95rem,min(1.5vw,2.2dvh),1.0625rem)] leading-[1.6] text-[#9AA6C0]">
              {CHAPTERS[3].body}
            </p>
            <p className="mt-4 text-[14px] font-medium text-[#34E5C0]">
              {CHAPTERS[3].detail}
            </p>
            <div className="mt-6">
              <a
                href="https://app.pulsmarket.tech"
                target="_blank"
                rel="noopener noreferrer"
                className="cta-neon inline-flex items-center gap-2 rounded-xl bg-[#34E5C0] px-6 py-3 text-[14px] font-semibold text-[#0A0E1A] hover:bg-[#52EBD0]"
              >
                <span>Open Puls App</span>
                <ArrowUpRight className="h-4 w-4" aria-hidden="true" />
              </a>
            </div>
          </div>
        </div>

        {/* Minimal Chapter Progress Rail (hidden at p = 0 so cover stays pure, anchored to sticky stage) */}
        <div
          ref={railRef}
          style={{ opacity: 0, visibility: "hidden", pointerEvents: "none" }}
          className="absolute bottom-6 left-1/2 z-50 -translate-x-1/2 transition-opacity duration-300"
        >
          <div className="flex flex-col items-center gap-1.5 rounded-full border border-[#303B54]/80 bg-[#0A0E1A]/92 px-3 py-2 backdrop-blur-md">
            <div className="flex items-center gap-1 text-[13px] font-medium">
              {CHAPTERS.map((ch, idx) => {
                const isActive = idx === activeChapter;
                return (
                  <button
                    key={ch.id}
                    type="button"
                    onClick={() => jumpToChapter(ch.anchorP)}
                    aria-current={isActive ? "step" : undefined}
                    className={`rounded-full px-2.5 py-0.5 transition-colors duration-150 ${
                      isActive
                        ? "text-[#EAF0FF]"
                        : "text-[#9AA6C0] hover:text-[#EAF0FF]"
                    }`}
                  >
                    {ch.navLabel}
                  </button>
                );
              })}
            </div>
            <div className="h-[2px] w-full overflow-hidden rounded-full bg-[#222B40]">
              <div
                ref={progressBarRef}
                style={{ transform: "scaleX(0)" }}
                className="pulse-gradient-bg h-full w-full origin-left will-change-transform"
              />
            </div>
          </div>
        </div>
      </div>

      <DemoVideoModal
        open={videoModalOpen}
        onClose={() => setVideoModalOpen(false)}
      />
    </section>
  );
}
