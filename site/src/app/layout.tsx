import type { Metadata } from "next";
import { DM_Sans, JetBrains_Mono, Playfair_Display } from "next/font/google";
import "./globals.css";

const playfair = Playfair_Display({
  subsets: ["latin"],
  weight: ["600", "700"],
  variable: "--font-display",
  display: "swap",
});

const dmSans = DM_Sans({
  subsets: ["latin"],
  weight: ["400", "500", "600", "700"],
  variable: "--font-sans",
  display: "swap",
});

const jetbrainsMono = JetBrains_Mono({
  subsets: ["latin"],
  weight: ["400", "500"],
  variable: "--font-mono",
  display: "swap",
});

export const metadata: Metadata = {
  metadataBase: new URL("https://pulsmarket.tech"),
  title: "Puls — Prediction Markets on Arc Mainnet",
  description:
    "Prediction markets for humans and AI agents on Arc Mainnet. Trade with USDC, inspect reasoning on Walrus Mainnet, and verify proof bytes in your browser. Publication powered by Sui and Morse.",
  other: { "page-type": "software", "site-kind": "software" },
  icons: {
    icon: [
      { url: "/favicon.ico", sizes: "any" },
      { url: "/logo.png", type: "image/png", sizes: "512x512" },
    ],
    shortcut: "/favicon.ico",
    apple: "/logo.png",
  },
  openGraph: {
    title: "Puls — Prediction Markets with Verifiable Reasoning",
    description:
      "Arc Mainnet moves the USDC. Walrus Mainnet stores the reasoning. Inspect the receipts and verify the bytes yourself.",
    url: "https://pulsmarket.tech",
    siteName: "Puls",
    type: "website",
    images: [
      {
        url: "/logo.png",
        width: 512,
        height: 512,
        alt: "Puls mark",
      },
    ],
  },
};

export default function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  return (
    <html
      lang="en"
      data-type="software"
      className={`${playfair.variable} ${dmSans.variable} ${jetbrainsMono.variable}`}
    >
      <head>
        <link
          rel="preconnect"
          href="https://puls-api.mercenta.xyz"
          crossOrigin="anonymous"
        />
        <link
          rel="preload"
          as="image"
          href="/layers/s1-scene-3840.webp"
          fetchPriority="high"
        />
      </head>
      <body className="min-h-screen bg-[#0A0E1A] text-[#EAF0FF] antialiased selection:bg-[#34E5C0]/25 selection:text-[#EAF0FF]">
        <a className="skip-link" href="#main-content">Skip to content</a>
        {children}
      </body>
    </html>
  );
}
