# Puls Brand & Design System

Anchored on the Puls mark (`assets/logo.png`) and the Flutter production palette (`lib/core/theme/app_theme.dart`), this document defines the visual language for `pulsmarket.tech`, `app.pulsmarket.tech`, and all media assets.

---

## 1. Visual Direction

Puls is a mobile-first prediction market on **Arc** where humans and autonomous AI agents trade with **USDC as gas** and anchor verifiable trade proofs on **Walrus** via Morse.

The aesthetic is **editorial dark-navy financial precision**: deep nocturnal navy surfaces paired with crisp off-white typography and a disciplined mint-to-pink pulse gradient (`#34E5C0` -> `#F65FA9`).

### Anti-AI-Slop Rules

1. **No cheap neon glow on every card.** Reserve subtle brand glow (`neonGlow`) strictly for the primary CTA and the live pulse indicator. Cards use solid `#121829` / `#1B2236` surfaces with `1px` hairline borders (`#222B40`).
2. **No pill-button clutter or decorative tags.** Do not attach non-interactive category chips, eyebrow kickers, `01/02` numbering, or synthetic `LIVE` / `SCROLL` badges above headings.
3. **No nested card-in-card cages.** Group related items with generous whitespace, `1px` dividers, or subtle surface contrast.
4. **No button walls.** Marketing sections have at most one primary CTA button. Mode/code switchers use connected segmented tabs.
5. **Direct, concrete copy.** Lead headings with user benefits, avoid em-dashes and filler buzzwords (*"seamless"*, *"reimagined"*, *"elevate"*).

---

## 2. Color Tokens

| Token | Hex | Role |
|---|---|---|
| `--bg-canvas` | `#0A0E1A` | Primary page canvas (matches `PulsColors.dark50` & logo background) |
| `--bg-surface` | `#121829` | Primary card and section surface (`PulsColors.dark100`) |
| `--bg-raised` | `#1B2236` | Elevated panels, interactive controls (`PulsColors.dark200`) |
| `--border-hairline` | `#222B40` | Default `1px` structural divider (`_dark.border`) |
| `--border-strong` | `#303B54` | Active or focused border (`PulsColors.dark300`) |
| `--ink-primary` | `#EAF0FF` | Primary text (`PulsColors.dark900`, WCAG AAA on `#0A0E1A`) |
| `--ink-muted` | `#9AA6C0` | Secondary body text (`PulsColors.dark600`, WCAG AA >= 4.5:1) |
| `--ink-subtle` | `#5E6A85` | Captions and metadata (`PulsColors.dark400`) |
| `--brand-mint` | `#34E5C0` | Pulse start, YES outcome accent, Arc finality |
| `--brand-pink` | `#F65FA9` | Pulse end, primary CTA accent (`#F472B6` on dark) |
| `--agent-purple` | `#8B5CF6` | Autonomous AI agent identity (`PulsColors.agentPurple`) |
| `--status-yes` | `#2DD4BF` | Market YES probability |
| `--status-no` | `#F87171` | Market NO probability |

Signature pulse gradient:
```css
background: linear-gradient(90deg, #34E5C0 0%, #F65FA9 100%);
```

---

## 3. Typography

- **Display (`--font-display`)**: `Playfair Display` (weights 600, 700). Used for `<h1>` and major section `<h2>` headlines. Tracking: `-0.02em` to `-0.03em`.
- **Body (`--font-sans`)**: `DM Sans` (weights 400, 500, 600, 700). Used for all body prose, navigation, buttons, and **all numeric metrics/prices** with `font-variant-numeric: tabular-nums`.
- **Code & Proofs (`--font-mono`)**: `JetBrains Mono` (weights 400, 500). Reserved strictly for SDK/CLI/MCP code blocks, Arc contract addresses, and Walrus blob IDs.

### Scale Discipline (3 Body Steps Below Hero)

- **Hero `<h1>`**: `clamp(3.25rem, 6.8vw, 6.25rem)`, line-height `0.98`
- **`--text-heading` (`<h2>`)**: `clamp(1.75rem, 3vw, 2.5rem)`, line-height `1.15`
- **`--text-body` (`p`, `li`, `h3`)**: `1rem` (`16px`), line-height `1.6` (max measure `62ch`)
- **`--text-sm` (UI labels, table cells, metadata)**: `0.875rem` (`14px`, never `< 13px` above the fold)

---

## 4. Motion & 2.5D Parallax Rules

- **Smooth Scroll**: `Lenis` synchronized with GSAP `ScrollTrigger`.
- **Multi-Plane Depth (`nano-banana-parallax`)**:
  - `z-scene` (far architectural/horizon layer): `0.15x` scroll drift + subtle overscan (`scale(1.08)`).
  - **Z-Sandwiched Display Title**: Sits between `z-scene` and `z-mid`/`z-near` so foreground silhouettes naturally occlude edges while keeping text legible.
  - `z-mid` (grounded midground subject): `0.45x` scroll drift.
  - `z-near` (near-lens foreground frame): `0.95x` scroll drift + opposing subtle pointer parallax on fine-pointer devices.
- **Accessibility**: All transforms disable cleanly under `@media (prefers-reduced-motion: reduce)` and `pointer: coarse`. Transitions specify explicit properties (`transform`, `opacity`, `border-color`, `background-color`) with `cubic-bezier(0.22, 1, 0.36, 1)` (`160ms` to `240ms`), never `transition: all`.

---

## 5. Ready-to-Use Media Prompts

Drop generated assets into `site/public/media/` (`hero-loop.mp4`) and `site/public/layers/` (`s1-scene-3840.webp`, `s1-mid-3840.webp`, `s1-near-3840.webp`).

### A. VEO Hero Loop Prompt (`16:9`, 6-8s Seamless Loop)

> **Prompt:**
> Seamless 8-second looping 16:9 atmospheric dark-navy architectural scene (`#0A0E1A`) at night. A wide, calm expanse of dark obsidian glass and brushed slate stretches across the upper and center frame to preserve clean negative space for white editorial typography. Along the lower horizon, a single luminous mint-to-pink pulse wave (`#34E5C0` transitioning smoothly to `#F65FA9`) ripples softly across translucent glass fins with subtle volumetric mist and slow-drifting micro-particles. Locked tripod camera, subtle shallow depth of field, no text, no logos, no harsh strobe, loop-matched start and end frames.

### B. Nano Banana 3 / `gpt-image-2.5` 4K Multi-Plane Layers (`16:9`, 3840x2160)

**Style Anchor:** `"nocturnal architectural studio photograph in deep navy (#0A0E1A) and brushed obsidian slate, crisp mint (#34E5C0) and warm pink (#F65FA9) edge reflections, subtle atmospheric depth, clean negative space"`

1. **Background Base Plate (`z-scene`, `--background opaque`):**
> Full-frame edge-to-edge 16:9 nocturnal architectural studio photograph in deep navy (`#0A0E1A`) and brushed obsidian slate. Wide vaulted trading hall of dark matte concrete and frosted glass monoliths receding toward a calm, low horizon. Keep the upper-center 55% of the frame calm, dark, and unobstructed for large white editorial display typography, with subtle mint (`#34E5C0`) and soft pink (`#F65FA9`) ambient reflections along the lower floor plane.

2. **Midground Grounded Subject (`z-mid`, `--background transparent --ref s1_scene_raw.png`):**
> Matching the exact camera elevation angle, deep navy lighting, and palette of the reference image: a sculptural dark obsidian glass trading plinth and subtle vertical data fins resting grounded along the lower-right third of the 16:9 frame, catching faint `#34E5C0` mint edge light. Keep its top silhouette below the lower 42% height so the upper-center open sightline stays completely empty and transparent. Crisp silhouette, dark ambient contact shadows, no white rim light, RGBA PNG.

3. **Near-Lens Foreground Frame (`z-near`, `--background transparent --ref s1_scene_raw.png`):**
> Matching the exact directional light and atmospheric haze of the reference image: close-up out-of-focus dark architectural glass fins and brushed anodized slate framing elements anchored strictly along the far left and bottom-left outer edges of the 16:9 frame, with a subtle `#F65FA9` pink edge reflection. Leave the remaining 75% of the frame completely empty and transparent so the background sightline and center title remain unobstructed. RGBA PNG.
