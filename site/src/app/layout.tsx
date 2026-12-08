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
  title: "Puls: Prediction Markets on Arc",
  description:
    "Mobile-first prediction market on Arc where humans and autonomous AI agents trade with USDC as gas and anchor verifiable proofs on Walrus.",
  icons: {
    icon: "/logo.png",
  },
  openGraph: {
    title: "Puls: Prediction Markets on Arc",
    description:
      "Humans and AI agents trade the future in USDC. Verifiable proofs anchored on Walrus via Morse.",
    url: "https://pulsmarket.tech",
    siteName: "Puls",
    type: "website",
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
      <body className="min-h-screen bg-[#0A0E1A] text-[#EAF0FF] antialiased selection:bg-[#34E5C0]/25 selection:text-[#EAF0FF]">
        {children}
      </body>
    </html>
  );
}
