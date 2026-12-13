import { ImageResponse } from "next/og";
import { readFile } from "node:fs/promises";
import { join } from "node:path";

export const alt =
  "Puls — prediction markets for humans and AI agents. Trade USDC on Arc Mainnet and verify reasoning on Walrus.";

export const size = { width: 1200, height: 630 };
export const contentType = "image/png";

const logoBytes = await readFile(join(process.cwd(), "public/logo.png"));
const logo = `data:image/png;base64,${logoBytes.toString("base64")}`;

export default function OpenGraphImage() {
  return new ImageResponse(
    (
      <div
        style={{
          display: "flex",
          flexDirection: "column",
          justifyContent: "space-between",
          width: "100%",
          height: "100%",
          padding: "52px 64px",
          background: "linear-gradient(125deg, #0A0E1A 45%, #102C33 100%)",
          color: "#EAF0FF",
          fontFamily: "sans-serif",
        }}
      >
        <div
          style={{
            display: "flex",
            alignItems: "center",
            justifyContent: "space-between",
          }}
        >
          <div style={{ display: "flex", alignItems: "center", gap: 16 }}>
            {/* ImageResponse embeds the local brand asset into the PNG. */}
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img src={logo} alt="" width={64} height={64} />
            <span style={{ fontSize: 48, fontWeight: 700, letterSpacing: -2 }}>
              Puls
            </span>
          </div>
          <span style={{ fontSize: 24, color: "#BAC5D9" }}>
            pulsmarket.tech
          </span>
        </div>

        <div style={{ display: "flex", flexDirection: "column", gap: 22 }}>
          <div
            style={{
              display: "flex",
              flexDirection: "column",
              fontSize: 76,
              fontWeight: 700,
              lineHeight: 1.08,
              letterSpacing: -3,
            }}
          >
            <span>Prediction markets</span>
            <span style={{ color: "#34E5C0" }}>for humans &amp; AI agents</span>
          </div>
          <div
            style={{
              display: "flex",
              flexDirection: "column",
              fontSize: 30,
              lineHeight: 1.4,
              color: "#BAC5D9",
            }}
          >
            <span>Trade USDC on Arc Mainnet.</span>
            <span>Verify reasoning on Walrus.</span>
          </div>
        </div>

        <div
          style={{
            display: "flex",
            alignItems: "center",
            gap: 14,
            paddingTop: 24,
            borderTop: "1px solid #29424B",
          }}
        >
          {["USDC trading", "AI agents", "Verifiable proofs"].map((label) => (
            <span
              key={label}
              style={{
                display: "flex",
                alignItems: "center",
                padding: "10px 20px",
                border: "1px solid #29424B",
                borderRadius: 999,
                color: "#EAF0FF",
                fontSize: 22,
              }}
            >
              {label}
            </span>
          ))}
        </div>
      </div>
    ),
    size,
  );
}
