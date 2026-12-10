"use client";

import { useEffect, useRef } from "react";
import { createPortal } from "react-dom";
import { X } from "lucide-react";

interface DemoVideoModalProps {
  open: boolean;
  onClose: () => void;
}

export function DemoVideoModal({ open, onClose }: DemoVideoModalProps) {
  const closeButtonRef = useRef<HTMLButtonElement | null>(null);
  const videoRef = useRef<HTMLVideoElement | null>(null);
  const previousFocusRef = useRef<HTMLElement | null>(null);

  useEffect(() => {
    if (!open) return;

    previousFocusRef.current =
      document.activeElement instanceof HTMLElement
        ? document.activeElement
        : null;

    const prevOverflow = document.body.style.overflow;
    const videoEl = videoRef.current;
    document.body.style.overflow = "hidden";

    const focusTimer = window.setTimeout(() => {
      closeButtonRef.current?.focus();
    }, 20);

    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === "Escape") {
        e.preventDefault();
        onClose();
      }
    };

    window.addEventListener("keydown", onKeyDown);

    return () => {
      window.clearTimeout(focusTimer);
      window.removeEventListener("keydown", onKeyDown);
      document.body.style.overflow = prevOverflow;
      if (videoEl) {
        videoEl.pause();
      }
      previousFocusRef.current?.focus();
    };
  }, [open, onClose]);

  if (!open || typeof document === "undefined") return null;

  return createPortal(
    <div
      role="dialog"
      aria-modal="true"
      aria-labelledby="demo-video-modal-title"
      className="fixed inset-0 z-[100] flex items-center justify-center bg-[#0A0E1A]/85 p-4 backdrop-blur-md sm:p-6"
      onClick={(e) => {
        if (e.target === e.currentTarget) onClose();
      }}
    >
      <div className="w-full max-w-4xl overflow-hidden rounded-2xl border border-[#303B54] bg-[#121829] shadow-[0_24px_80px_rgba(0,0,0,0.75)]">
        <div className="flex items-center justify-between gap-4 border-b border-[#222B40] px-5 py-3.5 sm:px-6">
          <div>
            <h3
              id="demo-video-modal-title"
              className="text-[15px] font-semibold text-[#EAF0FF]"
            >
              Arc + Walrus Active Agent Memory Demo
            </h3>
            <p className="text-[13px] text-[#9AA6C0]">
              USDC settlement on Arc Testnet, Active Agent Memory on Walrus (Stored → Delivered → Used), browser SHA-256 verification, and AES-256-GCM sealed alpha.
            </p>
          </div>
          <button
            ref={closeButtonRef}
            type="button"
            onClick={onClose}
            aria-label="Close demo video"
            className="surface-transition inline-flex h-9 w-9 shrink-0 items-center justify-center rounded-lg border border-[#303B54] bg-[#1B2236] text-[#EAF0FF] hover:border-[#34E5C0] focus:outline-none focus:ring-2 focus:ring-[#34E5C0]"
          >
            <X className="h-4 w-4" aria-hidden="true" />
          </button>
        </div>

        <div className="bg-[#0A0E1A]">
          <video
            ref={videoRef}
            controls
            autoPlay
            playsInline
            preload="metadata"
            poster="/media/hero-poster.svg"
            className="aspect-video w-full bg-[#0A0E1A] focus:outline-none"
          >
            <source src="/media/puls-arc-walrus-2min.mp4" type="video/mp4" />
            Your browser does not support embedded MP4 playback.
          </video>
        </div>
      </div>
    </div>,
    document.body
  );
}
