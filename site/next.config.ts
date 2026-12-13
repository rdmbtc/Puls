import path from "path";
import type { NextConfig } from "next";

const APP_REDIRECT_PATHS = [
  "/pulse",
  "/versus",
  "/agent",
  "/mobile-download",
  "/privacy",
  "/terms",
  "/disclaimer",
  "/stats",
  "/explorer",
  "/about",
  "/build",
  "/cli",
] as const;

const nextConfig: NextConfig = {
  cacheComponents: true,
  partialPrefetching: true,
  outputFileTracingIncludes: {
    "/*": ["./public/data/mainnet-memory-run.json"],
  },
  async headers() {
    return [
      {
        source: "/data/mainnet-memory-run.json",
        headers: [
          { key: "Access-Control-Allow-Origin", value: "https://app.pulsmarket.tech" },
          { key: "Cache-Control", value: "public, max-age=60, must-revalidate" },
        ],
      },
      {
        source: "/layers/:path*",
        headers: [
          {
            key: "Cache-Control",
            value: "public, max-age=31536000, immutable",
          },
        ],
      },
      {
        source: "/agents/:path*",
        headers: [
          {
            key: "Cache-Control",
            value: "public, max-age=31536000, immutable",
          },
        ],
      },
      {
        source: "/media/:path*",
        headers: [
          {
            key: "Cache-Control",
            value: "public, max-age=31536000, immutable",
          },
        ],
      },
    ];
  },
  async redirects() {
    return APP_REDIRECT_PATHS.map((source) => ({
      source,
      destination: `https://app.pulsmarket.tech${source}`,
      permanent: true,
    }));
  },
  turbopack: {
    root: path.resolve(__dirname),
    rules: {
      "*.css": {
        loaders: ["@tailwindcss/turbopack"],
        as: "*.css",
      },
    },
  },
};

export default nextConfig;
