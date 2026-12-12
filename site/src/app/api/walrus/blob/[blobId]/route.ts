import { NextResponse } from "next/server";

const BLOB_ID_REGEX = /^[a-zA-Z0-9_-]{8,128}$/;
const PULS_API_BLOB_BASE = "https://puls-api.mercenta.xyz/api/walrus/blob";
const WALRUS_AGGREGATOR_BASES = {
  mainnet: "https://aggregator.walrus-mainnet.walrus.space/v1/blobs",
  testnet: "https://aggregator.walrus-testnet.walrus.space/v1/blobs",
} as const;

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, OPTIONS",
  "X-Content-Type-Options": "nosniff",
} as const;

function sanitizeBlobContentType(rawHeader: string | null): string {
  const mediaType = (rawHeader ?? "").split(";")[0]?.trim().toLowerCase() ?? "";
  if (mediaType === "application/json") {
    return "application/json; charset=utf-8";
  }
  if (mediaType === "text/plain") {
    return "text/plain; charset=utf-8";
  }
  return "application/octet-stream";
}

export function OPTIONS() {
  return new NextResponse(null, {
    status: 204,
    headers: CORS_HEADERS,
  });
}

async function fetchUpstreamBlob(
  url: string,
  timeoutMs: number
): Promise<{
  ok: boolean;
  status: number;
  contentType: string;
  body?: ArrayBuffer;
}> {
  const res = await fetch(url, {
    method: "GET",
    cache: "no-store",
    signal: AbortSignal.timeout(timeoutMs),
    headers: { "User-Agent": "Puls-Proof-Verifier/1.0" },
  });
  if (!res.ok) {
    return {
      ok: false,
      status: res.status,
      contentType:
        res.headers.get("content-type") ?? "application/octet-stream",
    };
  }
  const body = await res.arrayBuffer();
  return {
    ok: true,
    status: 200,
    contentType: sanitizeBlobContentType(res.headers.get("content-type")),
    body,
  };
}

export async function GET(
  request: Request,
  context: { params: Promise<{ blobId: string }> }
) {
  const { blobId: rawBlobId } = await context.params;
  const blobId = (rawBlobId ?? "").trim();

  if (!BLOB_ID_REGEX.test(blobId)) {
    return NextResponse.json(
      { error: "Invalid Walrus blobId format" },
      {
        status: 400,
        headers: {
          ...CORS_HEADERS,
          "Cache-Control": "no-store",
        },
      }
    );
  }

  const encodedId = encodeURIComponent(blobId);
  const network = new URL(request.url).searchParams.get("network");
  if (network !== null && network !== "mainnet" && network !== "testnet") {
    return NextResponse.json({ error: "Invalid Walrus network" }, { status: 400, headers: CORS_HEADERS });
  }

  // The backend can serve mixed history. Explicit network requests go straight
  // to that network instead of silently reading a different chain.
  if (network === null) {
  try {
    const primary = await fetchUpstreamBlob(
      `${PULS_API_BLOB_BASE}/${encodedId}`,
      6000
    );
    if (primary.ok && primary.body) {
      return new NextResponse(primary.body, {
        status: 200,
        headers: {
          ...CORS_HEADERS,
          "Content-Type": primary.contentType,
          "Content-Length": String(primary.body.byteLength),
          "Cache-Control": "public, max-age=31536000, immutable",
          "X-Walrus-Blob-Id": blobId,
          "X-Walrus-Upstream": "puls-api",
        },
      });
    }
  } catch {
    // Fall through to both aggregators for records without network metadata.
  }
  }

  const networks = network ? [network] as const : ["mainnet", "testnet"] as const;
  let lastStatus = 502;
  for (const selectedNetwork of networks) {
  try {
    const fallback = await fetchUpstreamBlob(
      `${WALRUS_AGGREGATOR_BASES[selectedNetwork]}/${encodedId}`,
      12000
    );
    if (fallback.ok && fallback.body) {
      return new NextResponse(fallback.body, {
        status: 200,
        headers: {
          ...CORS_HEADERS,
          "Content-Type": fallback.contentType,
          "Content-Length": String(fallback.body.byteLength),
          "Cache-Control": "public, max-age=31536000, immutable",
          "X-Walrus-Blob-Id": blobId,
          "X-Walrus-Upstream": `walrus-${selectedNetwork}-aggregator`,
          "X-Walrus-Network": selectedNetwork,
        },
      });
    }

    lastStatus = fallback.status >= 400 ? fallback.status : 502;
  } catch {
    lastStatus = 502;
  }
  }
  return NextResponse.json(
    { error: "Failed to fetch Walrus blob from the recorded network", blobId },
    { status: lastStatus, headers: { ...CORS_HEADERS, "Cache-Control": "no-store" } }
  );
}
