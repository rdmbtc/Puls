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
  const dialogRef = useRef<HTMLDivElement | null>(null);
  const onCloseRef = useRef(onClose);

  useEffect(() => {
    onCloseRef.current = onClose;
  }, [onClose]);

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
      if (videoEl) {
        videoEl.pause();
      }
      if (previousFocusRef.current?.isConnected) previousFocusRef.current.focus({ preventScroll: true });
    };
  }, [open]);

  if (!open || typeof document === "undefined") return null;

  return createPortal(
    <div
      data-lenis-prevent
      className="fixed inset-0 z-[100] flex items-center justify-center bg-[#0A0E1A]/85 p-4 backdrop-blur-md sm:p-6"
      onClick={(e) => {
        if (e.target === e.currentTarget) onClose();
      }}
    >
      <div ref={dialogRef} role="dialog" aria-modal="true" aria-labelledby="demo-video-modal-title" aria-describedby="demo-video-modal-description" className="max-h-[calc(100dvh-32px)] w-full max-w-4xl overflow-y-auto overscroll-contain rounded-2xl border border-[#303B54] bg-[#121829] shadow-[0_24px_80px_rgba(0,0,0,0.75)] sm:max-h-[calc(100dvh-48px)]">
        <div aria-hidden="true" className="pulse-gradient-bg h-px opacity-60" />
        <div className="flex items-center justify-between gap-4 border-b border-[#222B40] px-5 py-3.5 sm:px-6">
          <div>
            <h3
              id="demo-video-modal-title"
              className="text-[15px] font-semibold text-[#EAF0FF]"
            >
              Arc + Walrus Active Agent Memory Demo
            </h3>
            <p id="demo-video-modal-description" className="mt-1 max-w-[74ch] text-[13px] leading-relaxed text-[#9AA6C0]">
              Product walkthrough recorded on the earlier test network: agent memory, browser SHA-256 verification, and encrypted forecasts. Open the current receipts below for their recorded networks.
            </p>
          </div>
          <button
            ref={closeButtonRef}
            type="button"
            onClick={onClose}
            aria-label="Close demo video"
            className="surface-transition inline-flex h-11 w-11 shrink-0 items-center justify-center rounded-xl border border-[#303B54] bg-[#1B2236] text-[#EAF0FF] hover:border-[#F65FA9] hover:text-[#F65FA9] focus:outline-none focus:ring-2 focus:ring-[#34E5C0]"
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
            className="aspect-video w-full bg-[#0A0E1A]"
          >
            <source src="/media/puls-arc-walrus-2min.mp4" type="video/mp4" />
            Your browser does not support embedded MP4 playback.
          </video>
        </div>
        <div className="flex items-center justify-between border-t border-[#222B40] px-5 py-3 text-[12px] text-[#828FA8] sm:px-6">
          <span>Product walkthrough</span>
          <span className="hidden items-center gap-2 sm:inline-flex"><kbd className="rounded border border-[#303B54] bg-[#1B2236] px-1.5 py-0.5 font-sans">Esc</kbd> to close</span>
        </div>
      </div>
    </div>,
    document.body
  );
}
