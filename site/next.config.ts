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
