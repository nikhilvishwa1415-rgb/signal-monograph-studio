# Signal Monograph v2 — Style Prompt

Version: `2.0.0`  
Made from a blank page; techniques from Halftone Dossier (`halftone-dossier`) in Lemo-Opuscar.

> Hybrid real-stock + Nano Banana (`generate_image`) + BGM/SFX + high-energy editorial motion graphics and investigative documentary grammar: warm cream parchment paired with matte obsidian-slate voids, disciplined around one signal-amber accent (`#DF702A`), crisp vector-only typography, halftone/grid/gobo print depth, relentless `1.2–2.5 s` visual beats, and `-14.0 LUFS` hook-led audio.
> Synthesized from 30 unique reference clips across 12 creators (`~/.agents/skills/signal-monograph/references/corpus-index.md`). Grammar only — never imitate capture artifacts (laptop bezels, AE promo outros, letterbox bars, stock watermarks, or AI-baked typos).

## 1. Essence, and what it is not

- **Hybrid real-media + bespoke plates (v2):** Real free-internet stock footage & archival photos (Wikimedia Commons, Internet Archive, NASA, CC0; optional Pexels/Pixabay/Unsplash when keyed) via `scripts/fetch_stock.py`, augmented on demand by crisp **zero-baked-text Nano Banana (`generate_image`)** stills animated into cinematic B-roll — never flat vector-only slide decks.
- **Dual-polarity studio world:** Warm tactile editorial parchment (`#E7DECF` / `#E9E2DA` / `#EAE6E3`) alternating intentionally with matte obsidian-slate (`#1E1F24` / `#1E2226` / `#08080C`).
- **One surgical accent per film:** Flagship **`#DF702A`** (Signal Amber) carries ≥90% of chromatic weight. Sub-mode single accents: `#EEE22A` (`dossier`), `#D80808`/`#B22B35` (`dispatch`), `#077CD0`/`#E5AA48` (`diorama`), `#288122`/`#4F9C49` (finance deltas only).
- **High-energy editorial craft:** Subtle drafting grids, gobo sunlight streaks, paper/film grain, halftone dot fields, graded B&W cutouts, dashed orthogonal connectors, motion-tracked callout boxes, kinetic type slams, and floating UI/article cards with Z-depth blur.
- **One dominant hero idea per beat:** Disciplined negative space (`45–65%` open canvas in `parchment`), zero dashboard clutter, **a fresh visual beat, camera move, or annotation every `1.2–2.5 s`**.
- **Mandatory soundscape:** Textured sub-mode-matched BGM bed (`/home/antigravity/.local/share/signal-monograph/audio/bgm/`, ducked `-18` to `-22 dB` under VO) plus synced Foley/SFX (`/home/antigravity/.local/share/signal-monograph/audio/sfx/`) on every visual cut, wipe, slam, whoosh, strobe, riser, and reveal.

Not static vector slides, not neon cyberpunk SaaS, not thick-outlined TikTok karaoke captions, not comic halftone-pop-art across every pixel (halftones are accents on maps/irises/cutouts, not mandatory wallpaper), and not pure rigid Swiss white-only posters (editorial photography, animated stock clips, and tactile depth are core).

## 2. Materials & rendering

- **Surface layer:** Flat matte parchment or obsidian base with faint square drafting grid (`4–8%` alpha), subtle analog grain (`3–6%` opacity), radial vignette, and optional diagonal gobo window-blind shadows across light paper scenes.
- **Treated real stock & Nano Banana plates:** Watermark-free stock videos/photos pulled via `~/.agents/skills/signal-monograph/scripts/fetch_stock.py` (logging `CREDITS.json`) and pre-treated with `prep-video` (native full-bleed crop, zero letterbox bars, optional desat/B&W, high-contrast obsidian, or warm parchment tint). Missing beats use **zero-baked-text** Nano Banana (`generate_image`) stills animated via `fetch_stock.py animate-still` (Ken Burns, pan, dolly, vignette) or 2.5D/3D parallax.
- **Floating cards & primary-source receipts:** Crisp white (`#FCFCFB`) or matte charcoal (`#292628`) rounded cards (`8–16 px`), ambient drop shadow (`0 12px 32px rgba(0,0,0,0.18)`), slight tilt (`±2°` to `±6°`), and optional peripheral Z-depth blur isolating one quoted headline line.
- **Cutouts & anchors:** Desaturated B&W portraits/objects over solid `#DF702A` circle anchors, white-rimmed circular badges, or thin white die-cut outlines.
- **Halftones & optical accents (sparingly):** Ben-Day dot fields (`step ≥ 14–22 px` at 1080p to prevent moiré) for maps, iris wipes, or archival portraits; faint CRT scanlines / horizontal glitch slice / pixel-block de-blur reveals on `dispatch` beats.
- **Annotations:** Thin `1.5–2 px` dashed orthogonal/curved connector lines, curved hand-drawn accent pointer arrows, motion-tracked callout boxes, corner viewfinder L-brackets, 4 square fiducial markers, and matte rubber stamps (`±10°`).
- **Four sub-modes:** `parchment` (default explainers), `dispatch` (high-tempo archival docs), `dossier` (forensic maps/timelines), `diorama` (persistent 3D/2.5D isometric scale worlds).

## 3. Colour logic

- **Light canvas (`parchment`):** `#E7DECF` default (`#E9E2DA` science, `#DFD7C2` sand, `#EAE6E3` museum paper, `#D8D2CE` stone), `#FCFCFB` elevated cards, `#1B1A1D` primary ink (**`12.99:1` AAA** on `#E7DECF`; `13.22:1` on `#E8E0D2`), `#53504F` muted ink (`5.57:1` AA on `#DFD7C2`).
- **Dark canvas (`obsidian`):** `#1E1F24` matte obsidian (`#1E2226` slate, `#1F1F1F` dossier noir, `#08080C` dispatch void, `#191F4A` diorama dusk), `#F0EBE3` / `#ECEEF3` primary ink (`14.60:1` AAA on `#1B1A1D`), **`#8E8C93`** muted metadata/footers/captions (**`4.95:1` AA** on `#1E1F24` — avoid `#6B6A72` `3.08:1` fail; `#868488` is `4.60:1` on `#1E1B20`).
- **Single hero accent:** `#DF702A` (with amber `#DD7A0D`, terracotta `#D67E43`, signal `#EF7933` shifts).
- **Critical WCAG rule:** `#DF702A` directly on `#E7DECF` measures **`2.43:1` (FAIL for small text)**.
  - Put **dark `#1B1A1D` ink ON `#DF702A` highlighter bars** (`5.35:1` AA).
  - Reserve direct `#DF702A` text on cream for giant bold display (`≥36px`). For smaller orange labels on cream use `#B85200` (**`3.71:1` AA Large on `#E7DECF`**; `3.77:1` on `#E8E0D2`).
  - On dark `#1B1A1D` / `#1E2226`, `#DF702A` passes cleanly (`5.35:1` / `4.95:1` AA).
- Overall saturation stays controlled (`0.10–0.20` in `parchment`; `0.07–0.32` in `dispatch`/`dossier`).

## 4. Type & subtitles

All 10 open-source TTF families live in `/home/antigravity/.local/share/fonts/signal-monograph/`:

- **Primary Sans (`Inter`, `Plus Jakarta Sans`):** Lowercase / sentence-case conversational authority, tight tracking (`-0.03em` to `-0.04em`), tight leading (`0.95–1.08`), mixed-weight emphasis (`400–500` connectors + `600–700` anchor nouns).
- **Condensed Impact (`Barlow Condensed` 600–800, `Oswald`):** Tall ALL-CAPS `dispatch` word slams and rubber stamps.
- **Editorial Serif (`Instrument Serif`, `Playfair Display`):** Regular/italic contrast for broadsheet decks, math proofs, and historical callouts.
- **Telemetry / Terminal (`JetBrains Mono`):** `tabular-nums` counters, dates, filenames, and timecodes.
- **Specialty accents:** `Caveat` (Polaroid handwriting), `UnifrakturMaguntia` (broadsheet masthead artifact only), `Silkscreen` (optional `retro-dev` sub-mode only).
- **100% vector text only:** Preload fonts before layout; never bake text into AI/Nano Banana raster images; zero typos.
- **Captions (strictly 1–3 words/beat, no karaoke boxes):**
  - `9:16` (`parchment`/`dossier`): matte-black pill (`#1B1A1D`, `#FCFCFB` text, `padding: 2px 7px`, `radius: 3px`) at `y = 80–85%`.
  - `16:9` (`dispatch`): bare center-locked floating sans (`#ECEEF3`/`#0D090A`), zero box, tight tracking.
  - `diorama`: active keyword wrapped in `#3556A3` thin stroke box with 4 hollow white corner nodes.

## 5. Motion quality

- **Two primary curves:** `cubic-bezier(0.22, 1, 0.36, 1)` snappy ease-out for arrivals/camera slides; `cubic-bezier(0.7, 0, 0.2, 1)` crisp snap for grids/UI/highlighter bars. Linear **only** for progress lines, drawn connectors, playheads, and slow `1.0 → 1.05–1.08` Ken Burns drifts.
- **High-energy pacing regimes (fresh visual beat every `1.2–2.5 s`, zero static stretches `>3.0 s`):**
  - `parchment`: `2–26 cpm` with `14–30` motion spikes/min (continuous canvas camera pans/whip-pans, animated plates, progressive node builds).
  - `dispatch`: wave-based `40–70 cpm` (`0.25–0.45 s` stock/archival strobe bursts → `1.2–2.2 s` plates → `3.0–5.0 s` holds).
  - `dossier`: `18–21 cpm` clause-synced cuts + map arcs + CRT/glitch slices + paper-flash resets.
  - `diorama`: `0–16 cpm`, `20–56` spikes/min (persistent 3D/2.5D parallax world + in-place swaps/loupes).
- **Kinetic choreography:** Word-by-word masked slams, highlighter wipes, Z-depth Gaussian blur racks, motion-tracked callout boxes with dashed connector nodes, halftone dot wipes, and stamp slams (`2.6× → 1.0×` over `~0.09 s` ease-in + small damped bounce + `5–14 px` shake + white flash capped at `≤ 0.50` opacity).

## 6. Camera grammar

| Move | What it expresses | Can serve |
|---|---|---|
| Continuous canvas pan / whip-pan along dashed connector | Cause → effect progression | Workflows, corporate graphs, timelines |
| Ken Burns / 2.5D parallax on stock & Nano Banana plates | Cinematic B-roll motion | Every static archival photo or bespoke still |
| Blur-to-focus rack onto clipping | Primary-source receipt | Court filings, press headlines, research quotes |
| Center-lock match cut (circle→circle / grid→grid) | Velocity without eye fatigue | `60+ cpm` `dispatch` strobe montage bursts |
| Nested-frame pull-out | Reframing / meta twist | Photo → soundstage → room / board |
| 50/50 vertical hairline split | Contrast / ratio | Before/after, 12 yrs vs 47 yrs, archival vs modern |
| Halftone iris / CRT slice / paper-flash polarity flip | Chapter / tone reset | Dark map noir → warm museum paper |

Respect native aspect ratios (`1920×1080`, `1080×1920`, `1440×1080`, `1920×960`); zero baked black letterbox bars.

## 7. Sound palette (Mandatory BGM + Layered Foley/SFX)

- **Target mastering:** **`-14.0 LUFS` integrated / `≤ -1.0 dBTP` true peak / `48 kHz` stereo AAC** via 2-pass FFmpeg `loudnorm`. Re-verify post-AAC encoding.
- **Voiceover & cadence:** Close-mic warm editorial narrator (`1300–1700 Hz` centroid for `dispatch`, `1700–2050 Hz` for `parchment`). Speech density `0.93–0.99` (`0.44–0.90` allowed on dramatic `dispatch` beats with `0.5–1.5 s` silence breaths).
- **Mandatory BGM bed:** Sub-mode-matched `48 kHz` stereo loop from `/home/antigravity/.local/share/signal-monograph/audio/bgm/` (`parchment_pulse_117bpm.wav`, `dispatch_tension_124bpm.wav`, `dossier_noir_92bpm.wav`, built reproducibly by `scripts/build_audio_assets.py`) or user/licensed track, **sidechain-ducked `-18` to `-22 dB`** beneath narration.
- **Mandatory layered Foley/SFX:** Trigger `/home/antigravity/.local/share/signal-monograph/audio/sfx/` cues on every visual cut, marker wipe, stamp slam, zoom/whoosh, whip-pan, shutter strobe, riser, CRT glitch, and reveal (`whoosh_fast`, `whoosh_soft`, `whip_pan`, `paper_flip`, `paper_slide`, `marker_wipe`, `camera_shutter`, `stamp_slam`, `sub_drop`, `impact_boom`, `riser_2s`, `riser_4s`, `glitch_short`, `typewriter_tick`, `data_tick`, `ui_pop`, `radar_ping`, `film_gate`).
- **Deliberate silence:** Empty BGM for `0.3–1.0 s` before major twists or verdict stamps.

## 8. Native moves

- **Highlighter receipt.** Blurred news card racks sharp; solid `#DF702A` / `#EEE22A` bar wipes L→R behind dark `#1B1A1D` ink (`marker_wipe.wav`).
- **Signal disc anchor.** Desaturated B&W real-stock or Nano Banana cutout anchored over a crisp solid `#DF702A` circle with dashed connectors flowing to lowercase labels.
- **Animated zero-text Nano Banana plate.** Bespoke generated still driven through `fetch_stock.py animate-still` or 2.5D parallax behind vector titles/annotations.
- **Ghost watermark stage.** Oversized `?`, key noun, or year at `8–15%` opacity grounding an otherwise open parchment frame.
- **Center-lock wave montage.** Rapid `0.25–0.45 s` stock/archival match-cuts anchored on the central `40%×30%` optical zone with `camera_shutter.wav`, collapsing into a calm `3–5 s` diagram hold.
- **Stair-step kinetic lockup.** 3–5 tiny indented lines mixing regular connectors with bold/accent anchors, slamming word-by-word on narration.
- **Design-tool selection box.** Active keyword or motion-tracked subject framed in `#3556A3` stroke with 4 hollow white corner nodes (`diorama`).
- **Tactile brand sign-off.** `1–2 s` minimal parchment/obsidian closer with a 4-point orange sparkle mark + lowercase wordmark.

## 9. Pitfalls of the medium

- **Static vector slides:** Never hold an unanimated frame `>3.0 s` — keep a fresh visual beat every `1.2–2.5 s`.
- **Small orange text on cream (`2.43:1` FAIL) & dim dark-mode footers (`#6B6A72` `3.08:1` FAIL):** Invert to `#1B1A1D` on `#DF702A` highlight bar, use `#B85200` (`3.71:1` AA Large) for smaller cream labels, and use `#8E8C93` (`4.95:1` AA) for muted dark-surface metadata.
- **Baked / AI-mangled text:** Never let Nano Banana (`generate_image`) bake text inside stills — render 100% in HTML/Canvas/SVG and proofread every word.
- **Dry VO-only audio or true-peak overshoot after AAC:** Always mix BGM + layered SFX, run 2-pass `loudnorm`, and verify `ebur128` **after** final MP4 encoding (lower `TP` to `-1.5` if AAC pushes above `-1.0 dBTP`).
- **Fonts unloaded before canvas measure:** Preload all required weights with `document.fonts.load` before calculating pill widths or text positions.
- **Halftone moiré / bright flashes / source artifacts:** Keep dot grid step `≥14–22 px` at 1080p, cap white flashes at `≤ 0.50` opacity, never include stock watermarks, laptop bezels, AE promo outros, or baked black letterbox bars.

## 10. Engine

- **Media sourcing & still animation:** `/home/antigravity/.agents/skills/signal-monograph/scripts/fetch_stock.py` (ref: `~/.agents/skills/signal-monograph/references/media-and-sourcing.md`, cache: `~/.local/share/signal-monograph/media/`).
- **Audio pack & mix helper:** `/home/antigravity/.agents/skills/signal-monograph/scripts/build_audio_assets.py` (assets: `~/.local/share/signal-monograph/audio/{bgm,sfx}/`, ref: `~/.agents/skills/signal-monograph/references/audio-and-narrative.md`).
- **Primary demo source:** `demo/build.sh`, `demo/index.html`, `demo/audio.py`, `demo/render.mjs`, `demo/CREDITS`, `test.mp4`, `test.jpg` (see [DEMO.md](DEMO.md) — v1 reference demo; new v2 productions follow the 4 mandatory pillars above).
- **Base engine techniques (Lemo-Opuscar):** `$LIB/styles/halftone-dossier/STYLE.md`, `$LIB/styles/swiss-motion/STYLE.md`, `$LIB/styles/visual-investigation/STYLE.md`.
- **Companion engine:** `~/.cache/doorlessai/explainer-video/` (`core/runtime/stage.js`, `core/audio/tts_align.py`, `core/render/readcheck.mjs`).

## 11. Variation space

Every film chooses its own topic, sub-mode (`parchment`, `dispatch`, `dossier`, or `diorama`), aspect ratio (`16:9`, `9:16`, `4:3`, or `2:1`), single accent hue within the palette logic, structure, real-stock + Nano Banana cast/props, BGM bed, opening, ending, and length. Always open on a `0–3 s` paradox/stat/mystery hook with a pivot (*"Let me explain."*, *"Follow the dates."*), escalate with dated proof/ratios, and close cleanly without generic subscribe outros.
