# Signal Monograph — Color System, WCAG Contrast & Typography

## 1. Dual-Polarity Surface Tokens

### 1.1 Light Mode — "Editorial Parchment" (Default Primary Canvas)
| Token | Hex | Variants / Usage |
|---|---|---|
| `bg.canvas` | **`#E7DECF`** | Default parchment (`#E8E0D2` warm, `#E9E2DA` clinical/science, `#DFD7C2` sand, `#EAE6E3` museum paper, `#D8D2CE` gallery stone) |
| `bg.surface` | `#FCFCFB` | Floating article cards, UI sheets, circular logo chips (`#F9F5F2` warm card, `#EFE8E7` light grid UI) |
| `bg.grid_line` | `#C9BDB2` | Drafting grid hairlines & ghost watermarks at `8–25%` alpha |
| `ink.primary` | **`#1B1A1D`** | Headlines, dark pills, highlighter-bar ink, icons (`#1E1B20`, `#0D090A`) |
| `ink.secondary` | `#27282C` | Secondary cards, dark diagram bars (`#373533`) |
| `ink.muted` | `#53504F` | Captions, axis labels, source notes, dashed connectors (`#706A68` large/decorative only) |

### 1.2 Dark Mode — "Obsidian Desk" (Hardware, 3D, Cinema & Tension Beats)
| Token | Hex | Variants / Usage |
|---|---|---|
| `bg.canvas` | **`#1E1F24`** | Primary matte obsidian (`#1B1A1D` deep, `#1E2226` cool slate for dev/terminal, `#1F1F1F` dossier noir) |
| `bg.void` | **`#08080C`** | Cinematic intertitles & high-tempo `dispatch` plates (`#030509` teal-black, `#0A0509` plum-black, `#0B0B0B`) |
| `bg.dusk` | `#191F4A` | `diorama` twilight aerospace sky (`#0D0C10` base, `#23274F` mid) |
| `bg.surface` | `#292628` | Elevated dark UI cards, terminal panels (`#2D2B2A`, `#2A2C2D`, `#171A1E`) |
| `border.subtle` | `#565659` | Card outlines, node rings (`#4A3E39`, `#312E3B`) |
| `ink.primary` | **`#F0EBE3`** | Warm off-white primary text (`#E6E0D5` slate mode, `#ECEEF3` dispatch cinema) |
| `ink.pure` | `#FCFCFB` | Small text inside dark caption pills & crisp UI glyphs |
| `ink.muted` | `#868488` | Secondary metadata, timestamps, dimmed inactive words (`#85818E`) |

## 2. Mode-Specific Single Accent Palette (Pick ONE per Film)

Keep overall frame saturation restrained (`0.10–0.20` for `parchment`, `0.07–0.32` for `dispatch`/`dossier`). One hero accent carries ≥90% of chromatic weight:

| Mode / Context | Primary Accent | Supporting Shade | Use Case |
|---|---|---|---|
| **Flagship (`parchment`)** | **`#DF702A`** (Signal Amber) | `#DD7A0D` (golden amber coins), `#D67E43` (terracotta terminal stroke), `#EF7933` (high-urgency wedge) | Default for all topics |
| **`dossier` (Investigative)** | **`#EEE22A`** (Hazard Yellow) | `#D6C343` / `#E4A91C` (newsprint marker sweep) | Maps, crime/disaster/mystery timelines |
| **`dispatch` (Editorial/Sci-Fi)** | **`#D80808`** / **`#B22B35`** (Editorial Crimson) | `#C3440A` (solar flare), `#FB5206` (vermilion UI), `#B46A08` (archival amber) | High-drama docs, redaction slashes, pushpins |
| **`diorama` (Tech/Blueprint)** | **`#077CD0`** (Blueprint Cyan) | `#1A6AEA` / `#3556A3` (selection box), `#E5AA48` (industrial data gold) | 3D sets, schematics, aerospace/infra scale |
| **Finance / Delta (Semantic)** | **`#288122`** / **`#4F9C49`** (Growth Green) | `#0B6D0B` (chart line), `#5C2633` / `#AE0302` (decline/stamp red) | Strictly semantic gain/loss indicators (<5% share unless finance film) |

## 3. Verified WCAG 2.1 Contrast Matrix

| Foreground | Background | Ratio | Rating | Mandatory Rule |
|---|---|---:|---|---|
| `#1B1A1D` | `#E8E0D2` | **13.22:1** | AAA | Primary light-mode ink |
| `#1E1B20` | `#E7DECF` | **12.77:1** | AAA | Primary light-mode ink |
| `#27282C` | `#E9E2DA` | **11.47:1** | AAA | Secondary light-mode ink |
| `#53504F` | `#DFD7C2` | **5.57:1** | AA | Muted body/labels on light paper |
| `#706A68` | `#E8E0D2` | **4.06:1** | AA Large | Subtle annotations only (`≥18pt` or decorative) |
| **`#DF702A`** | **`#E7DECF`** | **`2.43:1`** | **FAIL** | **NEVER small text on cream!** Giant bold display (`≥36px`), bars, circles, arrows, highlighter fills only |
| `#CD6A04` | `#E8E0D2` | **2.83:1** | **FAIL** | Same rule — display/graphic only |
| `#B85200` | `#E8E0D2` | **3.77:1** | AA Large | Fallback for smaller orange labels on cream |
| **`#1B1A1D`** | **`#DF702A`** | **`5.35:1`** | **AA** | **Signature highlighter bar:** dark ink ON orange sweep |
| `#030405` | `#CD6A04` | **5.53:1** | AA | Dark ink on golden-amber pill |
| `#FCFCFB` | `#DF702A` | **3.15:1** | AA Large | Bold giant pill labels only; prefer `#1B1A1D` on orange for small pills |
| `#F0EBE3` | `#1B1A1D` | **14.60:1** | AAA | Primary dark-mode ink |
| `#E6E0D5` | `#1E2226` | **12.19:1** | AAA | Primary dark-slate ink |
| `#868488` | `#1E1B20` | **4.60:1** | AA | Muted metadata on dark |
| `#DF702A` | `#1B1A1D` | **5.35:1** | AA | Orange text works cleanly on dark obsidian |
| `#DF702A` | `#1E2226` | **4.95:1** | AA | Orange text works cleanly on dark slate |
| `#D97635` | `#1B1A1D` | **5.44:1** | AA | Amber text on dark obsidian |

## 4. Installed Open-Source Font Stack

All 10 families (17 genuine TrueType files from `google/fonts`) are installed at `/home/antigravity/.local/share/fonts/signal-monograph/` and indexed by `fontconfig`:

| Family | Installed Weights / Styles | Editorial Role | Tracking / Leading |
|---|---|---|---|
| **`Inter`** | Variable `100–900` + Italic | Primary UI, editorial headlines, captions, mixed-weight phrases | `-0.03em` to `-0.04em` / `0.95–1.08` |
| **`Plus Jakarta Sans`** | Variable `200–800` + Italic | Warm geometric `parchment` titles & KPI readouts | `-0.03em` / `1.00–1.08` |
| **`Barlow Condensed`** | `600`, `700`, `800` | Tall heavy `dispatch` impact slams (`EINSTEIN`, `CERTAINTY`, `167`) | `-0.02em` / `0.90–0.98`, ALL-CAPS |
| **`Oswald`** | Variable `200–700` | Heavy stamps & archival headlines (`MAY 1946`, `MAXED OUT`) | `0.00em` to `+0.02em` / `0.95`, ALL-CAPS |
| **`Instrument Serif`** | Regular, Italic | Editorial serif contrast (`Einstein v/s Bohr`, tilted KPI numerals, math) | `-0.01em` / `1.02` |
| **`Playfair Display`** | Variable `400–900` + Italic | Broadsheet deck headlines & italic subheads | `-0.02em` / `1.05` |
| **`JetBrains Mono`** | Variable `100–800` | Tabular telemetry (`0.7277`), dates, timecodes, terminal logs, filenames | `0.00em` / `1.20`, `tabular-nums` |
| **`Caveat`** | Variable `400–700` | Handwritten Polaroid annotations (`Tom Mueller`, `how exactly?`) | `0.00em` / `1.05` |
| **`UnifrakturMaguntia`** | Book (Regular) | Artifact-only broadsheet newspaper masthead (*The Daily Chronicle*) | `0.00em` / `1.00` |
| **`Silkscreen`** | Regular, Bold | Optional `retro-dev` sub-mode display headers (`SKILLS`, `GEMINI`) | `+0.02em` / `1.05`, ALL-CAPS |

## 5. Signature Typography Treatments

- **Mixed-Weight Conversational Lowercase (`parchment`):** Regular/Medium (`400–500`) connector words + SemiBold/Bold (`600–700`) anchor nouns (`to **merge**`, `finally **shrinking.**`).
- **Two-Tone Opacity Emphasis (`dispatch`):** Inactive word muted (`#85818E` / `#A39B96`), active word full ink (`#0D090A` / `#ECEEF3`).
- **Single-Keyword Color Flip:** Only **1–3 focal words** per title cluster flip to the film's accent hue.
- **Highlighter Marker Wipe:** Solid/semi-opaque rectangle sweeping L→R behind dark `#1B1A1D` headline text on paper news cards (`0–2px` corner radius).
- **Staggered Stair-Step Lockups:** Short phrases broken into 3–5 indented micro-lines synchronized word-by-word to VO.
- **Depth-Masked Hero Type:** Giant condensed year/name placed cleanly behind a subject cutout (`1964`, `I'm Yash`).
- **Terminal Cursor Block:** Inline `█` cursor flash on prompt/end frames (`and █`, `Ask█`).

## 6. Caption Specifications (Strict — Never Karaoke Boxes)

| Sub-Mode / Aspect | Container & Style | Position (Safe Zone) | Rules |
|---|---|---|---|
| **`parchment` / `dossier` (`9:16`)** | Solid matte-black pill `#1B1A1D`, `#FCFCFB` `Inter` 500, `padding: 2px 7px`, `radius: 3px` | Centered horizontally, **`y = 80–85%`** (above Reels/Shorts bottom chrome; alt `y = 66–72%` for `dossier`) | `1–3 words` per beat, zero outline stroke, zero emoji |
| **`dispatch` (`16:9` / `2:1`)** | **Bare floating text** (no box!), `#ECEEF3` on dark / `#0D090A` on paper, tiny subtle soft shadow over busy plates | Dead-center optical zone (`40%×30%`) during rapid bursts (`>45 cpm`), or lower-center `y = 88–92%` on calm plates | `1–4 words` max, tight tracking `-0.03em` to `-0.05em` |
| **`diorama` (`9:16`)** | Clean sans caption with active keyword wrapped in **`#3556A3` thin stroke box + 4 hollow white corner anchor nodes** | Top band (`y = 12–24%`) keeping middle 3D world and bottom host clear | Highlights 1 noun/metric per beat |
