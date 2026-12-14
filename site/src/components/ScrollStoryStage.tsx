/* eslint-disable @next/next/no-img-element */
"use client";

import { useEffect, useRef, useState, useSyncExternalStore, type ReactNode } from "react";
import gsap from "gsap";
import { ScrollTrigger } from "gsap/ScrollTrigger";
import { ArrowDown, ArrowRight, ArrowUpRight, Pause, Play } from "lucide-react";
import { useLenisRef } from "@/components/SmoothScrollProvider";
import { DemoVideoModal } from "@/components/DemoVideoModal";
import styles from "./ScrollStoryStage.module.css";

gsap.registerPlugin(ScrollTrigger);

const CHAPTERS = [
  { id: "arc", label: "Arc", start: 0, anchor: 0, from: "right" },
  { id: "pari", label: "Pari", start: 0.22, anchor: 0.35, from: "right" },
  { id: "walrus", label: "Walrus", start: 0.47, anchor: 0.60, from: "left" },
  { id: "build", label: "Build", start: 0.72, anchor: 0.86, from: "bottom" },
] as const;

const TRANSITION = 0.085;
const MOTION_QUERY = "(scripting: enabled) and (prefers-reduced-motion: no-preference) and (min-height: 560px)";
const APP_URL = "https://app.pulsmarket.tech/?network=mainnet";

function subscribeMotion(onChange: () => void) {
  const query = window.matchMedia(MOTION_QUERY);
  query.addEventListener("change", onChange);
  return () => query.removeEventListener("change", onChange);
}

function getStaticStory() {
  return !window.matchMedia(MOTION_QUERY).matches ||
    new URLSearchParams(window.location.search).get("reducedMotion") === "1";
}

function clamp(value: number) {
  return Math.max(0, Math.min(1, value));
}

function smooth(value: number) {
  const t = clamp(value);
  return t * t * (3 - 2 * t);
}

export function ScrollStoryStage({ metricsSlot, receiptSlot }: {
  metricsSlot: ReactNode;
  receiptSlot: ReactNode;
}) {
  const staticStory = useSyncExternalStore(subscribeMotion, getStaticStory, () => false);
  const lenisRef = useLenisRef();
  const trackRef = useRef<HTMLElement>(null);
  const stageRef = useRef<HTMLDivElement>(null);
  const railFillRef = useRef<HTMLDivElement>(null);
  const videoRef = useRef<HTMLVideoElement>(null);

  const [activeChapter, setActiveChapter] = useState(0);
  const [mountAmbient, setMountAmbient] = useState(false);
  const [coverVisible, setCoverVisible] = useState(true);
  const [ambientPaused, setAmbientPaused] = useState(false);
  const [demoOpen, setDemoOpen] = useState(false);

  useEffect(() => {
    const track = trackRef.current;
    const stage = stageRef.current;
    if (!track || !stage || getStaticStory()) return;

    const panels = Array.from(stage.querySelectorAll<HTMLElement>("[data-story-chapter]"));
    const copy = Array.from(stage.querySelectorAll<HTMLElement>("[data-story-copy]"));
    const params = new URLSearchParams(window.location.search);
    const forced = params.get("p");
    const preview = params.get("screenshot") === "1" || forced !== null;
    let progress = forced === null ? 0 : clamp(Number(forced) || 0);
    let frame = 0;
    let currentChapter = -1;
    let showingCover: boolean | undefined;
    let disposed = false;
    let cancelAmbient = () => {};
    const ready = panels.map((_, index) => index === 0);

    function paint() {
      frame = 0;
      const desired = CHAPTERS.findLastIndex((chapter) => chapter.start <= progress);
      const entry = desired === 0 ? 1 : smooth((progress - CHAPTERS[desired].start) / TRANSITION);
      const scene = ready.findLastIndex((loaded, index) => loaded && index <= desired);
      // Keep the last available backdrop in place while links and copy follow the scroll.
      const artEntry = scene === desired ? entry : 1;
      const previousScene = artEntry < 1 ? ready.findLastIndex((loaded, index) => loaded && index < scene) : -1;
      const visibleCopy = entry < 0.5 ? desired - 1 : desired;
      // Switch the text at the midpoint even if scrolling stops during a wipe.
      const copyOpacity = 0.62 + 0.38 * smooth(Math.abs(2 * entry - 1));

      panels.forEach((panel, index) => {
        const visible = (index === scene && artEntry > 0) || index === previousScene;
        const showCopy = visibleCopy === index;
        panel.toggleAttribute("data-visible-art", visible);
        panel.toggleAttribute("data-entering", index === scene && artEntry < 1);
        panel.toggleAttribute("data-visible-copy", showCopy);
        copy[index].inert = !showCopy;

        if (visible) {
          const next = CHAPTERS[index + 1];
          const end = next ? next.start + TRANSITION : 1;
          const travel = clamp((progress - CHAPTERS[index].start) / (end - CHAPTERS[index].start));
          panel.style.setProperty("--travel", String(travel));
          panel.style.setProperty("--reveal", index === scene ? String(artEntry) : "1");
        }
        if (showCopy) {
          panel.style.setProperty("--copy-opacity", String(copyOpacity));
        }
      });

      if (railFillRef.current) railFillRef.current.style.transform = `scaleX(${progress})`;
      if (visibleCopy !== currentChapter) {
        currentChapter = visibleCopy;
        setActiveChapter(visibleCopy);
      }
      const withinCover = scene === 0 || previousScene === 0;
      if (withinCover !== showingCover) {
        showingCover = withinCover;
        setCoverVisible(withinCover);
      }
    }

    function schedulePaint() {
      if (!frame) frame = requestAnimationFrame(paint);
    }

    const decoded = panels.map(async (panel, index) => {
      const [backdrop, ...foreground] = panel.querySelectorAll<HTMLImageElement>("[data-story-art] img");
      const layers = Promise.allSettled(foreground.map((image) => image.decode()));
      // The backdrop can fill the screen even while the transparent planes load.
      try {
        await backdrop.decode();
        if (disposed) return;
        ready[index] = true;
        schedulePaint();
      } catch {
        // Leave the previous scene visible if this backdrop failed.
      }
      await layers;
    });

    if (preview) {
      track.setAttribute("data-static-hero", "true");
      void Promise.all([...decoded, document.fonts.ready]).then(() => {
        if (disposed) return;
        cancelAnimationFrame(frame);
        paint();
        document.body.id = "screenshot-ready";
      });
    } else {
      void decoded[0].then(() => {
        if (disposed) return;
        const showAmbient = () => setMountAmbient(true);
        if (typeof window.requestIdleCallback === "function") {
          const idle = window.requestIdleCallback(showAmbient, { timeout: 1400 });
          cancelAmbient = () => window.cancelIdleCallback(idle);
        } else {
          const idle = window.setTimeout(showAmbient, 450);
          cancelAmbient = () => window.clearTimeout(idle);
        }
      });
    }

    const update = (self: ScrollTrigger) => {
      progress = self.progress;
      schedulePaint();
    };
    const trigger = forced === null ? ScrollTrigger.create({
      trigger: track,
      start: "top top",
      end: () => `+=${track.offsetHeight - stage.offsetHeight}`,
      onUpdate: update,
      onRefresh: update,
    }) : null;
    if (trigger) progress = trigger.progress;
    cancelAnimationFrame(frame);
    paint();
    track.setAttribute("data-frame", "");

    const movePointer = (event: PointerEvent) => {
      if (event.pointerType !== "mouse" || preview) return;
      stage.style.setProperty("--cursor-x", String(event.clientX / stage.clientWidth - 0.5));
      stage.style.setProperty("--cursor-y", String(event.clientY / stage.clientHeight - 0.5));
    };
    const resetPointer = () => {
      stage.style.removeProperty("--cursor-x");
      stage.style.removeProperty("--cursor-y");
    };
    stage.addEventListener("pointermove", movePointer, { passive: true });
    stage.addEventListener("pointerleave", resetPointer);

    return () => {
      disposed = true;
      cancelAmbient();
      cancelAnimationFrame(frame);
      trigger?.kill();
      stage.removeEventListener("pointermove", movePointer);
      stage.removeEventListener("pointerleave", resetPointer);
      resetPointer();
      track.removeAttribute("data-frame");
      track.removeAttribute("data-static-hero");
      if (document.body.id === "screenshot-ready") document.body.removeAttribute("id");
      panels.forEach((panel, index) => {
        panel.removeAttribute("style");
        panel.removeAttribute("data-visible-art");
        panel.removeAttribute("data-entering");
        panel.removeAttribute("data-visible-copy");
        copy[index].inert = false;
      });
    };
  }, [staticStory]);

  useEffect(() => {
    const video = videoRef.current;
    const stage = stageRef.current;
    if (!video || !stage || staticStory || !coverVisible || demoOpen || ambientPaused) return;

    let inView = false;
    const syncPlayback = () => {
      if (inView && !document.hidden) {
        void video.play().catch((error: DOMException) => {
          if (error.name === "NotAllowedError") setAmbientPaused(true);
        });
      } else {
        video.pause();
      }
    };
    const observer = new IntersectionObserver(([entry]) => {
      inView = entry.isIntersecting;
      syncPlayback();
    });
    observer.observe(stage);
    document.addEventListener("visibilitychange", syncPlayback);
    return () => {
      observer.disconnect();
      document.removeEventListener("visibilitychange", syncPlayback);
      video.pause();
    };
  }, [staticStory, mountAmbient, coverVisible, demoOpen, ambientPaused]);

  function jumpToChapter(index: number) {
    const track = trackRef.current;
    const stage = stageRef.current;
    if (!track || !stage) return;
    const top = track.getBoundingClientRect().top + window.scrollY;
    const destination = top + CHAPTERS[index].anchor * (track.offsetHeight - stage.offsetHeight);
    if (lenisRef?.current) {
      lenisRef.current.scrollTo(destination, { force: true });
    } else {
      window.scrollTo({ top: destination, behavior: "smooth" });
    }
  }

  const text = [
    <>
      <a href="#mainnet" className={`hero-sub-enter ${styles.networkLink}`}>
        <span aria-hidden="true" />Arc Mainnet · Pari markets <ArrowUpRight size={14} aria-hidden="true" />
      </a>
      <h1 id="story-title" className={`font-display ${styles.heroTitle}`}>
        <span><span className="hero-line-1">Prediction markets.</span></span>{" "}
        <span><span className="hero-line-2">Reasoning you can verify.</span></span>
      </h1>
      <p className={`hero-sub-enter ${styles.intro}`}>
        Trade Pari markets with USDC on Arc Mainnet. Read the reasoning and verify each receipt against its Walrus Mainnet record.
      </p>
      <div className={`hero-cta-enter ${styles.actions}`}>
        <a id="hero-open-app" href={APP_URL} target="_blank" rel="noopener noreferrer" className={`cta-neon ${styles.primary}`}>
          Open Puls App <ArrowUpRight size={17} aria-hidden="true" />
        </a>
        <button type="button" onClick={() => setDemoOpen(true)} className={`surface-transition ${styles.secondary}`}>
          <Play size={15} aria-hidden="true" /> Watch product demo
        </button>
      </div>
      <div className={`hero-metrics-enter ${styles.metrics}`}>{metricsSlot}</div>
    </>,
    <>
      <p className={styles.chapterLabel}>Arc Mainnet · Pari markets</p>
      <h2 className="font-display">Two sides share one pool.</h2>
      <p className={styles.chapterBody}>
        Stake USDC on YES or NO. When the market resolves, each winning stake earns a proportional share of the pool.
      </p>
      <a href="#deployment" className={styles.chapterLink}>Inspect the Pari factory <ArrowRight size={16} aria-hidden="true" /></a>
    </>,
    <>
      <p className={styles.chapterLabel}>Walrus Proof Vault</p>
      <h2 className="font-display">Check the proof yourself.</h2>
      <p className={styles.chapterBody}>
        Retrieve the original reasoning from Walrus Mainnet and recompute its SHA-256 in your browser.
      </p>
      <div className={styles.receipt}>{receiptSlot}</div>
    </>,
    <>
      <p className={styles.chapterLabel}>Built on Arc</p>
      <h2 className="font-display">One USDC balance for trades and gas.</h2>
      <p className={styles.chapterBody}>
        Sign in with Google to create a Circle MPC wallet, or connect to Puls through the SDK, CLI, or MCP server.
      </p>
      <div className={styles.actions}>
        <a href={APP_URL} target="_blank" rel="noopener noreferrer" className={`cta-neon ${styles.primary}`}>
          Open Puls App <ArrowUpRight size={17} aria-hidden="true" />
        </a>
        <a href="#developers" className={styles.chapterLink}>Explore developer tools <ArrowRight size={16} aria-hidden="true" /></a>
      </div>
    </>,
  ];

  return (
    <section
      id="story"
      ref={trackRef}
      aria-labelledby="story-title"
      data-static={staticStory || undefined}
      data-static-hero={staticStory || undefined}
      className={styles.track}
    >
      <div ref={stageRef} className={styles.stage}>
        {CHAPTERS.map((chapter, index) => (
          <div key={chapter.id} data-story-chapter={chapter.id} data-wipe-from={chapter.from} className={styles.chapter}>
            <div data-story-art className={styles.scenery} aria-hidden="true">
              <div className={styles.camera}>
                <div className={styles.backdrop}>
                  <img src={`/layers/s${index + 1}-scene-3840.webp`} alt="" fetchPriority={index === 0 ? "high" : "low"} decoding="async" />
                  {index === 0 && mountAmbient && !staticStory && (
                    <video
                      ref={videoRef}
                      src="/media/hero-loop.mp4"
                      className={styles.ambient}
                      width={1920}
                      height={1080}
                      muted
                      loop
                      playsInline
                      preload="none"
                      onPlaying={(event) => event.currentTarget.setAttribute("data-ready", "")}
                      onError={(event) => event.currentTarget.removeAttribute("data-ready")}
                    />
                  )}
                </div>
                <img className={styles.mid} src={`/layers/s${index + 1}-mid-3840.webp`} alt="" fetchPriority={index === 0 ? "auto" : "low"} decoding="async" />
                <img className={styles.near} src={`/layers/s${index + 1}-near-3840.webp`} alt="" fetchPriority={index === 0 ? "auto" : "low"} decoding="async" />
              </div>
              <div className={styles.grade} />
            </div>
            <div data-story-copy className={styles.copy}>
              <div className={styles.copyInner}>{text[index]}</div>
            </div>
          </div>
        ))}

        <nav aria-label="Story chapters" className={styles.rail}>
          <div className={styles.railButtons}>
            {CHAPTERS.map((chapter, index) => (
              <button key={chapter.id} type="button" aria-current={index === activeChapter ? "step" : undefined} onClick={() => jumpToChapter(index)}>
                {chapter.label}
              </button>
            ))}
            {activeChapter < CHAPTERS.length - 1 ? (
              <button type="button" className={styles.next} aria-label={`Next chapter: ${CHAPTERS[activeChapter + 1].label}`} onClick={() => jumpToChapter(activeChapter + 1)}>
                <ArrowDown size={17} aria-hidden="true" />
              </button>
            ) : (
              <a className={styles.next} href="#mainnet" aria-label="Continue to the Proof Lab">
                <ArrowDown size={17} aria-hidden="true" />
              </a>
            )}
          </div>
          <div className={styles.railTrack} aria-hidden="true"><div ref={railFillRef} /></div>
        </nav>
        {mountAmbient && !staticStory && activeChapter === 0 && (
          <button
            type="button"
            aria-label={ambientPaused ? "Play background video" : "Pause background video"}
            className={styles.playback}
            onClick={() => setAmbientPaused((paused) => !paused)}
          >
            {ambientPaused ? <Play size={16} aria-hidden="true" /> : <Pause size={16} aria-hidden="true" />}
          </button>
        )}
      </div>
      <DemoVideoModal open={demoOpen} onClose={() => setDemoOpen(false)} />
    </section>
  );
}
