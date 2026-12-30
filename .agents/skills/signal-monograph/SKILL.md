---
name: signal-monograph
description: Default house video style (v3.0.0 — Creator Edit Grammar) built directly from 7 target creators with saasflash as PRIMARY (70%), plus metromedia.house, itswylvo, earn.edits, usvchq, dopemotionzone, and orgn.media. Powered by Remotion 4.0 + spring/interpolate + motion blur + real free stock video/photos + zero-text Nano Banana 35mm plates + ducked BGM & layered Foley mastered to -14.0 LUFS / <= -1.0 dBTP / 48 kHz. Explicitly EXCLUDES nik-decode-doc, lemo-opuscar halftone-dossier, Visual Investigation, Constructivist Montage, corkboard strings, and HUD corner chrome.
---

# Signal Monograph v3 — Creator Edit Grammar (`saasflash` PRIMARY)

This skill replaces the v1/v2 `lemo-opuscar` `halftone-dossier` / `Visual Investigation` framing with the **exact visual grammar** inspected directly from the user's 7 target reference creators (**21 unique clips**):

- **PRIMARY (70%): `saasflash`** (`10` clips — `16:9` & `9:16`)
- **SECONDARY (30%):** `metromedia.house` (`3`), `earn.edits` (`3`), `itswylvo` (`2`), `usvchq` (`1`), `dopemotionzone` (`1`), `orgn.media` (`1`)

> **Hard Reset Rule:** **DO NOT** use `nik-decode-doc`, `lemo-opuscar` `halftone-dossier`, "Visual Investigation", "Constructivist Montage", red-string corkboards, persistent HUD timestamps (`01:32.2 / 01:44.4`), orange corner pills, boxed top-right tag rows, or corporate dashboard slide templates unless the user **explicitly** asks for them.

## Exact Visual Signature (Directly from Reference Contact Sheets)

### 1. `saasflash` Clean Warm Cream Canvas (Signature Explainer Mode)
- Background: warm soft cream **`#EFE9DB` / `#F6F0E6`**, subtle diagonal gobo window-blind shadow where tasteful, faint grain (`3–4%`). **75–90% pure breathing room — ZERO grid clutter unless a specific chart needs it!**
- **ONE focal story object per beat** (never cram 10+ tiny cards into one frame):
  - **Solid `#DF702A` orange circle disc** behind desaturated B&W subject cutout (clean silhouette/portrait!).
  - **Floating glossy circular badges / logos / founder portraits** linked by thin **dashed curved/orthogonal SVG paths** (`Elon tried / to / merge` layout; `That's the / real / problem` tree fanning into 1 hub circle!).
  - **Staggered lowercase / sentence-case `Inter` headline words** (`#1B1A1D` dark ink) with **1–2 key words in `#DF702A`** (large bold `≥36px`!).
  - **Tilted macro press/article excerpt** over receding monochrome background articles, shallow DOF blur on edges, **hand-drawn imperfect `#DF702A` marker swipe** animating left-to-right *behind* bold dark ink (`5.35:1` AA)!
  - **Minimal orange coin/bar stack** with thin hairline vertical callout bracket (`$1.5B` vs `$1.65B`).
  - **Clean `#DF702A` / `#1B1A1D` pie wedge**, **hairline vertical split comparison**, and **ultra-minimal 3-point cream frame** (3 tiny orange squares + floating labels: `Capital`, `Fraud defense`, `Playbook`).
  - **Minimal closer:** clean 4-point **`#DF702A` sparkle** + lowercase wordmark.

### 2. `saasflash` / `metromedia.house` / `dopemotionzone` Full-Bleed Cinema Mode (`16:9`)
- **Full-bleed real footage or archival photography** (NASA launches, NYSE trading floors, headquarters, real founder portraits, moody 35mm Nano Banana scenes) — graded with **deep green-teal/charcoal shadows, warm skin highlights, soft vignette, subtle film grain**.
- **Typography:** Bare, clean **`Inter` / `Plus Jakarta Sans`** floating across the image with **NO subtitle box, NO corner HUD, NO header bar**:
  - `saasflash` signature: **wide-spaced lowercase words** across center/lower-center (`takes   all   the   credits`).
  - `metromedia.house` signature: crisp tight centered white word(s), **3-up/4-up vertical split screens**, **tight overlapped founder head mashup**, **pure `#FFFFFF` single-word flash reset** (`because`).
  - `dopemotionzone` signature: **rapid `0.3–0.6 s` real footage strobe bursts**, **glowing centered white numerals** (`$1.5B`, `$1.65B`, `$1.2B`).
  - `orgn.media` signature: **bold centered white bloom keyword** (`forever`, `answer`) over moody CRT/film footage + brief pure-black breath frames.
  - `usvchq` signature: **pure warm-white vignette card** with **wide-spaced lowercase `Inter` + solid black square cursor `█`** (`it   came   down   █`).
  - `itswylvo` signature: crisp **broadsheet macro**, **waffle-dot grid comparisons**, bright flash wipe.
  - `earn.edits` signature: restrained **muted yellow `#EEE22A` highlighter swipe** on real tilted newspaper excerpt (*zero AE promo outros!*).
- **Pure Matte Black `#040406` Intertitle Cards:** crisp bare centered white sentence (`Let me explain.`, `Then they scattered.`) + optional **glowing `#DF702A` hero word** (`viral.`) over dark out-of-focus macro footage!

## Primary Production Engine: Remotion `4.0.552`

Build compositions inside **`/home/antigravity/remotion-studio/`** using:
- **Deterministic Remotion primitives:** `useCurrentFrame()`, `spring()`, `interpolate()`, `<Sequence>`, `<AbsoluteFill>`, `<OffthreadVideo>` / `<Img>` with `staticFile()`, `@remotion/motion-blur`, `@remotion/transitions`, `@remotion/paths`.
- **Installed Remotion Agent Skills:** `remotion-best-practices`, `cinematic-camera`, `motion-graphics`, `article-highlights`, `terminal-inserts`, `remotion-captions`, `remotion-render`.
- **Zero CSS keyframe animations!** Every move, spring settle, blur rack, marker wipe, SVG stroke-draw, camera pan, and cross-cut is frame-exact.
- **Audio & Media:** Reuse `scripts/fetch_stock.py` (Wikimedia, NASA, Internet Archive + **`FedFlix`** + optional Pixabay/Pexels/Unsplash keys) + `generate_image` (zero baked text, 35mm documentary feel!) + `scripts/build_audio_assets.py` (`/home/antigravity/.local/share/signal-monograph/audio/{bgm,sfx}/`, `-20 dB` ducked under VO, silence drops before big reveals, 2-pass `loudnorm` **`-14.0 LUFS` / `≤ -1.0 dBTP` / `48 kHz`**).

## Hard Bans & Invariants

- **NO** persistent HUD timestamps, corner dot trackers, top-right pill tags, red-string corkboards, or corporate slide boxes.
- **NO** `nik-decode-doc` / `halftone-dossier` / Visual Investigation / Constructivist Montage style.
- **NO** small `#DF702A` text on cream (`2.43:1` fail) — put **`#1B1A1D` ink ON `#DF702A` highlight markers** (`5.35:1` AA), or use `#DF702A` only on large bold display words (`≥36 px`) or dark `#08080A` backgrounds (`5.35:1` AA).
- **NO** baked AI text, watermarks, laptop bezels, AE promo outros, baked black letterbox bars, or audio peaks `> -1.0 dBTP`.
- **Mandatory QA Gate:** `ffprobe` (`1920×1080` or `1080×1920`, `yuv420p`, `SAR 1:1`, `48 kHz` AAC), post-AAC `ebur128` (`I: -14.0 ± 0.5 LUFS`, `Peak ≤ -1.0 dBTP`), `freezedetect`, visual inspection of extracted keyframes confirming **pure `saasflash`-primary cinema cleanliness**, zero cropped faces, zero typos, zero HUD clutter!

## References
- [`references/media-and-sourcing.md`](references/media-and-sourcing.md) — Free open-web stock (`fetch_stock.py` incl. `FedFlix` / `destockd.com`), Nano Banana zero-text rules.
- [`references/audio-and-narrative.md`](references/audio-and-narrative.md) — 5-beat hook arc, 23-asset BGM/SFX pack, ducking, 2-pass `loudnorm`.
- [`references/color-and-type.md`](references/color-and-type.md) — Hex tokens, WCAG matrix, Google Font roles.
- [`references/corpus-index.md`](references/corpus-index.md) — Original reference clip index.
