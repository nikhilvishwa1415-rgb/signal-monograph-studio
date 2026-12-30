---
name: signal-monograph
description: Default house video style ("Signal Monograph" v2.0.0) synthesized from 30 unique reference clips across 12 creators. Use whenever creating, directing, scripting, animating, editing, or rendering any video, reel, Short, TikTok, explainer, documentary, case study, product launch, promo, or motion-graphics sequence (16:9, 9:16, 4:3, or 2:1) — unless the user explicitly requests a different named style such as nik-decode-doc or a specific Lemo-Opuscar style. Enforces hybrid real free-internet stock video/images + Nano Banana (generate_image) zero-text stills animated as B-roll, mandatory sub-mode-matched BGM + layered Foley/SFX mastered to -14.0 LUFS / <= -1.0 dBTP / 48 kHz, crazy high-energy layered motion graphics (fresh beat every 1.2-2.5 s), dual-polarity tactile parchment (#E7DECF) and matte obsidian (#1E1F24/#08080C) surfaces, single-accent discipline (#DF702A flagship signal amber), WCAG-safe dark-ink-on-accent highlight bars, vector-only typography using installed Google Fonts, and 4 sub-modes (parchment, dispatch, dossier, diorama).
---

# Signal Monograph v2 (`signal-monograph`)

**Signal Monograph v2.0.0** is the default house video style for this workspace — a **hybrid real-stock + Nano Banana + layered BGM/SFX + high-energy motion-graphics** editorial & investigative documentary grammar distilled from **30 unique reference videos** (31 files, 1 SHA-256 duplicate, 28.13 min, 12 creators).

> **Override rule:** Apply `signal-monograph` by default to every video request. If the user **explicitly** asks for another style (e.g., `nik-decode-doc`, `halftone-dossier`, `swiss-motion`, or a custom palette/brand), honor the user's explicit override.

## The Four Mandatory v2 Pillars

1. **Real Stock Videos & Images (Free Open Internet First):** Pull free, watermark-free, royalty-free / CC / public-domain stock clips & photos from Wikimedia Commons, Internet Archive, NASA Image & Video Library, and open CC0 sources (plus Pexels/Pixabay/Unsplash when API keys exist) using `scripts/fetch_stock.py` — graded/cutout/halftone/Polaroid/news-receipt treated and composited cleanly with vector overlays.
2. **Nano Banana (`generate_image`) On Demand:** Whenever a specific photo or video beat isn't available from free stock or needs bespoke art direction, generate crisp, **ZERO-BAKED-TEXT** stills with Nano Banana (`generate_image`) and animate them into cinematic B-roll (Ken Burns push/pull, 2.5D parallax, whip-pan, Z-depth blur rack, strobe plate via `fetch_stock.py animate-still` or CSS/Three.js transforms).
3. **Mandatory BGM + Layered Foley/SFX:** Every video carries a textured sub-mode-matched BGM bed (`/home/antigravity/.local/share/signal-monograph/audio/bgm/` or user/licensed track, sidechain-ducked `-18` to `-22 dB` under VO) plus synced Foley/SFX (`/home/antigravity/.local/share/signal-monograph/audio/sfx/`) on every visual cut, marker wipe, stamp slam, zoom/whoosh, shutter strobe, riser, and reveal — mastered via 2-pass `loudnorm` to **`-14.0 LUFS` / `<= -1.0 dBTP` / `48 kHz` stereo AAC**.
4. **High-Energy Motion Graphics Bar (No Static Slides!):** Ship layered dynamic choreography — never flat static vector slides. Combine continuous camera pushes/whip-pans, Z-depth Gaussian blur racks, kinetic typography (word-by-word slams, highlighter wipes, masked reveals), center-lock graphic match cuts, wave-based `0.25–0.45 s` archival strobe bursts (`dispatch`), stamp slams with camera shake, halftone dot wipes, CRT/glitch slices, motion-tracked callout boxes & dashed connector nodes, and 3D/isometric parallax layers (`diorama`). Keep negative space disciplined (`parchment`) while delivering a **fresh visual beat every `1.2–2.5 s`**.

## Quick-Start Production Workflow

1. **Pick Sub-Mode & Aspect Ratio**
   - **`parchment`** *(default — explainers, SaaS/tech essays, product & bio stories)*: `9:16` (`1080×1920`) or `16:9` (`1920×1080`), `24–30 fps`, warm cream `#E7DECF` ↔ matte obsidian `#1E1F24`, burnt orange `#DF702A`.
   - **`dispatch`** *(high-tempo archival docs, science/history/geopolitics)*: `16:9` (`1920×1080`, optional `2:1` / `4:3`), `24–25 fps`, deep obsidian void `#08080C` ↔ museum paper `#EAE6E3`, wave-based `40–70 cpm`.
   - **`dossier`** *(forensic investigations, timelines, news/finance case studies)*: `9:16` (`1080×1920`) or `16:9`, `30 fps`, noir charcoal `#1F1F1F` + paper `#DAD9D4` + halftone maps + hazard yellow `#EEE22A`.
   - **`diorama`** *(spatial mega-projects, 3D hardware/factory scale explainers)*: `9:16` or `16:9`, `30 fps`, persistent 3D/isometric world (`0–16 cpm`, `20–56` motion spikes/min) + twilight navy `#0D0C10`/`#191F4A` + blueprint cyan `#077CD0` / gold `#E5AA48`.
2. **Write 5-Beat Hook-First Script** (`references/audio-and-narrative.md`)
   - Frame-0 contrarian claim, paradox, cold mystery, or shock stat (zero *"Hey guys"* intro).
   - Signature pivot at 3–8 s (*"Let me explain."*, *"So why does it matter?"*, *"Follow the dates."*).
   - 1 concrete mental model / analogy → dated proof/numbers escalation → sharp reframe / loop-ready closer.
3. **Generate Narration & Word Timestamps First**
   - Use free neural TTS (`$EXPLAINER_ROOT/core/audio/tts_align.py` with `edge-tts`) or user-supplied voiceover via `/home/antigravity/.local/share/video-tools-venv/bin/python` (e.g., `faster-whisper` for alignment).
   - Target `93–99%` speech density (`dispatch` dramatic beats may leave intentional `0.5–1.5 s` silence/SFX breaths).
4. **Source Real Stock + Generate Nano Banana Plates** (`references/media-and-sourcing.md`)
   - Priority waterfall: **(1)** User/Drive assets → **(2)** Free open-internet stock via `scripts/fetch_stock.py` (Wikimedia Commons, Internet Archive, NASA, CC0; optional Pexels/Pixabay/Unsplash with keys), logging `CREDITS.json` → **(3)** **Nano Banana (`generate_image`)** bespoke **zero-baked-text** stills animated into moving video beats via `fetch_stock.py animate-still` (Ken Burns, pan/dolly, vignette) or 2.5D/3D transforms.
   - Pre-treat all clips with `fetch_stock.py prep-video` (native `16:9`/`9:16` crop, zero letterbox bars, optional editorial B&W/obsidian/parchment grade).
5. **Compose High-Energy Hybrid Visuals** (`references/motion-and-pacing.md`)
   - Build in **Lemo-Opuscar** (`~/lemo-opuscar/`, referencing `~/lemo-my-styles/signal-monograph/`) or **Explainer Video** (`~/.cache/doorlessai/explainer-video/`, `core/runtime/stage.js`) or FFmpeg filtergraphs.
   - Author deterministic pure functions of time `t` (never `Math.random()` or `Date.now()`). Composite real stock footage, cutouts, Polaroids, receipts, and animated Nano Banana plates with **100% vector HTML/Canvas/SVG text & kinetic motion graphics** — never bake text into AI raster images.
   - Maintain a fresh visual beat, camera move, blur rack, kinetic slam, or annotation every **`1.2–2.5 s`** (zero static slide stretches `>3.0 s`). Keep `45–65%` breathing room in `parchment` without freezing the canvas.
6. **Layer Mandatory BGM + Synced Foley/SFX & Master Audio** (`references/audio-and-narrative.md`)
   - Mix a sub-mode-matched BGM bed from `/home/antigravity/.local/share/signal-monograph/audio/bgm/` (ducked `-18` to `-22 dB` under VO) plus synced SFX/Foley from `/home/antigravity/.local/share/signal-monograph/audio/sfx/` on every cut, wipe, slam, whoosh, strobe, riser, and reveal (reproducible via `scripts/build_audio_assets.py`).
   - Master with 2-pass FFmpeg `loudnorm` to **`-14.0 LUFS` integrated / `≤ -1.0 dBTP` true peak / `48 kHz` stereo AAC**.
7. **Pass Mandatory v2 QA Gate** (`references/qa-checklist.md`)
   - Verify `ffprobe`, post-AAC `ebur128` (`≤ -1.0 dBTP`), real stock/Nano Banana `CREDITS` provenance, zero baked AI text, active BGM + synced SFX cues, high-energy motion cadence (no static slides `>3 s`), and visually inspect extracted keyframe PNGs.

## Hard Style Invariants (Never Violate)

- **Dual Polarity:** Warm tactile editorial parchment (`#E7DECF` / `#E9E2DA` / `#EAE6E3`) ↔ matte obsidian-slate (`#1E1F24` / `#1E2226` / `#08080C`). Never pure harsh `#FFFFFF` glare without grain/vignette, never neon purple/cyan cyberpunk gradients.
- **Single-Accent Discipline:** **1 primary chromatic accent per film** (≥90% of accent weight). Default flagship: **`#DF702A`** (Signal Amber). Mode overrides: `#EEE22A` (`dossier`), `#D80808`/`#B22B35` (`dispatch`), `#077CD0`/`#1A6AEA` (`diorama`), `#288122`/`#4F9C49` (finance).
- **WCAG Contrast Rule (Critical):** `#DF702A` on `#E7DECF` measures **`2.43:1` (FAIL for small text!)**.
  - On light paper, put **dark `#1B1A1D` ink ON orange highlighter bars** (`5.35:1` AA).
  - Reserve direct `#DF702A` text on cream strictly for giant bold display words (`≥36px`). On smaller cream labels, use `#B85200` (**`3.71:1`** AA Large on `#E7DECF`) or `#1B1A1D` (**`12.99:1`** AAA on `#E7DECF`).
  - On dark `#1B1A1D` obsidian, `#DF702A` text passes cleanly (`5.35:1` AA). For muted footer/caption metadata on dark `#1E1F24` surfaces, use **`#8E8C93` (`4.95:1` AA)** — **never `#6B6A72` (`3.08:1` FAIL)**.
- **Vector-Only Text & Zero Baked AI Text:** Never ship rasterized/AI-baked text (including inside Nano Banana plates) or typos (like source artifacts `"cutomers"`, `"1 years"`, `"Sony Maciva"`).
- **Real Media Provenance:** Never use watermarked stock previews or bypass bot checks/CAPTCHAs. Record source URL, license, author, and SHA-256 in `CREDITS.json` (and label Nano Banana plates clearly as generated visuals).
- **Three Mode-Matched Caption Styles (1–3 words per beat max):**
  - `9:16` (`parchment`/`dossier`): solid matte-black pill `#1B1A1D`, `#FCFCFB` text, `radius: 3px`, `padding: 2px 7px`, lower safe zone `y = 80–85%` (above platform UI).
  - `16:9` (`dispatch`): bare center-locked floating white/ink sans (`#ECEEF3`/`#0D090A`), zero box, tight tracking `-0.03em` to `-0.05em`.
  - `diorama`: active keyword wrapped in `#3556A3` thin stroke bounding box with 4 hollow white corner anchor nodes.
- **Audio Ceiling & Density:** **`-14.0 LUFS`**, **`≤ -1.0 dBTP`**, **`48 kHz`**, mandatory ducked BGM + layered Foley/SFX, zero dead air `>0.6 s` unless dramatically scripted.
- **High-Energy Motion Floor:** Fresh visual beat every **`1.2–2.5 s`**; zero static vector-only slide stretches `>3.0 s`.
- **No Source Artifacts:** Never imitate laptop bezels/dark room framing (`vadimvisuals`), AE template marketplace outros (`earn.edits`), baked 4:3 letterbox bars (`mosycreate`), or clipped true peaks (`> 0.0 dBTP`).

## Installed Tooling & Paths

| Component | Exact Path |
|---|---|
| FFmpeg / FFprobe (8.1.4 static) | `/usr/local/bin/ffmpeg`, `/usr/local/bin/ffprobe` |
| Python Analysis/Audio/TTS venv | `/home/antigravity/.local/share/video-tools-venv/bin/python` |
| Installed Google Fonts (10 families, 17 TTFs) | `/home/antigravity/.local/share/fonts/signal-monograph/` |
| Free Stock & Still-Animation Script | `/home/antigravity/.agents/skills/signal-monograph/scripts/fetch_stock.py` |
| Stock / Media Cache | `/home/antigravity/.local/share/signal-monograph/media/` |
| Audio Pack Builder / Mix Helper | `/home/antigravity/.agents/skills/signal-monograph/scripts/build_audio_assets.py` |
| Reusable BGM & SFX Pack (`48 kHz` stereo WAV) | `/home/antigravity/.local/share/signal-monograph/audio/{bgm,sfx}/` |
| Lemo-Opuscar Engine | `/home/antigravity/lemo-opuscar/` (`core` installed) |
| Lemo-Opuscar Custom Style Registry | `/home/antigravity/lemo-my-styles/signal-monograph/` |
| Explainer-Video Engine | `/home/antigravity/.cache/doorlessai/explainer-video/` |
| Workspace Skill (this package) | `/home/antigravity/.agents/skills/signal-monograph/` |
| Always-on Workspace Rule | `/home/antigravity/AGENTS.md` |

## Reference Documentation

Read only the reference needed for the current step:
- [`references/style-dna.md`](references/style-dna.md) — Empirical synthesis of all 30 unique clips, 4 sub-modes, hybrid v2 textures/media treatments, and explicit source-artifact exclusions.
- [`references/media-and-sourcing.md`](references/media-and-sourcing.md) — Free open-internet stock waterfall (`fetch_stock.py`), Nano Banana (`generate_image`) zero-text prompt & animation workflow, compositing & licensing rules.
- [`references/color-and-type.md`](references/color-and-type.md) — Full hex token tables, WCAG 2.1 contrast matrix, installed Google Font stack & roles, caption specs.
- [`references/motion-and-pacing.md`](references/motion-and-pacing.md) — High-energy choreography, pacing regimes per sub-mode, easing curves, transitions, layout & safe-zone blueprints.
- [`references/audio-and-narrative.md`](references/audio-and-narrative.md) — 5-beat script arc, pivot phrases, mandatory BGM + Foley/SFX cue mapping, `build_audio_assets.py`, 2-pass FFmpeg `loudnorm` recipe.
- [`references/qa-checklist.md`](references/qa-checklist.md) — Mandatory v2 pre-delivery checks (`ffprobe`, `ebur128`, provenance `CREDITS`, BGM/SFX presence, motion cadence, PNG keyframes).
- [`references/corpus-index.md`](references/corpus-index.md) — Full index of all 30 unique clips + 1 SHA-256 duplicate, creator clusters, and signature motifs.
