# Signal Monograph v2 — Unified Style DNA Specification

Synthesized across **30 unique reference MP4 clips** (31 files, 1 byte-identical duplicate, `254,229,141` B total, `1,687.83 s` / `28.13 min` unique runtime, **12 creators**), upgraded in **v2.0.0** to **Hybrid Real Stock + Nano Banana + BGM/SFX + High-Energy Motion Graphics**.

## 1. Empirical Corpus Baseline (`summary.md`)

| Metric | N | Min | P25 | Median | P75 | Max |
|---|---:|---:|---:|---:|---:|---:|
| Duration (s) | 30 | 12.10 | 37.96 | 55.92 | 75.47 | 119.49 |
| Cuts / min | 30 | 0.0 | 8.8 | 19.8 | 42.3 | 90.7 |
| Avg shot (s) | 30 | 0.65 | 1.39 | 2.86 | 5.96 | 20.73 |
| Median shot (s) | 30 | 0.53 | 1.03 | 1.67 | 2.37 | 14.97 |
| Luminance mean (0–1) | 30 | 0.110 | 0.227 | 0.345 | 0.484 | 0.851 |
| Saturation mean (0–1) | 30 | 0.043 | 0.143 | 0.242 | 0.441 | 0.807 |
| Contrast std (0–1) | 30 | 0.135 | 0.169 | 0.190 | 0.201 | 0.242 |
| Motion mean (%w/step) | 30 | 0.719 | 1.284 | 1.579 | 1.910 | 2.771 |
| Motion P90 (%w/step) | 30 | 1.706 | 2.226 | 2.652 | 3.711 | 5.380 |
| Motion spikes / min | 30 | 2.8 | 7.0 | 11.8 | 24.1 | 56.2 |
| Audio LUFS | 30 | -14.80 | -14.30 | -14.25 | -14.10 | -14.00 |
| Audio Peak (dBTP/dBFS) | 30 | -2.90 | -0.88 | -0.45 | +0.60 | +2.30 |
| Audio BPM | 30 | 85.2 | 105.7 | 117.2 | 125.0 | 170.5 |
| Spectral Centroid (Hz) | 30 | 1219 | 1488 | 1669 | 1865 | 2147 |
| Speech Ratio (0–1) | 30 | 0.44 | 0.93 | 0.97 | 0.99 | 1.00 |

**Format distribution:** `9:16` (16), `16:9` (11), `4:3` (2), `2:1` (1).  
**Frame rates:** `30 fps` (16), `24 fps` (9), `25 fps` (4), `23.976 fps` (1).

## 2. Core Design Thesis (v2 Hybrid Upgrade)

Every creator in this corpus shares one unifying craft philosophy: **real-world tactile editorial artifacts colliding with crisp digital precision**, disciplined by **dual-polarity studio grounds** (warm parchment / museum paper ↔ matte obsidian / twilight slate), **one surgical chromatic accent per film**, **kinetic layered motion**, and **relentless beat-synced BGM + Foley storytelling mastered at `-14.0 LUFS`**.

In **v2.0.0**, Signal Monograph moves beyond pure-code vector slides to four mandatory pillars:

1. **Real Free-Internet Stock Media First:** Real archival/editorial B-roll videos and photographs sourced watermark-free via `/home/antigravity/.agents/skills/signal-monograph/scripts/fetch_stock.py` (Wikimedia Commons, Internet Archive, NASA, CC0 open web; optional Pexels/Pixabay/Unsplash when API keys exist) with `CREDITS.json` provenance (`references/media-and-sourcing.md`).
2. **Nano Banana (`generate_image`) Bespoke Plates:** When free stock lacks the exact shot or mood, generate crisp **zero-baked-text** stills with Nano Banana (`generate_image`) and animate them into cinematic video beats (`fetch_stock.py animate-still`, Ken Burns push/pull, 2.5D parallax, whip-pan, Z-depth blur rack, strobe plate).
3. **Mandatory BGM + Layered Foley/SFX:** Every film carries a sub-mode-matched textured BGM bed (`/home/antigravity/.local/share/signal-monograph/audio/bgm/`, sidechain-ducked `-18` to `-22 dB` under VO) plus synced Foley/SFX (`/home/antigravity/.local/share/signal-monograph/audio/sfx/`) on every visual cut, marker wipe, stamp slam, whoosh, shutter strobe, riser, and reveal — reproduced via `scripts/build_audio_assets.py`.
4. **High-Energy Motion Graphics Bar:** Never ship static vector slides! Layer continuous camera pushes/whip-pans, Z-depth blur racks, kinetic type slams, highlighter wipes, center-lock graphic match cuts, wave-based archival strobe bursts, stamp slams with camera shake, halftone dot wipes, CRT/glitch slices, motion-tracked callout boxes & dashed connector nodes, and 3D/isometric parallax (`diorama`) — delivering a **fresh visual beat every `1.2–2.5 s`**.

## 3. Four Operational Sub-Modes

| Sub-Mode | Best For | Primary Source Lineage | Canvas & Accent | Aspect & FPS | Pacing Signature |
|---|---|---|---|---|---|
| **`parchment`** *(Flagship Default)* | Tech/AI/SaaS explainers, business case studies, product & bio stories | `saasflash` (×10), `mosycreate` editorial (`021658542`), `itswylvo` launch (`133605721`) | Cream `#E7DECF`/`#E9E2DA` ↔ Obsidian `#1E1F24`/`#1E2226` + Signal Amber **`#DF702A`** | `9:16` or `16:9`, `24–30 fps` | `2–26 cpm`, `14–30` spikes/min continuous canvas pans, real-media Polaroids/cutouts, progressive node builds, highlighter wipes |
| **`dispatch`** | High-tempo archival docs, science/history essays, founder/AI cinema | `metromedia.house` (×3), `orgn.media`, `usvchq`, `tminusonelabs`, `dopemotionzone`, `itswylvo` (`133602903`), `creativeslice7` | Deep void `#08080C`/`#030509` ↔ Museum paper `#EAE6E3` + Crimson **`#D80808`/`#B22B35`** (or Amber `#B46A08` / Emerald `#288122`) | `16:9` (opt. `4:3`, `2:1`), `24–25 fps` | Wave-based `40–70 cpm`: `0.25–0.45 s` stock/Nano Banana strobe bursts → `1.2–2.2 s` plates → `3–5 s` holds |
| **`dossier`** | Forensic investigations, unsolved mysteries, news/timeline breakdowns | `earn.edits` (×3) | Charcoal `#1F1F1F` + Paper `#DAD9D4` + halftone maps + Hazard Yellow **`#EEE22A`** | `9:16` or `16:9`, `30 fps` | `18–21 cpm` clause-synced cuts, archival photos/clips, paper-flash resets, map arcs, highlighter ink draws |
| **`diorama`** | Spatial mega-projects, 3D hardware teardowns, factory/orbital scale | `vadimvisuals` (×4), `speedy_devv` | Twilight navy `#0D0C10`/`#191F4A` or tactile tabletop + Blueprint Cyan **`#077CD0`** / Data Gold **`#E5AA48`** | `9:16` or `16:9`, `30 fps` | `0–16 cpm` persistent 3D/2.5D parallax world, `20–56` spikes/min via hero swaps, loupes, rising 3D bars |

*(Optional specialty variants inside `parchment`/`dispatch`: `retro-dev` using `Silkscreen` + `JetBrains Mono` on `#1E2226` slate with `#D67E43` terminal borders, inspired by `saasflash_023148351`; `fintech-launch` with glassmorphic dark cards and `#4F9C49` / `#AE0302` semantic deltas, inspired by `mosycreate_021713625`.)*

## 4. Signature Visual & Surface Vocabulary

- **Tactile Paper & Drafting Grids:** Square graph-paper grid at `4–8%` opacity on parchment (`#C9BDB2`), soft diagonal gobo window-blind sunlight shafts, subtle `3–6%` analog film/paper grain, radial vignette framing every plate.
- **Treated Real Stock & Nano Banana B-Roll:** Full-bleed graded footage (`prep-video`: desat/B&W, high-contrast obsidian, or warm parchment tint), split-screen B-roll panels, and animated zero-text Nano Banana stills (`animate-still`) — always paired with vector overlays, never raw ungraded stock dumps.
- **Ghost Watermark Typography / Marks:** Oversized background glyphs (`?`, key noun, year, or logo knot) at `8–15%` opacity behind hero objects.
- **Cutouts & Anchors:** Desaturated B&W halftone/matte photo cutouts (real stock or Nano Banana) placed over a solid `#DF702A` circle anchor, white-rimmed circular badge, or die-cut white outline sticker; optional black label/censor bar over eyes for editorial satire.
- **Primary-Source Receipts:** Stacked slightly-tilted (`±2°` to `±6°`) white news/filing cards with soft drop shadows (`0 12px 32px rgba(0,0,0,0.18)`), **peripheral Z-depth Gaussian blur** focusing only the quoted sentence, and left-to-right highlighter wipes (`#DF702A` or `#EEE22A`) beneath dark ink.
- **Annotations & Connectors:** Thin `1.5–2 px` dashed orthogonal/curved connector lines, curved hand-drawn accent pointer arrows, motion-tracked callout boxes, corner viewfinder L-brackets (`creativeslice7` / `mosycreate`), 4 fiducial corner squares (`metromedia.house`), red rubber stamps, and Polaroid pin-ups with `Caveat` handwriting.
- **Optical & Analog Accents (sparingly):** Halftone Ben-Day dot fields on maps/irises, subtle CRT scanlines / horizontal glitch slice (`orgn.media`), pixel-block censor de-blur (`metromedia.house`), radial spotlight stages (`vadimvisuals`).
- **Branded Closer:** Clean `1–2 s` minimal cream/obsidian card with centered 4-point accent sparkle/mark + lowercase wordmark (no bloated *"Like & subscribe!"* outro).

## 5. Explicit Source Artifact Exclusions (DO NOT COPY)

Visual inspection caught several accidental recording/export flaws in the reference corpus. **Never replicate any of these:**

1. **`vadimvisuals` laptop bezel & dark room framing** — All 4 clips are phone-filmed off a MacBook screen (`~45–50%` dead black room/keyboard). Always render clean native full-bleed `16:9` or `9:16`.
2. **`earn.edits` After Effects promo outros** — Final `3.5–7.7 s` of all 3 clips display `Earnedits.Demo.aep` / `EarnEdits.com` template-store ads. Never append marketplace UI outros unless explicitly requested.
3. **`mosycreate_021658542` baked 4:3 black letterbox bars** — Render native aspect ratio (`16:9`, `9:16`, `4:3`, or `2:1`) with zero baked black bars.
4. **AI-baked / rasterized text typos** — Source clips contain visible typos (`"Sony Maciva"`, `"Sony Triniton"` in `vadimvisuals`; `"cutomers"`, `"1 years"`, `"Untill........"` in `saasflash`). **100% of text must be vector-rendered and proofread — including on top of Nano Banana plates.**
5. **Inter-sample true-peak clipping (`> 0.0 dBTP`)** — 4/10 `saasflash`, 5/10 editorial, and 3/3 `earn.edits` clips overshoot `0 dBTP` (up to **`+2.3 dBTP`**!). Always brickwall-limit to **`-1.0 dBTP`**.
6. **Raw screen-recording chrome & stock watermarks** — Do not leave unintended browser tabs, YouTube playback bars, or preview watermarks/logos on stock assets.
