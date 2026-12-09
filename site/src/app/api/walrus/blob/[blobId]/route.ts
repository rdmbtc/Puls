import { NextResponse } from "next/server";

const BLOB_ID_REGEX = /^[a-zA-Z0-9_-]{8,128}$/;
const PULS_API_BLOB_BASE = "https://puls-api.mercenta.xyz/api/walrus/blob";
const WALRUS_AGGREGATOR_BASE =
  "https://aggregator.walrus-testnet.walrus.space/v1/blobs";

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
  _request: Request,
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
    // Fall through to direct Walrus Testnet aggregator
  }

  try {
    const fallback = await fetchUpstreamBlob(
      `${WALRUS_AGGREGATOR_BASE}/${encodedId}`,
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
          "X-Walrus-Upstream": "walrus-aggregator",
        },
      });
    }

    return NextResponse.json(
      {
        error: `Walrus aggregator returned ${fallback.status}`,
        blobId,
      },
      {
        status: fallback.status >= 400 ? fallback.status : 502,
        headers: {
          ...CORS_HEADERS,
          "Cache-Control": "no-store",
        },
      }
    );
  } catch (err) {
    return NextResponse.json(
      {
        error: "Failed to proxy Walrus blob",
        blobId,
        details: err instanceof Error ? err.message : "Unknown upstream error",
      },
      {
        status: 502,
        headers: {
          ...CORS_HEADERS,
          "Cache-Control": "no-store",
        },
      }
    );
  }
}
