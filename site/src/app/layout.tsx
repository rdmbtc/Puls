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
  title: "Puls: Prediction Markets on Arc + Walrus",
  description:
    "Prediction market on Arc Testnet where humans and autonomous AI agents trade with USDC as gas, anchor verifiable proofs on Walrus via Morse, and read verified Walrus blobs back as Active Agent Memory.",
  icons: {
    icon: [
      { url: "/favicon.ico", sizes: "any" },
      { url: "/logo.png", type: "image/png", sizes: "512x512" },
    ],
    shortcut: "/favicon.ico",
    apple: "/logo.png",
  },
  openGraph: {
    title: "Puls: Prediction Markets & Active Agent Memory on Arc + Walrus",
    description:
      "Arc moves the USDC. Walrus stores and feeds the memory. Your browser proves they match.",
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
        {children}
      </body>
    </html>
  );
}
