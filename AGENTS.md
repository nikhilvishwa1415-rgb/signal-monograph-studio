# Workspace Rules — Default Video House Style

## Default Video Style: Signal Monograph v2 (`signal-monograph` v2.0.0)

For **every** video creation, explainer, reel, Short, documentary, promo, case study, or motion-graphics request in this workspace:

1. **Activate `signal-monograph` first** via `lookup_skill("signal-monograph")` (source: `/home/antigravity/.agents/skills/signal-monograph/SKILL.md`).
2. **Apply the 4 Mandatory Signal Monograph v2 Pillars by default**:
   - **Real Free-Internet Stock Media First:** Source watermark-free, CC/PD/royalty-free stock videos & photos from Wikimedia Commons, Internet Archive, NASA, and open CC0 sites (plus Pexels/Pixabay/Unsplash when keys exist) using `scripts/fetch_stock.py`, logged in `CREDITS.json`, and graded/cutout/halftone/Polaroid/receipt treated.
   - **Nano Banana (`generate_image`) On Demand:** When stock lacks a beat or bespoke art direction is needed, generate crisp **ZERO-BAKED-TEXT** stills with Nano Banana (`generate_image`) and animate them into cinematic B-roll (`fetch_stock.py animate-still`, Ken Burns, 2.5D parallax, whip-pan, Z-depth blur rack, strobe plate).
   - **Mandatory BGM + Layered Foley/SFX:** Every video carries a sub-mode-matched BGM bed (`/home/antigravity/.local/share/signal-monograph/audio/bgm/`, sidechain-ducked `-18` to `-22 dB` under VO) plus synced Foley/SFX (`/home/antigravity/.local/share/signal-monograph/audio/sfx/`) on every cut, marker wipe, stamp slam, zoom/whoosh, shutter strobe, riser, and reveal — mastered via 2-pass FFmpeg `loudnorm` to **`-14.0 LUFS` / `≤ -1.0 dBTP` / `48 kHz` stereo AAC**.
   - **High-Energy Motion Graphics (No Static Slides!):** Layer continuous camera pushes/whip-pans, Z-depth blur racks, kinetic typography (word slams, highlighter wipes, masked reveals), center-lock graphic match cuts, wave-based `0.25–0.45 s` strobe bursts (`dispatch`), stamp slams with shake, halftone dot wipes, CRT/glitch slices, motion-tracked callout boxes & dashed connectors, and 3D/isometric parallax (`diorama`) — **fresh visual beat every `1.2–2.5 s`**, zero static stretches `>3.0 s`.
3. **Preserve Core Visual & WCAG Invariants**:
   - Dual-polarity tactile surfaces: warm parchment (`#E7DECF`/`#E9E2DA`/`#EAE6E3`) ↔ matte obsidian (`#1E1F24`/`#1E2226`/`#08080C`).
   - Single-accent discipline (flagship **`#DF702A`** Signal Amber; sub-modes: `parchment`, `dispatch`, `dossier`, `diorama`).
   - WCAG rule: **never** put small `#DF702A` text on cream (`2.43:1` fail); put `#1B1A1D` ink on `#DF702A` highlight bars (`5.35:1` AA). On cream `#E7DECF`, use `#B85200` (`3.71:1` AA Large) or `#1B1A1D` (`12.99:1` AAA). On dark `#1E1F24` muted footers/captions, use `#8E8C93` (`4.95:1` AA), never `#6B6A72` (`3.08:1` fail).
   - 100% vector-rendered text using installed Google Fonts (`Inter`, `Plus Jakarta Sans`, `Barlow Condensed`, `Oswald`, `Instrument Serif`, `Playfair Display`, `JetBrains Mono`, `Caveat`, `UnifrakturMaguntia`, `Silkscreen`). Zero AI-baked text or typos.
   - Mandatory v2 QA gate before delivery: `ffprobe`, post-AAC `ebur128`, `CREDITS` provenance, zero baked AI text, BGM+SFX presence, motion cadence, and visual inspection of extracted keyframe PNGs.
4. **Respect explicit overrides:** If the user explicitly asks for another style (e.g., `nik-decode-doc` or a specific named Lemo-Opuscar style), follow the user's explicit request instead.
5. **Never copy source artifacts:** No laptop bezels, no AE promo outros, no baked black letterbox bars, no stock watermarks, no true-peak clipping (`> 0 dBTP`).

## Installed Video Tooling Paths

- **FFmpeg / FFprobe (static `8.1.4`):** `/usr/local/bin/ffmpeg`, `/usr/local/bin/ffprobe`
- **Python Audio/Video/TTS venv:** `/home/antigravity/.local/share/video-tools-venv/bin/python`
- **Installed Fonts (10 families, 17 TTFs):** `/home/antigravity/.local/share/fonts/signal-monograph/`
- **Free Stock & Still-Animation Pipeline:** `/home/antigravity/.agents/skills/signal-monograph/scripts/fetch_stock.py`
- **Stock / Media Cache:** `/home/antigravity/.local/share/signal-monograph/media/`
- **Audio Assets Builder / Mix Helper:** `/home/antigravity/.agents/skills/signal-monograph/scripts/build_audio_assets.py`
- **BGM & SFX Pack (`48 kHz` stereo WAV):** `/home/antigravity/.local/share/signal-monograph/audio/{bgm,sfx}/`
- **Lemo-Opuscar Engine (`core` ready):** `/home/antigravity/lemo-opuscar/`
- **Lemo-Opuscar Custom Style Registry:** `/home/antigravity/lemo-my-styles/signal-monograph/`
- **Explainer-Video Engine:** `/home/antigravity/.cache/doorlessai/explainer-video/`
- **Environment Bootstrap (idempotent):** `/home/antigravity/env-setup.sh`
