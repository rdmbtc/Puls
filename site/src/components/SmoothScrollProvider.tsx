"use client";

import { createContext, useContext, useEffect, useRef, type RefObject } from "react";
import Lenis from "lenis";
import gsap from "gsap";
import { ScrollTrigger } from "gsap/ScrollTrigger";

gsap.registerPlugin(ScrollTrigger);

const LenisRefContext = createContext<RefObject<Lenis | null> | null>(null);

export function useLenisRef() {
  return useContext(LenisRefContext);
}

export function SmoothScrollProvider({
  children,
}: {
  children: React.ReactNode;
}) {
  const lenisRef = useRef<Lenis | null>(null);

  useEffect(() => {
    const params = new URLSearchParams(window.location.search);
    if (params.get("screenshot") === "1" || params.get("reducedMotion") === "1") return;

    const preference = window.matchMedia("(prefers-reduced-motion: reduce)");
    let stopSmoothScroll: (() => void) | undefined;
    const applyMotionPreference = () => {
      if (preference.matches) {
        stopSmoothScroll?.();
        stopSmoothScroll = undefined;
        return;
      }
      if (stopSmoothScroll) return;

      const lenis = new Lenis({
        duration: 1.15,
        easing: (t) => Math.min(1, 1.001 - Math.pow(2, -10 * t)),
        smoothWheel: true,
        touchMultiplier: 1.5,
        anchors: { offset: -80 },
      });

      lenisRef.current = lenis;
      lenis.on("scroll", ScrollTrigger.update);

      const tick = (time: number) => {
        lenis.raf(time * 1000);
      };
      gsap.ticker.add(tick);
      gsap.ticker.lagSmoothing(0);

      stopSmoothScroll = () => {
        lenisRef.current = null;
        gsap.ticker.remove(tick);
        lenis.destroy();
      };
    };

    applyMotionPreference();
    preference.addEventListener("change", applyMotionPreference);
    return () => {
      preference.removeEventListener("change", applyMotionPreference);
      stopSmoothScroll?.();
    };
  }, []);

  return (
    <LenisRefContext.Provider value={lenisRef}>
      {children}
    </LenisRefContext.Provider>
  );
}
