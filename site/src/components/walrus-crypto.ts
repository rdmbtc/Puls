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
  options?: { retryOnLag?: boolean; network?: "mainnet" | "testnet" }
): Promise<WalrusBlobFetchResult> {
  const cleanId = blobId.trim();
  if (!cleanId) {
    throw new Error("Missing Walrus blobId");
  }

  const maxRetries = options?.retryOnLag ? DEFAULT_RETRY_DELAYS.length : 1;
  const delays = options?.retryOnLag ? DEFAULT_RETRY_DELAYS : [1200];
  const networkQuery = options?.network ? `?network=${options.network}` : "";
  const url = `/api/walrus/blob/${encodeURIComponent(cleanId)}${networkQuery}`;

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

export interface ArcRegistryCheckResult {
  status: "anchored" | "not_anchored" | "unavailable";
  anchored: boolean | null;
  rpcLatencyMs: number;
  marketId: string;
  error?: string;
}

const IS_ANCHORED_SELECTOR = "0x6bcd1399"; // isAnchored(uint256,bytes32)
const DEFAULT_ARC_RPC_PROXY = "https://rpc.mainnet.arc.io";
export interface ArcVerificationOptions {
  chainId?: 5042 | 5042002;
  rpcUrl?: string;
}

async function arcRpcRequest(method: string, params: unknown[], options: ArcVerificationOptions, signal: AbortSignal): Promise<Response> {
  if (options.chainId === 5042002 && !options.rpcUrl) {
    throw new Error("Arc Testnet RPC URL is missing");
  }
  return fetch(options.rpcUrl ?? DEFAULT_ARC_RPC_PROXY, {
    method: "POST", headers: { "Content-Type": "application/json" }, cache: "no-store",
    body: JSON.stringify({ jsonrpc: "2.0", id: 1, method, params }), signal,
  });
}

async function requireArcChain(options: ArcVerificationOptions, signal: AbortSignal) {
  const expected = options.chainId ?? 5042;
  const response = await arcRpcRequest("eth_chainId", [], options, signal);
  const chain = response.ok ? await response.json() : null;
  if (chain?.error || typeof chain?.result !== "string" || !/^0x[0-9a-f]+$/i.test(chain.result) || BigInt(chain.result) !== BigInt(expected)) {
    throw new Error(`Arc RPC did not confirm ${expected === 5042 ? "Arc Mainnet" : "Arc Testnet"} (${expected})`);
  }
}

function isRegistryAddress(address: string | undefined): address is string {
  return typeof address === "string" && /^0x[0-9a-fA-F]{40}$/.test(address) && !/^0x0{40}$/.test(address);
}

export async function checkArcRegistryAnchored(
  marketId: string | undefined,
  sha256Hex: string,
  registryAddress: string | undefined,
  options: ArcVerificationOptions = {}
): Promise<ArcRegistryCheckResult> {
  const cleanMarketId = (marketId ?? "").trim();
  const cleanHash = normalizeHexHash(sha256Hex).replace(/^0x/, "");

  if (!isRegistryAddress(registryAddress)) {
    return {
      status: "unavailable",
      anchored: null,
      rpcLatencyMs: 0,
      marketId: cleanMarketId,
      error: "Missing or invalid Arc registry address",
    };
  }

  if (!/^\d+$/.test(cleanMarketId) || !/^[0-9a-f]{64}$/.test(cleanHash)) {
    return {
      status: "unavailable",
      anchored: null,
      rpcLatencyMs: 0,
      marketId: cleanMarketId,
      error: "Missing numeric marketId or 32-byte SHA-256 hash",
    };
  }

  const marketHex = BigInt(cleanMarketId).toString(16).padStart(64, "0");
  const callData = `${IS_ANCHORED_SELECTOR}${marketHex}${cleanHash}`;
  const started = performance.now();

  try {
    const controller = new AbortController();
    const timer = window.setTimeout(() => controller.abort(), 12000);
    let res: Response;
    try {
      await requireArcChain(options, controller.signal);
      res = await arcRpcRequest("eth_call", [{ to: registryAddress, data: callData }, "latest"], options, controller.signal);
    } finally { window.clearTimeout(timer); }

    const rpcLatencyMs = Math.max(1, Math.round(performance.now() - started));
    if (!res.ok) {
      return {
        status: "unavailable",
        anchored: null,
        rpcLatencyMs,
        marketId: cleanMarketId,
        error: `Arc RPC proxy returned HTTP ${res.status}`,
      };
    }

    const body = (await res.json()) as {
      result?: string;
      error?: { message?: string };
    };
    if (
      body.error ||
      typeof body.result !== "string" ||
      !/^0x[0-9a-fA-F]{64}$/.test(body.result) ||
      ![BigInt(0), BigInt(1)].includes(BigInt(body.result))
    ) {
      return {
        status: "unavailable",
        anchored: null,
        rpcLatencyMs,
        marketId: cleanMarketId,
        error: body.error?.message ?? "Invalid eth_call result from Arc RPC",
      };
    }

    const anchored = BigInt(body.result) === BigInt(1);
    return {
      status: anchored ? "anchored" : "not_anchored",
      anchored,
      rpcLatencyMs,
      marketId: cleanMarketId,
    };
  } catch (err) {
    return {
      status: "unavailable",
      anchored: null,
      rpcLatencyMs: Math.max(1, Math.round(performance.now() - started)),
      marketId: cleanMarketId,
      error: err instanceof Error ? err.message : "Arc eth_call failed",
    };
  }
}

export interface ArcTransactionCheckResult {
  status: "confirmed" | "failed" | "pending" | "not_recorded" | "unavailable";
  transactionHash?: string;
  receiptStatus?: string;
  error?: string;
}

export async function checkArcTransactionConfirmed(
  transactionHash: string | null | undefined,
  registryAddress: string | undefined,
  options: ArcVerificationOptions = {}
): Promise<ArcTransactionCheckResult> {
  const cleanHash = transactionHash?.trim();
  if (!cleanHash) {
    return { status: "not_recorded", error: "No Arc anchor transaction recorded" };
  }
  if (!/^0x[0-9a-fA-F]{64}$/.test(cleanHash)) {
    return { status: "unavailable", error: "Invalid Arc anchor transaction hash" };
  }
  if (!isRegistryAddress(registryAddress)) {
    return { status: "unavailable", error: "Missing or invalid Arc registry address" };
  }

  try {
    const controller = new AbortController();
    const timer = window.setTimeout(() => controller.abort(), 12000);
    let res: Response;
    try {
      await requireArcChain(options, controller.signal);
      res = await arcRpcRequest("eth_getTransactionReceipt", [cleanHash], options, controller.signal);
    } finally { window.clearTimeout(timer); }

    if (!res.ok) {
      return { status: "unavailable", transactionHash: cleanHash, error: `Arc RPC proxy returned HTTP ${res.status}` };
    }
    const body = (await res.json()) as {
      result?: { status?: string; transactionHash?: string; to?: string } | null;
      error?: { message?: string };
    };
    if (body.error || body.result === undefined) {
      return { status: "unavailable", transactionHash: cleanHash, error: body.error?.message ?? "Invalid Arc receipt response" };
    }
    if (body.result === null) {
      return { status: "pending", transactionHash: cleanHash };
    }
    const receipt = body.result;
    if (
      typeof receipt !== "object" ||
      typeof receipt.transactionHash !== "string" ||
      receipt.transactionHash.toLowerCase() !== cleanHash.toLowerCase() ||
      typeof receipt.to !== "string" ||
      receipt.to.toLowerCase() !== registryAddress.toLowerCase() ||
      (receipt.status !== "0x1" && receipt.status !== "0x0")
    ) {
      return { status: "unavailable", transactionHash: cleanHash, error: "Invalid Arc registry transaction receipt" };
    }
    return {
      status: receipt.status === "0x1" ? "confirmed" : "failed",
      transactionHash: cleanHash,
      receiptStatus: receipt.status,
    };
  } catch (err) {
    return { status: "unavailable", transactionHash: cleanHash, error: err instanceof Error ? err.message : "Arc receipt RPC unavailable" };
  }
}

export function isArcProofConfirmed(
  hashMatches: boolean | undefined,
  registry: ArcRegistryCheckResult | undefined,
  transaction: ArcTransactionCheckResult | undefined
): boolean {
  return (
    hashMatches === true &&
    registry?.status === "anchored" &&
    registry.anchored === true &&
    transaction?.status === "confirmed" &&
    transaction.receiptStatus === "0x1"
  );
}

/** Confirm the exact Mainnet pari action and its six-decimal USDC movement. */
export async function checkArcMainnetBetConfirmed(transactionHash: string, expected: {
  factoryAddress: string; marketId: string; side: "YES" | "NO";
  amountUsdc: string; signerAddress: string;
}): Promise<ArcTransactionCheckResult> {
  const address = /^0x[0-9a-fA-F]{40}$/;
  if (!/^0x[0-9a-fA-F]{64}$/.test(transactionHash) ||
      !address.test(expected.factoryAddress) || !address.test(expected.signerAddress) ||
      !/^\d+$/.test(expected.marketId) || !/^\d+(?:\.\d{1,6})?$/.test(expected.amountUsdc)) {
    return { status: "unavailable", error: "Missing exact Mainnet action identity" };
  }
  const [whole, fractional = ""] = expected.amountUsdc.split(".");
  const amount = BigInt(whole) * BigInt(1_000_000) + BigInt(fractional.padEnd(6, "0"));
  if (amount <= BigInt(0)) return { status: "unavailable", error: "Invalid USDC amount" };
  const topicAddress = (value: string) => `0x${value.slice(2).toLowerCase().padStart(64, "0")}`;
  const betTopic = "0x27566cdd95dbce2805a5e40f467651a701882e8a51eaa28c53331fdc5e24f859";
  const transferTopic = "0xddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef";
  try {
    const controller = new AbortController();
    const timer = window.setTimeout(() => controller.abort(), 12000);
    let response: Response;
    try {
      await requireArcChain({ chainId: 5042 }, controller.signal);
      response = await arcRpcRequest("eth_getTransactionReceipt", [transactionHash], { chainId: 5042 }, controller.signal);
    } finally { window.clearTimeout(timer); }
    if (!response.ok) throw new Error(`Arc Mainnet receipt HTTP ${response.status}`);
    const body = await response.json();
    const receipt = body.result;
    if (body.error || !receipt || receipt.status !== "0x1" ||
        receipt.transactionHash?.toLowerCase() !== transactionHash.toLowerCase() ||
        receipt.to?.toLowerCase() !== expected.factoryAddress.toLowerCase() || !Array.isArray(receipt.logs)) {
      throw new Error("Arc Mainnet did not confirm the recorded pari action");
    }
    const betData = `0x${(expected.side === "YES" ? "1" : "0").padStart(64, "0")}${amount.toString(16).padStart(64, "0")}`;
    const matches = (log: { address?: string; topics?: string[]; data?: string }, contract: string, topics: string[], data: string) =>
      log.address?.toLowerCase() === contract.toLowerCase() && Array.isArray(log.topics) &&
      log.topics.length === topics.length && log.topics.every((topic, i) => topic.toLowerCase() === topics[i]) && log.data?.toLowerCase() === data;
    const bet = receipt.logs.some((log: { address?: string; topics?: string[]; data?: string }) =>
      matches(log, expected.factoryAddress, [betTopic, `0x${BigInt(expected.marketId).toString(16).padStart(64, "0")}`, topicAddress(expected.signerAddress)], betData));
    const transfer = receipt.logs.some((log: { address?: string; topics?: string[]; data?: string }) =>
      matches(log, "0x3600000000000000000000000000000000000000", [transferTopic, topicAddress(expected.signerAddress), topicAddress(expected.factoryAddress)], `0x${amount.toString(16).padStart(64, "0")}`));
    if (!bet || !transfer) throw new Error("The exact Bet and USDC Transfer events were not found");
    return { status: "confirmed", transactionHash, receiptStatus: "0x1" };
  } catch (error) {
    return { status: "unavailable", transactionHash, error: error instanceof Error ? error.message : "Arc Mainnet action verification unavailable" };
  }
}

export interface SingleByteTamperResult {
  tamperedBytes: ArrayBuffer;
  byteOffset: number;
  originalChar: string;
  tamperedChar: string;
}

export function tamperSingleByte(buffer: ArrayBuffer): SingleByteTamperResult {
  const copy = new Uint8Array(buffer.slice(0));
  const text = new TextDecoder("utf-8", { fatal: false }).decode(copy);

  // Prefer mutating a safe ASCII letter/digit inside a meaningful JSON string value
  // so the tampered JSON stays cleanly readable on screen.
  let targetOffset = -1;
  const preferredKeys = ['"side":"', '"side": "', '"reasoning":"', '"reasoning": "', '"slug":"', '"slug": "', '"agentKey":"', '"agentKey": "'];
  for (const key of preferredKeys) {
    const pos = text.indexOf(key);
    if (pos >= 0) {
      const candidate = pos + key.length;
      if (candidate < copy.length && copy[candidate] >= 0x30 && copy[candidate] <= 0x7a) {
        targetOffset = candidate;
        break;
      }
    }
  }

  if (targetOffset < 0) {
    for (let i = Math.min(12, copy.length - 1); i < copy.length; i++) {
      const b = copy[i];
      const isAlphaNum =
        (b >= 0x30 && b <= 0x39) ||
        (b >= 0x41 && b <= 0x5a) ||
        (b >= 0x61 && b <= 0x7a);
      if (isAlphaNum) {
        targetOffset = i;
        break;
      }
    }
  }

  if (targetOffset < 0) {
    targetOffset = Math.max(0, copy.length - 1);
  }

  const origByte = copy[targetOffset];
  let nextByte = origByte + 1;
  if (origByte === 0x39 || origByte === 0x5a || origByte === 0x7a) {
    nextByte = origByte - 1;
  } else if (origByte < 0x30 || origByte > 0x7a) {
    nextByte = origByte ^ 0x01;
  }
  copy[targetOffset] = nextByte;

  return {
    tamperedBytes: copy.buffer,
    byteOffset: targetOffset,
    originalChar: String.fromCharCode(origByte),
    tamperedChar: String.fromCharCode(nextByte),
  };
}
