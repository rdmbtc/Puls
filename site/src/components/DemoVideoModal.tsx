"use client";

import { useEffect, useRef, useState } from "react";
import { createPortal } from "react-dom";
import { AnimatePresence, motion, useReducedMotion } from "motion/react";
import { X } from "lucide-react";
import type { ProofNetwork } from "@/lib/puls-data";

interface DemoVideoModalProps {
  open: boolean;
  onClose: () => void;
  network?: ProofNetwork;
}

const DEMOS = {
  mainnet: {
    title: "How Puls agents use shared memory",
    networkLabel: "Mainnet receipts",
    description: "Follow two USDC Pari-market receipts by Atlas on Arc Mainnet and verify their Walrus Mainnet memory.",
    src: "/media/puls-collective-memory.mp4",
    poster: "/media/puls-collective-memory.jpg",
  },
  testnet: {
    title: "Arc + Walrus walkthrough",
    networkLabel: "Testnet proofs",
    description: "See Arc Testnet agent memory, SHA-256 verification and Walrus proof retrieval.",
    src: "/media/puls-arc-walrus-2min.mp4",
    poster: "/media/hero-poster.svg",
  },
};

export function DemoVideoModal({ open, onClose, network = "mainnet" }: DemoVideoModalProps) {
  if (typeof document === "undefined") return null;
  return createPortal(
    <AnimatePresence>
      {open && <DemoVideoDialog key={network} onClose={onClose} network={network} />}
    </AnimatePresence>,
    document.body
  );
}

function DemoVideoDialog({ onClose, network }: Required<Omit<DemoVideoModalProps, "open">>) {
  const reducedMotion = useReducedMotion();
  const [selected, setSelected] = useState(network);
  const alternate = selected === "mainnet" ? "testnet" : "mainnet";
  const [videoUnavailable, setVideoUnavailable] = useState(false);
  const demo = DEMOS[selected];
  const closeButtonRef = useRef<HTMLButtonElement | null>(null);
  const videoRef = useRef<HTMLVideoElement | null>(null);
  const previousFocusRef = useRef<HTMLElement | null>(null);
  const dialogRef = useRef<HTMLDivElement | null>(null);
  const onCloseRef = useRef(onClose);

  useEffect(() => {
    onCloseRef.current = onClose;
  }, [onClose]);

  useEffect(() => {
    const video = videoRef.current;
    if (!video) return;
    // Native controls remain available if the browser requires a second tap.
    void video.play().catch(() => {});
    return () => video.pause();
  }, [selected]);

  useEffect(() => {
    previousFocusRef.current =
      document.activeElement instanceof HTMLElement
        ? document.activeElement
        : null;

    const prevOverflow = document.body.style.overflow;
    document.body.style.overflow = "hidden";

    const focusTimer = window.setTimeout(() => {
      closeButtonRef.current?.focus();
    }, 20);

    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === "Escape") {
        e.preventDefault();
        onCloseRef.current();
        return;
      }
      if (e.key !== "Tab") return;
      const focusable = Array.from(dialogRef.current?.querySelectorAll<HTMLElement>(
        'button:not([disabled]), a[href], video[controls], [tabindex="0"]'
      ) ?? []).filter((element) => element.getClientRects().length > 0);
      const first = focusable[0];
      const last = focusable[focusable.length - 1];
      if (!first || !last) return;
      if (e.shiftKey && (document.activeElement === first || !dialogRef.current?.contains(document.activeElement))) {
        e.preventDefault();
        last.focus();
      } else if (!e.shiftKey && (document.activeElement === last || !dialogRef.current?.contains(document.activeElement))) {
        e.preventDefault();
        first.focus();
      }
    };

    const containFocus = (event: FocusEvent) => {
      if (event.target instanceof Node && !dialogRef.current?.contains(event.target)) {
        closeButtonRef.current?.focus();
      }
    };

    window.addEventListener("keydown", onKeyDown);
    document.addEventListener("focusin", containFocus);

    return () => {
      window.clearTimeout(focusTimer);
      window.removeEventListener("keydown", onKeyDown);
      document.removeEventListener("focusin", containFocus);
      document.body.style.overflow = prevOverflow;
      if (previousFocusRef.current?.isConnected) previousFocusRef.current.focus({ preventScroll: true });
    };
  }, []);

  return (
    <motion.div
      data-lenis-prevent
      initial={{ opacity: 0 }}
      animate={{ opacity: 1 }}
      exit={{ opacity: 0 }}
      transition={{ duration: reducedMotion ? 0 : 0.18 }}
      className="fixed inset-0 z-[100] flex items-center justify-center bg-[#0A0E1A]/85 p-4 backdrop-blur-md sm:p-6"
      onClick={(e) => {
        if (e.target === e.currentTarget) onClose();
      }}
    >
      <motion.div ref={dialogRef} role="dialog" aria-modal="true" aria-labelledby="demo-video-modal-title" aria-describedby="demo-video-modal-description" initial={{ y: reducedMotion ? 0 : 12, scale: reducedMotion ? 1 : 0.985 }} animate={{ y: 0, scale: 1 }} exit={{ y: reducedMotion ? 0 : 8, scale: reducedMotion ? 1 : 0.99 }} transition={{ duration: reducedMotion ? 0 : 0.22, ease: [0.22, 1, 0.36, 1] }} className="max-h-[calc(100dvh-32px)] w-full max-w-4xl overflow-y-auto overscroll-contain rounded-2xl border border-[#303B54] bg-[#121829] shadow-[0_24px_80px_rgba(0,0,0,0.75)] sm:max-h-[calc(100dvh-48px)]">
        <div aria-hidden="true" className="pulse-gradient-bg h-px opacity-60" />
        <div className="flex items-center justify-between gap-4 border-b border-[#222B40] px-5 py-3.5 sm:px-6">
          <div>
            <h3
              id="demo-video-modal-title"
              className="text-[15px] font-semibold text-[#EAF0FF]"
            >
              {demo.title}
            </h3>
            <p className="mt-1 text-[12px] font-medium uppercase tracking-[0.14em] text-[#34E5C0]">
              {demo.networkLabel}
            </p>
            <p id="demo-video-modal-description" className="mt-1 max-w-[74ch] text-[13px] leading-relaxed text-[#9AA6C0]">
              {demo.description}
            </p>
          </div>
          <button
            ref={closeButtonRef}
            type="button"
            onClick={onClose}
            aria-label="Close demo video"
            className="surface-transition inline-flex h-11 w-11 shrink-0 items-center justify-center rounded-xl border border-[#303B54] bg-[#1B2236] text-[#EAF0FF] hover:border-[#F65FA9] hover:text-[#F65FA9] focus:outline-none focus:ring-2 focus:ring-[#34E5C0]"
          >
            <X className="h-5 w-5" aria-hidden="true" />
          </button>
        </div>

        <div className="bg-[#0A0E1A]">
          {videoUnavailable ? (
            <div className="flex aspect-video flex-col items-center justify-center gap-3 px-6 text-center text-[#9AA6C0]" role="status" aria-live="polite">
              <p className="text-[15px] font-medium text-[#EAF0FF]">This video is unavailable.</p>
              <a className="text-sm text-[#75E7CE] hover:underline" onClick={onClose} href={`/?network=${selected}#proofs`}>
                Explore {demo.networkLabel.toLowerCase()} instead
              </a>
            </div>
          ) : (
            <video
              key={selected}
              ref={videoRef}
              controls
              playsInline
              preload="metadata"
              poster={demo.poster}
              aria-label={demo.title}
              className="aspect-video w-full bg-[#0A0E1A]"
              onError={() => setVideoUnavailable(true)}
            >
              <source src={demo.src} type="video/mp4" onError={() => setVideoUnavailable(true)} />
              {selected === "mainnet" && (
                <track kind="captions" src="/media/puls-collective-memory.en.vtt" srcLang="en" label="English" />
              )}
              <a href={demo.src}>Open the video</a>
            </video>
          )}
        </div>
        <div className="flex flex-wrap items-center gap-x-5 border-t border-[#222B40] px-5 py-2 text-[13px] text-[#9AA6C0] sm:px-6">
          <button
            type="button"
            className="min-h-11 cursor-pointer text-[#EAF0FF] hover:underline"
            onClick={() => {
              setVideoUnavailable(false);
              setSelected(alternate);
            }}
          >
            Watch {DEMOS[alternate].networkLabel}
          </button>
          {selected === "mainnet" && <a href="https://youtu.be/ra6DBCBoWNA" target="_blank" rel="noopener noreferrer"
            className="inline-flex min-h-11 items-center text-[#75E7CE] hover:underline">
            Watch Atlas on YouTube ↗
          </a>}
          <span className="ml-auto hidden items-center gap-2 sm:inline-flex"><kbd className="rounded border border-[#303B54] bg-[#1B2236] px-1.5 py-0.5 font-sans">Esc</kbd> to close</span>
        </div>
      </motion.div>
    </motion.div>
  );
}
