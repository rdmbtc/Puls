"use client";

export function normalizeHexHash(hash?: string | null): string {
  if (!hash) return "";
  const trimmed = hash.trim().toLowerCase();
  if (!trimmed) return "";
  return trimmed.startsWith("0x") ? trimmed : `0x${trimmed}`;
}

export function shortMiddle(value: string, head = 10, tail = 8): string {
  if (value.length <= head + tail + 3) return value;
  return `${value.slice(0, head)}...${value.slice(-tail)}`;
}

export async function computeSha256Hex(buffer: ArrayBuffer): Promise<string> {
  if (
    typeof window === "undefined" ||
    !window.crypto ||
    !window.crypto.subtle
  ) {
    throw new Error(
      "WebCrypto SHA-256 is unavailable in this browser context (requires HTTPS or localhost)."
    );
  }
  const digest = await window.crypto.subtle.digest("SHA-256", buffer);
  const bytes = new Uint8Array(digest);
  const hex = Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join(
    ""
  );
  return `0x${hex}`;
}

export interface WalrusBlobFetchResult {
  bytes: ArrayBuffer;
  byteLength: number;
  upstream: string | null;
}

const DEFAULT_RETRY_DELAYS = [1500, 2000, 2500];

export async function fetchWalrusBlobBytes(
  blobId: string,
  options?: { retryOnLag?: boolean }
): Promise<WalrusBlobFetchResult> {
  const cleanId = blobId.trim();
  if (!cleanId) {
    throw new Error("Missing Walrus blobId");
  }

  const maxRetries = options?.retryOnLag ? DEFAULT_RETRY_DELAYS.length : 1;
  const delays = options?.retryOnLag ? DEFAULT_RETRY_DELAYS : [1200];
  const url = `/api/walrus/blob/${encodeURIComponent(cleanId)}`;

  let lastError = "Failed to fetch Walrus blob";

  for (let attempt = 0; attempt <= maxRetries; attempt++) {
    let res: Response;
    try {
      const controller = new AbortController();
      const timer = window.setTimeout(() => controller.abort(), 16000);
      res = await fetch(url, {
        method: "GET",
        cache: "no-store",
        signal: controller.signal,
      }).finally(() => window.clearTimeout(timer));
    } catch (err) {
      lastError =
        err instanceof Error ? err.message : "Network error fetching blob";
      if (attempt === maxRetries) {
        throw new Error(lastError);
      }
      const waitMs = delays[Math.min(attempt, delays.length - 1)] ?? 1500;
      await new Promise((resolve) => window.setTimeout(resolve, waitMs));
      continue;
    }

    if (res.ok) {
      const bytes = await res.arrayBuffer();
      return {
        bytes,
        byteLength: bytes.byteLength,
        upstream: res.headers.get("x-walrus-upstream"),
      };
    }

    const retryable =
      res.status === 404 || res.status === 502 || res.status === 504;
    lastError = `Walrus proxy returned HTTP ${res.status}`;
    if (!retryable || attempt === maxRetries) {
      throw new Error(lastError);
    }

    const waitMs = delays[Math.min(attempt, delays.length - 1)] ?? 1500;
    await new Promise((resolve) => window.setTimeout(resolve, waitMs));
  }

  throw new Error(lastError);
}

export function decodeBlobPayload(bytes: ArrayBuffer): {
  rawText: string;
  parsed: Record<string, unknown> | null;
  prettyJson: string;
} {
  const rawText = new TextDecoder("utf-8", { fatal: false }).decode(bytes);
  try {
    const parsedUnknown = JSON.parse(rawText) as unknown;
    if (
      parsedUnknown &&
      typeof parsedUnknown === "object" &&
      !Array.isArray(parsedUnknown)
    ) {
      return {
        rawText,
        parsed: parsedUnknown as Record<string, unknown>,
        prettyJson: JSON.stringify(parsedUnknown, null, 2),
      };
    }
    return {
      rawText,
      parsed: null,
      prettyJson: JSON.stringify(parsedUnknown, null, 2),
    };
  } catch {
    return {
      rawText,
      parsed: null,
      prettyJson: rawText,
    };
  }
}
