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
  async headers() {
    return [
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
      permanent: false,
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
