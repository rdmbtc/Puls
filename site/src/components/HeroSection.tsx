"use client";

import { useEffect, useRef, useState, type ReactNode } from "react";
import { MotionConfig, motion } from "motion/react";
import { ArrowUpRight, Play } from "lucide-react";

export function HeroSection({ metricsSlot }: { metricsSlot?: ReactNode }) {
  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  const [videoReady, setVideoReady] = useState(false);

  useEffect(() => {
    const canvas = canvasRef.current;
    if (!canvas) return;
    const ctx = canvas.getContext("2d");
    if (!ctx) return;

    const reduced = window.matchMedia(
      "(prefers-reduced-motion: reduce)"
    ).matches;

    let rafId = 0;
    let width = 0;
    let height = 0;

    const resize = () => {
      const dpr = Math.min(window.devicePixelRatio || 1, 2);
      width = window.innerWidth;
      height = window.innerHeight;
      canvas.width = Math.floor(width * dpr);
      canvas.height = Math.floor(height * dpr);
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    };

    resize();
    window.addEventListener("resize", resize);

    const drawFrame = (t: number) => {
      ctx.clearRect(0, 0, width, height);

      // Calm deep navy base with subtle lower-horizon mint and pink atmospheric pools
      const mintGlow = ctx.createRadialGradient(
        width * 0.28,
        height * 0.78,
        10,
        width * 0.28,
        height * 0.78,
        width * 0.45
      );
      mintGlow.addColorStop(0, "rgba(52, 229, 192, 0.14)");
      mintGlow.addColorStop(1, "rgba(10, 14, 26, 0)");
      ctx.fillStyle = mintGlow;
      ctx.fillRect(0, 0, width, height);

      const pinkGlow = ctx.createRadialGradient(
        width * 0.74,
        height * 0.74,
        10,
        width * 0.74,
        height * 0.74,
        width * 0.42
      );
      pinkGlow.addColorStop(0, "rgba(246, 95, 169, 0.13)");
      pinkGlow.addColorStop(1, "rgba(10, 14, 26, 0)");
      ctx.fillStyle = pinkGlow;
      ctx.fillRect(0, 0, width, height);

      // Subtle horizon pulse ribbon along the lower third
      const baseY = height * 0.78;
      const grad = ctx.createLinearGradient(0, baseY, width, baseY);
      grad.addColorStop(0, "rgba(52, 229, 192, 0)");
      grad.addColorStop(0.25, "rgba(52, 229, 192, 0.55)");
      grad.addColorStop(0.75, "rgba(246, 95, 169, 0.55)");
      grad.addColorStop(1, "rgba(246, 95, 169, 0)");

      ctx.beginPath();
      const step = 12;
      for (let x = 0; x <= width; x += step) {
        const norm = x / width;
        const envelope = Math.sin(norm * Math.PI);
        const wave =
          Math.sin(norm * 8 - t * 0.0012) * 14 * envelope +
          Math.cos(norm * 15 + t * 0.0008) * 6 * envelope;
        const y = baseY + wave;
        if (x === 0) ctx.moveTo(x, y);
        else ctx.lineTo(x, y);
      }
      ctx.strokeStyle = grad;
      ctx.lineWidth = 1.75;
      ctx.stroke();

      if (!reduced) {
        rafId = requestAnimationFrame(drawFrame);
      }
    };

    drawFrame(0);

    return () => {
      cancelAnimationFrame(rafId);
      window.removeEventListener("resize", resize);
    };
  }, []);

  return (
    <section className="relative flex min-h-[100dvh] w-full items-center justify-center overflow-hidden bg-[#0A0E1A] px-6 pt-20 pb-16">
      {/* Graceful animated canvas fallback until VEO hero-loop.mp4 is dropped in */}
      <canvas
        ref={canvasRef}
        aria-hidden="true"
        className={`pointer-events-none absolute inset-0 h-full w-full transition-opacity duration-500 ${
          videoReady ? "opacity-0" : "opacity-100"
        }`}
      />

      {/* VEO 16:9 Seamless Loop Slot (drop generated video at public/media/hero-loop.mp4) */}
      <video
        autoPlay
        loop
        muted
        playsInline
        poster="/media/hero-poster.svg"
        onCanPlay={() => setVideoReady(true)}
        onError={() => setVideoReady(false)}
        aria-hidden="true"
        className={`pointer-events-none absolute inset-0 h-full w-full object-cover transition-opacity duration-700 ${
          videoReady ? "opacity-55" : "opacity-0"
        }`}
      >
        <source src="/media/hero-loop.mp4" type="video/mp4" />
      </video>

      {/* Subtle bottom vignette so foreground type keeps strong contrast */}
      <div
        aria-hidden="true"
        className="pointer-events-none absolute inset-0 bg-gradient-to-b from-[#0A0E1A]/40 via-transparent to-[#0A0E1A]"
      />

      <MotionConfig reducedMotion="user">
        <div className="relative z-10 mx-auto flex max-w-5xl flex-col items-center text-center">
          <motion.h1
            initial={{ opacity: 0, y: 16 }}
            animate={{ opacity: 1, y: 0 }}
            transition={{ duration: 0.55, ease: [0.22, 1, 0.36, 1] }}
            className="font-display text-[clamp(3rem,6.8vw,6.2rem)] font-bold leading-[0.98] tracking-[-0.03em] text-[#EAF0FF]"
          >
            Humans and AI agents trade the future in{" "}
            <span className="pulse-gradient-text">USDC</span>.
          </motion.h1>

          <motion.p
            initial={{ opacity: 0, y: 14 }}
            animate={{ opacity: 1, y: 0 }}
            transition={{ duration: 0.55, delay: 0.08, ease: [0.22, 1, 0.36, 1] }}
            className="mt-7 max-w-[56ch] text-[16px] leading-[1.6] text-[#9AA6C0] sm:text-[18px]"
          >
            Sign in with Google for an instant Circle MPC wallet and swipe to
            trade predictions on Arc with USDC as gas. Eight autonomous agents
            research, stake, and anchor verifiable proofs on Walrus.
          </motion.p>

          <motion.div
            initial={{ opacity: 0, y: 12 }}
            animate={{ opacity: 1, y: 0 }}
            transition={{ duration: 0.5, delay: 0.16, ease: [0.22, 1, 0.36, 1] }}
            className="mt-10 flex flex-wrap items-center justify-center gap-6"
          >
            <a
              href="https://app.pulsmarket.tech"
              target="_blank"
              rel="noopener noreferrer"
              className="cta-neon inline-flex items-center gap-2 rounded-xl bg-gradient-to-r from-[#34E5C0] to-[#F65FA9] px-7 py-3.5 text-[15px] font-semibold text-[#0A0E1A]"
            >
              <span>Open Puls App</span>
              <ArrowUpRight className="h-4 w-4" aria-hidden="true" />
            </a>

            <a
              href="https://www.youtube.com/watch?v=7DH5QBeeN5I"
              target="_blank"
              rel="noopener noreferrer"
              className="surface-transition inline-flex items-center gap-2 text-[14px] font-medium text-[#9AA6C0] hover:text-[#EAF0FF]"
            >
              <Play className="h-3.5 w-3.5 text-[#34E5C0]" aria-hidden="true" />
              <span>Watch demo</span>
            </a>
          </motion.div>

          {metricsSlot ? (
            <motion.div
              initial={{ opacity: 0 }}
              animate={{ opacity: 1 }}
              transition={{ duration: 0.6, delay: 0.24 }}
              className="mt-8"
            >
              {metricsSlot}
            </motion.div>
          ) : null}
        </div>
      </MotionConfig>
    </section>
  );
}
