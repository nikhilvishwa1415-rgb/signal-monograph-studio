# Signal Monograph v2 (`signal-monograph`)

Portable **default video house style, skill package, stock-media pipeline, BGM/SFX library builder, and environment bootstrap** synthesized from **30 unique reference clips** (31 files, 1 SHA-256 duplicate, 28.13 min, 12 creators).

Clone this repo on any new Linux/Ubuntu machine or Antigravity account to recreate the entire **Signal Monograph v2** video production setup in one command.

![Signal Monograph Demo Poster](lemo-my-styles/signal-monograph/test.jpg)

---

## Quick Start (New Computer or New Account)

```bash
git clone https://github.com/nikhilvishwa1415-rgb/signal-monograph-studio.git
cd signal-monograph-studio
bash install.sh
```

`install.sh` calls the idempotent `env-setup.sh` bootstrap (safe to re-run anytime), which installs:
- Static **FFmpeg / FFprobe `n8.1.4`** (`/usr/local/bin/`) + `imagemagick`, `sox`, `p7zip-full`, `tesseract-ocr`
- Isolated **`uv` Python `3.12` venv** (`~/.local/share/video-tools-venv`) with `numpy`, `numba`, `av`, `librosa`, `faster-whisper`, `edge-tts`, `pyloudnorm`, `scenedetect`, `opencv`, `yt-dlp`
- **10 Google Font families (17 TTFs)** in `~/.local/share/fonts/signal-monograph/` (`Inter`, `Plus Jakarta Sans`, `Barlow Condensed`, `Oswald`, `Instrument Serif`, `Playfair Display`, `JetBrains Mono`, `Caveat`, `UnifrakturMaguntia`, `Silkscreen`)
- **Video engines**: `~/lemo-opuscar/` (`core` + Playwright Chromium) & `~/.cache/doorlessai/explainer-video/` (`three` + `stage.js`)
- **Custom style registry**: `~/lemo-my-styles/signal-monograph/` (outside `~/lemo-opuscar/styles/` so updates never overwrite it)
- **Antigravity skill & default rule**: `~/.agents/skills/signal-monograph/` and `~/AGENTS.md`
- **23-asset `48 kHz` stereo `pcm_s24le` audio pack**: `~/.local/share/signal-monograph/audio/{bgm,sfx}/` (regenerated automatically by `build_audio_assets.py` — includes 2 real PD/CC0 Wikimedia Commons camera shutter recordings when online + 18 synthesized SFX + 3 seamless BGM beds)
- Automatically adapts `/home/antigravity` paths inside installed files if your `$HOME` is different (e.g., `/home/you` or `/root`).

### Optional Stock API Keys (No Secrets Committed)

Wikimedia Commons, NASA Image & Video Library, and Internet Archive (including **Prelinger** and **FedFlix** — 13,556+ U.S. government archival films) work **with zero API keys**.

To also enable Pixabay, Pexels, or Unsplash in `fetch_stock.py`:

```bash
cp .env.example .env
# Edit .env with your own keys and export them (or store them in Antigravity's secure credential vault):
export PIXABAY_API_KEY=...
export PEXELS_API_KEY=...
export UNSPLASH_ACCESS_KEY=...
```

> **Using in Antigravity across other projects/accounts:** To use `signal-monograph` globally in every project without cloning into each workspace, upload `.agents/skills/signal-monograph/` inside Antigravity's **Global Skills** settings.

---

## The 4 Mandatory Signal Monograph v2 Pillars

1. **Real Free-Internet Stock Videos & Images First**
   - Script: `.agents/skills/signal-monograph/scripts/fetch_stock.py`
   - No-key APIs: **Wikimedia Commons**, **NASA Image & Video Library**, **Internet Archive** (`Prelinger`, `NASA`, **`FedFlix`** — the upstream archive behind [`destockd.com`](https://destockd.com/)), plus optional `PIXABAY_API_KEY` / `PEXELS_API_KEY` / `UNSPLASH_ACCESS_KEY`.
   - Manual visual-search references documented in `references/media-and-sourcing.md`: [`destockd.com`](https://destockd.com/) *(respects `robots.txt` `Disallow: /api/`)* and `archival-footage.com`.
   - Auto-strips baked black letterbox bars (`prep-video`), applies editorial grades (`desat`, `bw`, `bw-halftone`, `obsidian`, `parchment`, `dispatch`, `dossier`), deduplicates by SHA-256, and logs provenance to `CREDITS.json`.
2. **Nano Banana (`generate_image`) On Demand**
   - When free stock lacks a shot or needs bespoke art direction, generate **zero-baked-text** stills and animate them into cinematic B-roll via `fetch_stock.py animate-still` (`ken-burns-in/out`, `pan-*`, `dolly-in/out`, `whip-in`, `focus-rack`, `strobe-plate`).
3. **Mandatory BGM + Layered Foley / SFX**
   - Script: `.agents/skills/signal-monograph/scripts/build_audio_assets.py` (with read-only `--verify-only` and `--mix` sidechain VO ducking + `silence-windows` beat-drops).
   - 3 seamless loopable BGM beds (`parchment_pulse_117bpm`, `dispatch_tension_124bpm`, `dossier_noir_92bpm`) + 20 Foley/SFX cues (18 synthesized + 2 real PD/CC0 Wikimedia Commons shutter recordings).
   - Mastered via 2-pass FFmpeg `loudnorm` to **`-14.0 LUFS` / `≤ -1.0 dBTP` / `48 kHz` stereo AAC**.
4. **High-Energy Layered Motion Graphics**
   - Fresh visual beat every **`1.2–2.5 s`**, zero static slide stretches `> 3.0 s`, continuous camera pushes/whip-pans, Z-depth blur racks, kinetic typography, center-lock match cuts, `0.25–0.45 s` strobe bursts (`dispatch`), stamp slams with shake, halftone dot wipes, CRT/glitch slices, motion-tracked callout boxes, and 3D/isometric parallax (`diorama`).

---

## Visual & Accessibility Invariants

- **Dual-polarity tactile surfaces:** warm parchment (`#E7DECF`/`#E9E2DA`/`#EAE6E3`) ↔ matte obsidian (`#1E1F24`/`#1E2226`/`#08080C`).
- **Single-accent discipline:** flagship **Signal Amber `#DF702A`**; sub-modes: `parchment`, `dispatch`, `dossier`, `diorama`.
- **WCAG 2.1 contrast:** never put small `#DF702A` text on cream (`2.43:1` fail) — put **`#1B1A1D` ink ON `#DF702A` highlight bars** (`5.35:1` AA). On `#E7DECF`, use `#B85200` (`3.71:1` AA Large) or `#1B1A1D` (`12.99:1` AAA). On `#1E1F24` dark muted captions/footers, use `#8E8C93` (`4.95:1` AA).
- **100% vector text** (zero AI-baked text), **zero source artifacts** (no laptop bezels, AE promo outros, baked black letterbox bars, stock watermarks, or `> 0 dBTP` clipping).

---

## Common Commands

```bash
# Search free public-domain archival videos from FedFlix (upstream of destockd.com)
~/.agents/skills/signal-monograph/scripts/fetch_stock.py search "space" \
  --type video --source archive --ia-collection FedFlix --limit 5

# Search Wikimedia + NASA + Internet Archive (+ Pixabay/Pexels/Unsplash if keys set)
~/.agents/skills/signal-monograph/scripts/fetch_stock.py search "apollo earthrise" \
  --type image --source all --limit 5

# Animate any photo or Nano Banana zero-text PNG into B-roll MP4
~/.agents/skills/signal-monograph/scripts/fetch_stock.py animate-still plate.png \
  -o clip.mp4 --aspect 16:9 --duration 3.0 --move dolly-in --grade parchment --vignette

# Rebuild or verify the 23-asset 48 kHz BGM + SFX pack
~/.agents/skills/signal-monograph/scripts/build_audio_assets.py --fetch-cc0 --verify
~/.agents/skills/signal-monograph/scripts/build_audio_assets.py --verify-only
```

---

## Repository Layout

```text
.
├── AGENTS.md                         # Always-on default video house-style rule
├── env-setup.sh                      # Idempotent full-machine bootstrap (23 embedded files)
├── install.sh                        # Portable wrapper adapting $HOME for any machine/account
├── .env.example                      # Blank placeholders for optional stock API keys
├── .agents/skills/signal-monograph/  # Complete Antigravity skill package
│   ├── SKILL.md
│   ├── references/                   # 7 guides (style-dna, color-and-type, motion, audio, media, qa, corpus-index)
│   └── scripts/                      # fetch_stock.py & build_audio_assets.py
├── lemo-my-styles/
│   ├── README.md
│   └── signal-monograph/             # STYLE.md, CHANGES.md, DEMO.md, style.json, demo/, test.jpg, test.mp4
├── audio/                            # Audio pack manifest.json & CREDITS.md (WAVs rebuilt on install)
└── media/                            # Local cache layout guide (README.md)
```
