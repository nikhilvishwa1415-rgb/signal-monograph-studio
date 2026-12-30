#!/usr/bin/env bash
# Idempotent environment bootstrap for Signal Monograph v2 video workflow.
# Recreates static FFmpeg 8.1+, CLI helpers, isolated uv Python 3.12 venv
# (with M1 compatibility pins), 10 Google Font families (17 TTFs), both video
# engines (lemo-opuscar + explainer-video), AGENTS.md, signal-monograph v2 skill
# (including fetch_stock.py & build_audio_assets.py), ~/lemo-my-styles/signal-monograph/
# (including demo source scripts), media/audio directories, and the 23-asset audio pack.
#
# Usage: bash /home/antigravity/env-setup.sh
# Safe to run repeatedly; exits 0 cleanly and skips already-satisfied steps.
# Never modifies /home/antigravity/.gemini/skills/ or ~/lemo-opuscar/styles/.
set -euo pipefail

export DEBIAN_FRONTEND=noninteractive

USER_HOME="${HOME:-/home/antigravity}"
FFMPEG_BIN="/usr/local/bin/ffmpeg"
FFPROBE_BIN="/usr/local/bin/ffprobe"
VENV_DIR="$USER_HOME/.local/share/video-tools-venv"
FONT_DIR="$USER_HOME/.local/share/fonts/signal-monograph"
LEMO_DIR="$USER_HOME/lemo-opuscar"
EXPLAINER_DIR="$USER_HOME/.cache/doorlessai/explainer-video"
STYLE_DIR="$USER_HOME/lemo-my-styles/signal-monograph"
SKILL_DIR="$USER_HOME/.agents/skills/signal-monograph"
AUDIO_DIR="$USER_HOME/.local/share/signal-monograph/audio"
MEDIA_DIR="$USER_HOME/.local/share/signal-monograph/media"

# Ensure non-interactive bashrc stays clean and /usr/local/bin is on PATH.
if [[ -f "$USER_HOME/.bashrc" ]]; then
  sed -i '/case \$- in/,/esac/d' "$USER_HOME/.bashrc" 2>/dev/null || true
  grep -qxF 'export PATH="/usr/local/bin:$PATH"' "$USER_HOME/.bashrc" || \
    echo 'export PATH="/usr/local/bin:$PATH"' >> "$USER_HOME/.bashrc"
fi
export PATH="/usr/local/bin:$PATH"

# Helper: write target file from stdin only if missing or content SHA-256 differs.
SYNCED_COUNT=0
UNCHANGED_COUNT=0
write_if_changed() {
  local dest="$1"
  local mode="$2"
  local tmp
  mkdir -p "$(dirname "$dest")"
  tmp="$(mktemp "${dest}.tmp.XXXXXX")"
  cat > "$tmp"
  if [[ -f "$dest" ]]; then
    local old_sum new_sum
    old_sum="$(sha256sum "$dest" | awk '{print $1}')"
    new_sum="$(sha256sum "$tmp" | awk '{print $1}')"
    if [[ "$old_sum" == "$new_sum" ]]; then
      rm -f "$tmp"
      chmod "$mode" "$dest"
      UNCHANGED_COUNT=$((UNCHANGED_COUNT + 1))
      return 0
    fi
  fi
  mv "$tmp" "$dest"
  chmod "$mode" "$dest"
  SYNCED_COUNT=$((SYNCED_COUNT + 1))
}

# ── 1. Static FFmpeg & ffprobe n8.1 GPL (/usr/local/bin) ─────────────────────
ffmpeg_ok=0
if [[ -x "$FFMPEG_BIN" && -x "$FFPROBE_BIN" ]]; then
  ff_major="$("$FFMPEG_BIN" -version 2>/dev/null | head -n1 | sed -E 's/^ffmpeg version n?([0-9]+).*/\1/' || echo 0)"
  if [[ "$ff_major" =~ ^[0-9]+$ ]] && (( ff_major >= 7 )); then
    ffmpeg_ok=1
  fi
fi

if (( ffmpeg_ok == 0 )); then
  echo "[1/7] Installing static FFmpeg n8.1 GPL into /usr/local/bin ..."
  ff_tmp="$(mktemp -d)"
  trap 'rm -rf "$ff_tmp"' EXIT
  curl -fsSL "https://github.com/FFmpeg-Builds/FFmpeg-Builds/releases/download/latest/ffmpeg-n8.1-latest-linux64-gpl-8.1.tar.xz" \
    -o "$ff_tmp/ffmpeg.tar.xz"
  tar -xf "$ff_tmp/ffmpeg.tar.xz" -C "$ff_tmp"
  ff_src="$(find "$ff_tmp" -maxdepth 2 -type d -name 'bin' | head -n1)"
  sudo install -m 0755 "$ff_src/ffmpeg" "$FFMPEG_BIN"
  sudo install -m 0755 "$ff_src/ffprobe" "$FFPROBE_BIN"
  rm -rf "$ff_tmp"
  trap - EXIT
else
  echo "[1/7] Static FFmpeg OK ($("$FFMPEG_BIN" -version 2>/dev/null | head -n1 | awk '{print $3}'))"
fi

# ── 2. Lightweight apt CLI helpers ───────────────────────────────────────────
missing_apt=()
command -v convert >/dev/null 2>&1 || missing_apt+=(imagemagick)
command -v sox >/dev/null 2>&1 || missing_apt+=(sox libsox-fmt-all)
command -v 7z >/dev/null 2>&1 || missing_apt+=(p7zip-full)
command -v tesseract >/dev/null 2>&1 || missing_apt+=(tesseract-ocr)

if (( ${#missing_apt[@]} > 0 )); then
  echo "[2/7] Installing apt CLI helpers: ${missing_apt[*]} ..."
  sudo apt-get update -qq
  sudo apt-get install -y --no-install-recommends "${missing_apt[@]}"
else
  echo "[2/7] Apt CLI helpers OK (imagemagick, sox, p7zip-full, tesseract-ocr)"
fi

# ── 3. Isolated uv Python 3.12 venv (with M1 compatibility pins) ─────────────
venv_ok=0
if [[ -x "$VENV_DIR/bin/python" ]]; then
  if "$VENV_DIR/bin/python" -c '
import av, cv2, edge_tts, faster_whisper, librosa, matplotlib, numba, numpy, PIL, pyloudnorm, requests, scenedetect, scipy, sklearn, soundfile, tqdm, yt_dlp
assert hasattr(numpy, "row_stack"), "numpy missing row_stack"
assert tuple(int(x) for x in numpy.__version__.split(".")[:2]) < (2, 4), f"numpy {numpy.__version__}"
assert tuple(int(x) for x in numba.__version__.split(".")[:2]) < (0, 63), f"numba {numba.__version__}"
assert int(av.__version__.split(".")[0]) < 16, f"av {av.__version__}"
' >/dev/null 2>&1; then
    venv_ok=1
  fi
fi

if (( venv_ok == 0 )); then
  echo "[3/7] Provisioning isolated uv Python 3.12 venv at $VENV_DIR ..."
  if ! command -v uv >/dev/null 2>&1; then
    echo "✗ uv is required but not installed on PATH" >&2
    exit 1
  fi
  mkdir -p "$(dirname "$VENV_DIR")"
  if [[ ! -x "$VENV_DIR/bin/python" ]]; then
    uv venv --python 3.12 "$VENV_DIR"
  fi
  uv pip install --python "$VENV_DIR/bin/python" \
    "numpy<2.4" "numba<0.63" "av<16" \
    opencv-python-headless scipy pillow librosa soundfile scenedetect \
    faster-whisper pyloudnorm edge-tts yt-dlp matplotlib tqdm requests scikit-learn
else
  echo "[3/7] Python venv OK ($("$VENV_DIR/bin/python" -c 'import numpy,numba,av; print(f"numpy={numpy.__version__} numba={numba.__version__} av={av.__version__}")'))"
fi

# ── 4. Signal Monograph open-source Google Fonts (10 families, 17 TTFs) ──────
mkdir -p "$FONT_DIR"
FONT_BASE="https://raw.githubusercontent.com/google/fonts/main/ofl"
FONT_SPECS=(
  "Inter-Variable.ttf|${FONT_BASE}/inter/Inter%5Bopsz%2Cwght%5D.ttf"
  "Inter-Italic-Variable.ttf|${FONT_BASE}/inter/Inter-Italic%5Bopsz%2Cwght%5D.ttf"
  "PlusJakartaSans-Variable.ttf|${FONT_BASE}/plusjakartasans/PlusJakartaSans%5Bwght%5D.ttf"
  "PlusJakartaSans-Italic-Variable.ttf|${FONT_BASE}/plusjakartasans/PlusJakartaSans-Italic%5Bwght%5D.ttf"
  "BarlowCondensed-SemiBold.ttf|${FONT_BASE}/barlowcondensed/BarlowCondensed-SemiBold.ttf"
  "BarlowCondensed-Bold.ttf|${FONT_BASE}/barlowcondensed/BarlowCondensed-Bold.ttf"
  "BarlowCondensed-ExtraBold.ttf|${FONT_BASE}/barlowcondensed/BarlowCondensed-ExtraBold.ttf"
  "Oswald-Variable.ttf|${FONT_BASE}/oswald/Oswald%5Bwght%5D.ttf"
  "InstrumentSerif-Regular.ttf|${FONT_BASE}/instrumentserif/InstrumentSerif-Regular.ttf"
  "InstrumentSerif-Italic.ttf|${FONT_BASE}/instrumentserif/InstrumentSerif-Italic.ttf"
  "PlayfairDisplay-Variable.ttf|${FONT_BASE}/playfairdisplay/PlayfairDisplay%5Bwght%5D.ttf"
  "PlayfairDisplay-Italic-Variable.ttf|${FONT_BASE}/playfairdisplay/PlayfairDisplay-Italic%5Bwght%5D.ttf"
  "JetBrainsMono-Variable.ttf|${FONT_BASE}/jetbrainsmono/JetBrainsMono%5Bwght%5D.ttf"
  "Caveat-Variable.ttf|${FONT_BASE}/caveat/Caveat%5Bwght%5D.ttf"
  "UnifrakturMaguntia-Book.ttf|${FONT_BASE}/unifrakturmaguntia/UnifrakturMaguntia-Book.ttf"
  "Silkscreen-Regular.ttf|${FONT_BASE}/silkscreen/Silkscreen-Regular.ttf"
  "Silkscreen-Bold.ttf|${FONT_BASE}/silkscreen/Silkscreen-Bold.ttf"
)

fonts_dl=0
for spec in "${FONT_SPECS[@]}"; do
  fname="${spec%%|*}"
  furl="${spec#*|}"
  fpath="$FONT_DIR/$fname"
  if [[ -s "$fpath" ]] && file -b "$fpath" 2>/dev/null | grep -qiE 'TrueType|OpenType'; then
    continue
  fi
  echo "  ↓ Downloading font: $fname"
  curl -fsSL "$furl" -o "$fpath.tmp"
  if ! file -b "$fpath.tmp" 2>/dev/null | grep -qiE 'TrueType|OpenType'; then
    echo "✗ Downloaded file is not a valid TrueType/OpenType font: $fname" >&2
    rm -f "$fpath.tmp"
    exit 1
  fi
  mv "$fpath.tmp" "$fpath"
  fonts_dl=$((fonts_dl + 1))
done
if (( fonts_dl > 0 )); then
  fc-cache -f "$FONT_DIR" >/dev/null 2>&1 || fc-cache -f >/dev/null 2>&1
  echo "[4/7] Installed $fonts_dl font file(s) and refreshed fontconfig (${#FONT_SPECS[@]}/17 present)"
else
  echo "[4/7] Fonts OK (17/17 Signal Monograph TTFs verified)"
fi

# ── 5. Video Engines (lemo-opuscar + explainer-video) ────────────────────────
lemo_ok=0
if [[ -f "$LEMO_DIR/AGENTS.md" && -d "$LEMO_DIR/core/render" && -f "$LEMO_DIR/node_modules/.lemo-ok" && -d "$LEMO_DIR/node_modules/playwright-core" ]]; then
  lemo_ok=1
fi
if (( lemo_ok == 0 )); then
  echo "[5/7] Bootstrapping Lemo-Opuscar engine at $LEMO_DIR ..."
  LEMO_SETUP="$USER_HOME/.gemini/skills/lemo-opuscar/scripts/setup.sh"
  if [[ -f "$LEMO_SETUP" ]]; then
    LEMO_OPUSCAR_HOME="$LEMO_DIR" sh "$LEMO_SETUP"
    LEMO_OPUSCAR_HOME="$LEMO_DIR" sh "$LEMO_SETUP" deps
  else
    if [[ ! -f "$LEMO_DIR/AGENTS.md" ]]; then
      git clone --quiet --depth 1 --filter=blob:none --sparse --branch main \
        "https://github.com/lemomo-ai/lemo-opuscar.git" "$LEMO_DIR"
      (cd "$LEMO_DIR" && git sparse-checkout set --no-cone '/*' '!/styles/*/demo/' '!/styleboard/' '!/docs/readme/' '!/docs/cover.jpg' '!/styles/*/poster.jpg')
      git -C "$LEMO_DIR" config lemo.managed true
    fi
    (
      cd "$LEMO_DIR"
      npm install --no-audit --no-fund --loglevel=error
      cat package.json package-lock.json | cksum | cut -d' ' -f1 > node_modules/.lemo-ok
      node node_modules/playwright-core/cli.js install chromium-headless-shell
    )
  fi
fi

exp_ok=0
if [[ -f "$EXPLAINER_DIR/core/runtime/stage.js" && -d "$EXPLAINER_DIR/node_modules/three" ]]; then
  exp_ok=1
fi
if (( exp_ok == 0 )); then
  echo "[5/7] Bootstrapping Explainer-Video engine at $EXPLAINER_DIR ..."
  mkdir -p "$(dirname "$EXPLAINER_DIR")"
  if [[ ! -d "$EXPLAINER_DIR/.git" ]]; then
    git clone --depth 1 "https://github.com/doorlessai/explainer-video.git" "$EXPLAINER_DIR"
  fi
  npm --prefix "$EXPLAINER_DIR" install --no-audit --no-fund --loglevel=error
fi

echo "[5/7] Engines OK (lemo-opuscar @ $(git -C "$LEMO_DIR" rev-parse --short HEAD 2>/dev/null || echo 'ok'), explainer-video @ $(git -C "$EXPLAINER_DIR" rev-parse --short HEAD 2>/dev/null || echo 'ok'))"

# ── 6. Restore Signal Monograph v2 persistent files (write_if_changed) ───────
mkdir -p "$SKILL_DIR/references" "$SKILL_DIR/scripts" "$STYLE_DIR/demo" \
  "$MEDIA_DIR/raw/images" "$MEDIA_DIR/raw/videos" "$MEDIA_DIR/generated" \
  "$MEDIA_DIR/prepped" "$MEDIA_DIR/manifests" \
  "$AUDIO_DIR/bgm" "$AUDIO_DIR/sfx"
write_if_changed "$USER_HOME/AGENTS.md" "0644" <<'__SM_EOF_01_4A7A39394C__'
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
__SM_EOF_01_4A7A39394C__

write_if_changed "$USER_HOME/.agents/skills/signal-monograph/SKILL.md" "0644" <<'__SM_EOF_02_55E76C2721__'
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
__SM_EOF_02_55E76C2721__

write_if_changed "$USER_HOME/.agents/skills/signal-monograph/references/style-dna.md" "0644" <<'__SM_EOF_03_1A29F11D83__'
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
__SM_EOF_03_1A29F11D83__

write_if_changed "$USER_HOME/.agents/skills/signal-monograph/references/color-and-type.md" "0644" <<'__SM_EOF_04_E15863F4D8__'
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
__SM_EOF_04_E15863F4D8__

write_if_changed "$USER_HOME/.agents/skills/signal-monograph/references/motion-and-pacing.md" "0644" <<'__SM_EOF_05_85A23E34F4__'
# Signal Monograph v2 — Motion, Transitions, Pacing & Layout

## 1. High-Energy Motion Graphics Bar & Pacing Regimes

**Never ship static vector slides!** Raw cut count alone does **not** equal energy — corpus analysis showed low-cut continuous-canvas explainers (`1.9 cpm`) hitting **`30.0` motion spikes/min**, and a 1-cut 3D reel hitting **`56.25` spikes/min**. In v2, the hard invariant is **a fresh visual beat, camera move, stock/Nano Banana plate shift, kinetic slam, or annotation every `1.2–2.5 s`** — zero static stretches `> 3.0 s` unless an explicitly scripted dramatic hold.

| Sub-Mode | Cuts / Min | Avg / Med Shot (s) | Motion Mean / P90 | Spikes / Min | Engine |
|---|---:|---:|---:|---:|---|
| **`parchment`** *(Continuous Canvas)* | **`2–26 cpm`** (`1.9–16.7` pure canvas; `19–26` hybrid) | `2.2–20.7s` / `1.1–6.4s` | `0.82–2.51` / `1.76–4.50` | **`14–30`** | Virtual camera pans/whip-pans, progressive node builds, real-media Polaroids/cutouts & animated Nano Banana stills on ONE persistent cream/slate canvas |
| **`dispatch`** *(Wave-Based Montage)* | **`40–70 cpm`** (corpus core median `61.1`, max `90.7`) | `0.65–1.85s` / `0.53–1.63s` | `0.83–2.77` / `1.95–5.38` | `4–43` | **Breathing waves** (never flat metronome): `3–6` shots of `0.25–0.45 s` stock/archival strobe bursts → `1.2–2.2 s` narrative plates → `3.0–5.0 s` diagram/emotional holds |
| **`dossier`** *(Investigative Print)* | **`18–21 cpm`** | `2.9–3.1s` / `1.6–2.3s` | `1.57–2.54` / `3.20–4.24` | `8–13` | Clause-synced hard cuts, map zooms, paper-flash resets, CRT/glitch accents, highlighter draws |
| **`diorama`** *(Spatial 3D/2.5D World)* | **`0–16 cpm`** | `3.5–15.0s` / `2.4–15.0s` | `0.72–1.47` / `1.80–2.67` | **`20–56`** | Seamless orbital/dolly shifts inside a persistent 3D or multi-plane 2.5D parallax set with hero swaps, counters, loupes, and rising 3D bars |

## 2. Easing Curves & Keyframe Physics

- **Primary snappy ease-out (default arrival):** `cubic-bezier(0.22, 1, 0.36, 1)` — fast arrival, composed settle, zero floaty linear feel.
- **Architectural / Swiss snap (UI, grids, highlighter bars):** `cubic-bezier(0.7, 0, 0.2, 1)` — crisp mechanical lock on audio beats (`whoosh`, `marker_wipe`, `ui_pop`).
- **Linear (ONLY for):** continuous progress bars, drawn paths/connectors, playheads, subtle continuous Ken Burns drift (`scale 1.0 → 1.05–1.08`).
- **Kinetic Typography Slams:** Word-by-word masked reveals (`clip-path`/`translateY`), scale punches (`1.18× → 1.0×` over `0.12 s`), and left-to-right highlighter wipes synced tightly to spoken timestamps and Foley ticks.
- **Stamp slam (`dossier` / `dispatch`):** scale `2.6× → 1.0×` over `~0.09 s` ease-in + tiny damped settle + `5–14 px` camera shake + subtle white flash capped at `≤ 0.50` opacity (never 100% white flash, which looks like a dropped frame), paired with `stamp_slam.wav` / `impact_boom.wav`.
- **Counter rolls & chart fills:** smooth exponential ease-out (`0.5–1.1 s`) timed to land precisely on the spoken number + `sub_drop.wav` / `data_tick.wav`.

## 3. Mandatory Layered Dynamic Choreography (Every Scene)

Combine **at least 2–3 motion layers** simultaneously (background ambient drift + hero media/plate move + vector typography/callout kinetic reveal):

1. **Continuous Virtual-Camera Push / Whip-Pan (`parchment`):** Slide fast along a dashed connector line or arrow from one card/node/photo to the next on a single persistent desk canvas (`whip_pan.wav` / `whoosh_fast.wav`).
2. **Animated Stock & Nano Banana B-Roll:** Never freeze a still photo for `>1.5 s`! Pre-animate with `fetch_stock.py animate-still` (Ken Burns push/pull, slow dolly, horizontal pan, subtle vignette) or layer CSS/Three.js **2.5D parallax** separating foreground cutout from midground & background ground.
3. **Z-Depth Gaussian Blur Rack + Highlighter Wipe (`parchment`/`dossier`):** Card or archival receipt arrives defocused/scaled out → racks crisp on quoted headline → solid `#DF702A` or `#EEE22A` bar wipes L→R behind dark `#1B1A1D` ink (`marker_wipe.wav`).
4. **Center-Lock Graphic Match Cut (`dispatch`):** Circle→circle (moon, lens, coin, petri dish, globe) or grid→grid (chessboard, blueprint, waffle chart) anchored at center so `60+ cpm` strobe bursts feel exhilarating without eye fatigue.
5. **Wave-Based Archival Strobe Burst (`dispatch`):** `3–6` rapid `0.25–0.45 s` real-stock or Nano Banana plates locked on the center `40%×30%` zone with `camera_shutter.wav` clicks, collapsing into a calm `1.2–2.2 s` or `3.0–5.0 s` diagram hold.
6. **Motion-Tracked Callout Boxes & Dashed Connector Nodes:** Floating bounding boxes (`#3556A3` + 4 hollow white corner nodes or `#DF702A` bracket hairlines) locked to moving subjects in stock/parallax plates with live dashed leaders to KPI/annotation badges.
7. **Pixelation / De-Blur Reveal & CRT Glitch Slices (`dispatch`/`dossier`):** Historical portrait steps from coarse pixel blocks to razor clarity, or brief `2–4` frame horizontal RGB/scanline slice (`glitch_short.wav`) punctuating a twist.
8. **Nested-Frame Pull-Out (`diorama`):** Dive into a newspaper photo → reveal soundstage → pull back into a living-room CRT TV / wall.
9. **Paper-Texture Flash Cut (`dossier`):** Single `1–2` frame warm cream `#DAD9D4` / `#E7DECF` flash (`paper_flip.wav`) resetting polarity between dark map plates and archival proofs.
10. **Halftone Dot Wipe / Radial Iris:** Expanding grid of circles (step `≥14–22 px` at 1080p to prevent moiré) bridging archival plates and modern UI.
11. **Avoid:** Flat static vector slides held `>3.0 s`, cross-dissolves on hard editorial cuts, cheesy 3D star-wipes, bouncy elastic springs on serious subjects.

## 4. Layout & Safe-Zone Blueprints

### `9:16` Vertical (`1080×1920`)
- **Top Safe Margin:** `10–12%` (`190–230 px`) clear of platform chrome (ambient texture/grid only).
- **Bottom Safe Margin:** `14–16%` (`270–310 px`) kept clear below caption pill for Reels/Shorts UI.
- **Side Margins:** `7–8%` (`75–86 px`).
- **Negative Space (`parchment`):** `45–65%` open canvas; **one hero concept per beat** — disciplined layout, *always* alive with subtle camera push, ambient grain/gobo drift, or progressive node build.
- **3-Tier `diorama` Stack:** Top `10–25%` captions + data readouts | Middle `25–76%` persistent isometric/2.5D world | Bottom `76–100%` optional host avatar/anchor.
- **Split Comparison:** Vertical `1 px` hairline (`#53504F`) dividing two hero objects/clips with matching accent KPI headers above.

### `16:9` Widescreen (`1920×1080`)
- **Margins:** `5–6%` (`96–115 px` horizontal, `60–72 px` vertical); `12`-column editorial grid with `24 px` gutters when aligning multi-element layouts.
- **Optical Anchor (`dispatch` >45 cpm):** Keep focal subject + bare caption inside the **center `40% × 30%` zone**.
- **50/50 Metaphor Split:** Archival stock clip/photo left vs modern UI/Nano Banana hardware plate right.
- **Spatial Collage / Triptych:** 2×2 or 3-column vertical split screens, 4×4 monochrome portrait grids with selective DOF blur, or angled floating cards receding into Z-blur.

### `4:3` (`1440×1080` archival) & `2:1` (`1920×960` epic Univisium)
- **Always export native aspect ratio** — never bake fake black letterbox bars into a `16:9` container.
__SM_EOF_05_85A23E34F4__

write_if_changed "$USER_HOME/.agents/skills/signal-monograph/references/audio-and-narrative.md" "0644" <<'__SM_EOF_06_5304357059__'
# Signal Monograph — Audio Mastering, Narrative Arc, BGM & Layered Foley Guide (v2)

> **v2 Mandatory Audio Default:** Never ship dry voiceover or bare silence over motion graphics. Every Signal Monograph video ships with:
> 1. A **sub-mode-matched loopable BGM bed** (sidechain-ducked `-18` to `-22 dB` under VO) from [`/home/antigravity/.local/share/signal-monograph/audio/bgm/`](file:///home/antigravity/.local/share/signal-monograph/audio/bgm/) (or an explicitly licensed/user-supplied track).
> 2. **Synced tactile Foley/SFX** from [`/home/antigravity/.local/share/signal-monograph/audio/sfx/`](file:///home/antigravity/.local/share/signal-monograph/audio/sfx/) locked to every visual cut, marker wipe, card slide, stamp slam, shutter strobe, riser, counter land, and reveal.
> 3. **Beat-drop & silence-drop editing** — risers build into deliberate `0.3–1.0 s` BGM cutouts immediately before major twists or KPI slams.
> 4. **2-pass linear FFmpeg `loudnorm` mastering** to **`-14.0 LUFS` / `TP=-1.5` (post-AAC `≤ -1.0 dBTP`) / `48 kHz` stereo**.

---

## 1. The 5-Beat Hook & Narrative Arc

Target runtime for short-form social reels/explainers: **`45–90 s`** (corpus median `55.9 s`, P25–P75 `38–75 s`). Zero throat-clearing (*"Hey guys, welcome back"* is banned).

| Beat | Window | Function | Examples from Corpus |
|---|---|---|---|
| **1. Contrarian / Shock Hook** | `0–3 s` | Frame-1 paradox, bold correction, cold mystery, or massive stat (first visual cut/hit `≤ 1.1 s` — pair with `whip_pan` / `impact_boom`) | *"Sam Altman is not the actual founder of OpenAI."* · *"93 billion dollars — the biggest IPO ever..."* · *"Einstein's last words are lost forever."* · *"A plane took off from Malaysia and vanished."* |
| **2. Signature Pivot** | `3–8 s` | Compact 3–7 word bridge locking viewer curiosity (BGM enters cleanly or drops a beat) | **`"Let me explain."`** · **`"So why does it matter?"`** · **`"Follow the dates."`** · **`"To understand this, let's take Netflix, for example."`** · **`"Look closely."`** |
| **3. Mental Model / Analogy** | `8–35 s` | 1-step tactile metaphor turning abstract concepts concrete (`paper_slide`, `marker_wipe`, `ui_pop`) | Netflix streaming → GPU rental · Personal assistant's 2 income sources → AI ad commission · Chessboard → startup quits · Hand-outlined photo → GTA synthetic data |
| **4. Proof / Escalation** | `35–55 s` | Dated headlines, filings, maps, ratios, real UI screenshots (`cc0_slr_burst`, `data_tick`, `radar_ping`, `stamp_slam`) | `$906.6 B`, `52.57%`, `12 yrs vs 47 yrs`, `20 GW vs 1,000 GW`, `206,626` signatures, `1,000,000` tokens |
| **5. Reframe / Loop Closer** | Final `5–10 s` | Sharp thesis punchline, zoomed-out takeaway, debate scale, or minimal `1–2 s` brand card (`riser_2s` → silence → `sub_drop`) | *"That gap is finally shrinking."* · *"Stroke of genius or biggest mistake?"* · Clean 4-point orange sparkle + lowercase wordmark (NO *"like & subscribe"* bloat) |

---

## 2. Empirical Audio Mastering Targets

Across all 30 unique reference clips, integrated loudness sits in an extraordinarily tight band (`-14.8` to `-14.0 LUFS`, median **`-14.25 LUFS`**). However, 12+ source clips overshoot `0.0 dBTP` (up to **`+2.3 dBTP`**). **Signal Monograph fixes that clipping while preserving exact perceived loudness:**

| Parameter | Target | Corpus Reference |
|---|---|---|
| Integrated Loudness | **`-14.0 LUFS`** (`±0.3 LU`) | `-14.25` median (`-14.8` to `-14.0`) |
| True Peak Ceiling (Post-AAC) | **`≤ -1.0 dBTP`** (hard rule! Master Pass 2 at `TP=-1.5`) | Source clips clipped up to `+2.3 dBTP` — never allow! |
| Sample Rate / Channels | **`48 kHz`**, stereo AAC (`192 kbps` or `256 kbps`) | Broadcast / YouTube / Reels standard |
| Loudness Range (LRA) | `6–8 LU` (`LRA=7` in `loudnorm`) | Tight controlled social mix |
| Speech Density | **`0.93–0.99`** (`parchment`/`dossier`/`diorama`); **`0.44–0.90`** allowed for dramatic `dispatch` breaths | Median `0.97` (`0.44` outlier proves silence multiplies emotional payoff) |
| Spectral Centroid | **`1300–1700 Hz`** (`dispatch` / noir weight) · **`1700–2050 Hz`** (`parchment` / tech clarity) | Corpus median `1669 Hz` (`1219–2147 Hz`) |
| Music Bed BPM | **`110–125 BPM`** sweet spot (`85–105` slow tension · `134–170` double-time urgency) | Corpus median `117.2 BPM` (`85.2–170.5`) |
| BGM Level vs VO | **`-18 dB` to `-22 dB`** tucked underneath VO (sidechain-ducked during speech) | Speech stays 100% intelligible |

---

## 3. Built-In Reusable Audio Library (`48 kHz` Stereo `pcm_s24le`)

**Root directory:** [`/home/antigravity/.local/share/signal-monograph/audio/`](file:///home/antigravity/.local/share/signal-monograph/audio/)  
**Builder / Mixer Script:** [`build_audio_assets.py`](file:///home/antigravity/.agents/skills/signal-monograph/scripts/build_audio_assets.py) (deterministic seed `20260417`, reproducible offline via `/home/antigravity/.local/share/video-tools-venv/bin/python`)  
**Index & Provenance:** [`manifest.json`](file:///home/antigravity/.local/share/signal-monograph/audio/manifest.json) · [`CREDITS.md`](file:///home/antigravity/.local/share/signal-monograph/audio/CREDITS.md)

### 3.1 Seamless Loopable BGM Beds (`bgm/`) — 3 Synthesized Studio Beds

All 3 BGM beds are multi-layer procedural compositions (chords, bass, ostinato, filtered percussion, circular room reverb, circular ping-pong delay, circular master EQ carving `-3 dB` around `2.7–2.9 kHz` for VO intelligibility, subtle tape saturation, `-3.0 dBFS` peak normalization) built over exact integer bar lengths so looping has virtually zero seam delta (`0.0008–0.0032`):

| File (`bgm/`) | Sub-mode | BPM | Length | Key & Texture | Spectral Centroid |
|---|---|---|---|---|---|
| `parchment_pulse_117bpm.wav` | `parchment` (default explainer) | **`117.0`** | `16` bars (`32.821 s`) | `Dm9→Bbmaj7→Fmaj9→C6/9` · warm Rhodes, muted marimba/kalimba 8th ostinato, rounded sub-bass, brushed rim/shaker | `1879.5 Hz` |
| `dispatch_tension_124bpm.wav` | `dispatch` (urgent news/tech) | **`124.0`** | `16` bars (`30.968 s`) | `Cm→Abmaj7→Fm9→G7sus4` · 16th muted bass pulse, clockwork telegraph ticks, dark analog pad, dry punchy kit | `1224.4 Hz` |
| `dossier_noir_92bpm.wav` | `dossier` (archive/mystery) | **`92.0`** | `12` bars (`31.304 s`) | `Em9→Cmaj7→Am9→B7b9` · felt piano, bowed dark pad, double-bass swell, subtle vinyl crackle, tape drift, vibes | `643.2 Hz` |

> **Sub-mode tip for `diorama`:** Use `parchment_pulse_117bpm.wav` for clean product/architecture builds or `dispatch_tension_124bpm.wav` for high-stakes kinetic teardowns.

### 3.2 Tactile Foley & SFX Pack (`sfx/`) — 18 Synthesized + 2 Real Wikimedia PD/CC0 Clips

Keep SFX dry, close-mic, and generally **`2–6 dB` softer than VO peak** (`gain_db: -3` to `-8` on impacts, `-6` to `-12` on ticks/slides). Every cue is trimmed tightly with zero dead head silence:

| Visual / Editorial Event | File (`sfx/`) | Dur | Provenance | Placement Tip |
|---|---|---|---|---|
| Fast slide / wipe / headline swap | `whoosh_fast.wav` | `0.34 s` | Synthesized | Start `0.06–0.10 s` *before* frame cut |
| Gentle card drift / chart reveal | `whoosh_soft.wav` | `0.68 s` | Synthesized | Smooth R→L motion, low-mid cushion |
| High-energy camera whip-pan cut | `whip_pan.wav` | `0.25 s` | Synthesized | Pair with directional blur rack |
| Archive page / dossier flip | `paper_flip.wav` | `0.40 s` | Synthesized | Sync curl peak to mid-turn frame |
| Polaroid / receipt / card desk slide | `paper_slide.wav` | `0.46 s` | Synthesized | Slight L/R pan matching card vector |
| Signal Amber highlighter wipe | `marker_wipe.wav` | `0.42 s` | Synthesized | Span exact bar-wipe animation duration |
| Single frame snap / evidence freeze | `camera_shutter.wav` | `0.19 s` | Synthesized | Tight SLR mechanical mirror slap |
| Vintage analog shutter double-click | `cc0_holga_shutter.wav` | `1.74 s` | **Real PD (Wikimedia)** | Holga 120S (`nl:User:Doitashimashite`, 2006) |
| Sub-0.5 s archival strobe burst | `cc0_slr_burst.wav` | `1.76 s` | **Real CC0 (Wikimedia)** | DSLR ~5.5 fps burst (`User:Smial`) — gold for `dispatch` |
| Rubber stamp / red X / `VERIFIED` slam | `stamp_slam.wav` | `0.34 s` | Synthesized | Layer with `2–4 px` camera shake |
| Giant KPI stat / counter land | `sub_drop.wav` | `1.38 s` | Synthesized | `118→34 Hz` + 2nd harmonic audible on phones |
| Act title / climax reveal hit | `impact_boom.wav` | `1.85 s` | Synthesized | Fire immediately *after* silence drop |
| Quick twist build (pre-drop) | `riser_2s.wav` | `2.00 s` | Synthesized | End right at `silence_window` start |
| Major act-climax build (pre-drop) | `riser_4s.wav` | `4.00 s` | Synthesized | Cut hard into `0.3–1.0 s` silence → `impact_boom` |
| CRT scanline / VHS slice reveal | `glitch_short.wav` | `0.23 s` | Synthesized | Keep subtle (`-8` to `-12 dB`) |
| Typewriter / dossier caption reveal | `typewriter_tick.wav` | `0.11 s` | Synthesized | Vary `pan` slightly across bursts |
| Terminal line / counter / node tick | `data_tick.wav` | `0.08 s` | Synthesized | Rhythmic bursts (`8–12 Hz`) for counters |
| UI badge / callout / node pop | `ui_pop.wav` | `0.15 s` | Synthesized | Clean woody bubble pop (no cartoon chirp) |
| Map pin / coordinate lock sonar | `radar_ping.wav` | `1.15 s` | Synthesized | Great for dark `dispatch` / `dossier` maps |
| Archival 16mm/35mm reel transition | `film_gate.wav` | `0.29 s` | Synthesized | Pair with sprocket flash / grain pop |

---

## 4. Beat-Drop & Silence-Drop Editing Rules

Great Signal Monograph pacing uses **musical tension and sudden absence of sound**:
1. **Cut on the transient/bar:** Snap major visual scene swaps, dark↔cream polarity flips, and KPI slams to the BGM beat grid (`parchment` `117 BPM` = `0.513 s/beat`, `dispatch` `124 BPM` = `0.484 s/beat`, `dossier` `92 BPM` = `0.652 s/beat`).
2. **Riser → Silence → Drop:** Before the single biggest twist or thesis stat, run `riser_2s.wav` (or `riser_4s.wav`), mute BGM cleanly for **`0.30–1.00 s`** (let the VO line sit naked in dead air!), then slam back in with `impact_boom.wav` + `sub_drop.wav` + BGM downbeat.
3. **Never stack conflicting bright SFX on consonants:** When VO is dense (`0.95+`), tuck `marker_wipe`, `paper_slide`, and `whoosh_soft` slightly lower (`-8` to `-12 dB`) and save louder impacts (`-2` to `-5 dB`) for phrase gaps and cuts.
4. **Rebuild / verify pack anytime:**
   ```bash
   /home/antigravity/.local/share/video-tools-venv/bin/python \
     /home/antigravity/.agents/skills/signal-monograph/scripts/build_audio_assets.py \
     --fetch-cc0 --verify
   ```
   (Drop `--fetch-cc0` when running fully offline; all 3 BGM beds and 18 core SFX regenerate identically.)

---

## 5. Turnkey Mixing & 2-Pass Mastering Recipes

### 5.1 Recommended: `build_audio_assets.py --mix`

Handles seamless BGM looping, optional `silence-windows` beat drops, smooth VO-driven sidechain ducking (`-19 dB` base + `-6 dB` active speech duck), frame-accurate stereo SFX event placement (`gain_db` / `pan`), and strict **2-pass linear FFmpeg `loudnorm`** (`I=-14`, `TP=-1.5`, `LRA=7`, `48 kHz` stereo `pcm_s24le`):

```bash
/home/antigravity/.local/share/video-tools-venv/bin/python \
  /home/antigravity/.agents/skills/signal-monograph/scripts/build_audio_assets.py \
  --mix \
  --bgm dispatch_tension_124bpm \
  --bgm-gain-db -19.0 \
  --duck-db -6.0 \
  --voice voiceover.wav \
  --voice-offset 0.15 \
  --silence-windows '[[18.2, 18.8]]' \
  --events sfx_events.json \
  --target-lufs -14.0 \
  --target-tp -1.5 \
  --out mastered_48k.wav
```

Where `sfx_events.json` is a JSON array (names resolve directly from `sfx/`):
```json
[
  { "t": 0.00, "sfx": "whip_pan", "gain_db": -5.0, "pan": -0.25 },
  { "t": 0.90, "sfx": "marker_wipe", "gain_db": -7.0 },
  { "t": 2.40, "sfx": "cc0_slr_burst", "gain_db": -6.0 },
  { "t": 16.20, "sfx": "riser_2s", "gain_db": -6.0 },
  { "t": 18.80, "sfx": "impact_boom", "gain_db": -2.5 },
  { "t": 18.80, "sfx": "sub_drop", "gain_db": -3.5 }
]
```

### 5.2 Standalone FFmpeg Sidechain-Ducking + 2-Pass `loudnorm`

If mixing directly inside an FFmpeg graph with `/usr/local/bin/ffmpeg` (`8.1.4`):

```bash
# Step A — Sidechain-duck looped BGM underneath VO (add SFX inputs via adelay + amix)
/usr/local/bin/ffmpeg -y \
  -i voiceover.wav \
  -stream_loop -1 -i /home/antigravity/.local/share/signal-monograph/audio/bgm/parchment_pulse_117bpm.wav \
  -filter_complex "\
    [0:a]aresample=48000,aformat=channel_layouts=stereo,asplit=2[vo_sc][vo_mix];\
    [1:a]aresample=48000,aformat=channel_layouts=stereo,volume=-18dB[bgm_in];\
    [bgm_in][vo_sc]sidechaincompress=threshold=0.02:ratio=5:attack=35:release=260:makeup=1[bgm_duck];\
    [vo_mix][bgm_duck]amix=inputs=2:duration=first:normalize=0[out]" \
  -map "[out]" -c:a pcm_s24le raw_mix.wav

# Step B — Pass 1: measure LUFS, TP, LRA, thresh
/usr/local/bin/ffmpeg -hide_banner -i raw_mix.wav \
  -af loudnorm=I=-14:TP=-1.5:LRA=7:print_format=json \
  -f null -

# Step C — Pass 2: apply exact linear normalization using Pass 1 JSON values
/usr/local/bin/ffmpeg -y -i raw_mix.wav \
  -af "loudnorm=I=-14:TP=-1.5:LRA=7:measured_I=${I}:measured_TP=${TP}:measured_LRA=${LRA}:measured_thresh=${THRESH}:offset=${OFFSET}:linear=true:print_format=summary,aresample=48000" \
  -c:a pcm_s24le mastered_48k.wav
```

### 5.3 Final MP4 AAC Mux & Mandatory Post-AAC QA Check

Lossy AAC encoding can introduce **`+0.2` to `+0.6 dB`** inter-sample true-peak overshoot. Always verify `ebur128` **after** encoding to AAC:

```bash
# Mux mastered 48k WAV into final H.264 MP4
/usr/local/bin/ffmpeg -y -i video_silent.mp4 -i mastered_48k.wav \
  -c:v copy -c:a aac -b:a 256k -ar 48000 -ac 2 -shortest final.mp4

# Mandatory post-AAC loudness & true-peak check (must hit I ≈ -14.0 ±0.3 LUFS, Peak ≤ -1.0 dBTP!)
/usr/local/bin/ffmpeg -hide_banner -nostats -i final.mp4 \
  -af ebur128=peak=true -f null -
```
If post-AAC peak exceeds `-1.0 dBTP`, lower Pass 2 `TP` (e.g. `-1.8` or `-2.0`) and re-encode.
__SM_EOF_06_5304357059__

write_if_changed "$USER_HOME/.agents/skills/signal-monograph/references/qa-checklist.md" "0644" <<'__SM_EOF_07_8D874EEBA8__'
# Signal Monograph v2 — Pre-Delivery QA Checklist

Run **every** gate below before delivering any video. Fix failures and re-verify (do not ship broken drafts).

## 1. Stream, Container & Encoding Verification (`ffprobe`)

```bash
/usr/local/bin/ffprobe -v error \
  -show_entries format=duration,size,bit_rate:stream=codec_type,codec_name,width,height,r_frame_rate,pix_fmt,sample_rate,channels \
  -of json output.mp4
```

- [ ] **Video codec:** `h264`, pixel format **`yuv420p`** (universal playback compatibility).
- [ ] **Resolution (native full-bleed, zero baked letterbox bars):**
  - `9:16` → `1080×1920` (or `720×1280` draft)
  - `16:9` → `1920×1080`
  - `4:3` → `1440×1080`
  - `2:1` → `1920×960`
- [ ] **Frame rate:** `24`, `25`, or `30 fps` CFR matching chosen sub-mode (`dispatch` = `24–25 fps`; `parchment`/`dossier`/`diorama` = `24–30 fps`).
- [ ] **Audio codec:** `aac`, **`48000 Hz`**, stereo (`2` channels).
- [ ] **Duration:** Matches intended script/storyboard (`±0.2 s`).

## 2. Broadcast Loudness, True-Peak & Mandatory BGM/SFX Check (`ebur128`)

```bash
/usr/local/bin/ffmpeg -nostats -i output.mp4 \
  -filter_complex ebur128=peak=true -f null - 2>&1 | tail -n 15
```

- [ ] **Integrated loudness (`I`):** **`-14.0 LUFS ± 0.5 LU`** (`-14.5` to `-13.5`).
- [ ] **True peak (`Peak`):** **`≤ -1.0 dBTP`** (hard ceiling — **post-AAC**!). If `> -1.0 dBTP`, lower loudnorm Pass 2 `TP` to `-1.5` and re-mux.
- [ ] **Mandatory BGM Bed Present & Ducked:** Verify a non-empty sub-mode-matched BGM track (`/home/antigravity/.local/share/signal-monograph/audio/bgm/` or user/licensed track) is mixed underneath VO (`-18` to `-22 dB` sidechain-ducked; intentional `0.3–1.0 s` twist drops allowed).
- [ ] **Layered Foley/SFX Synced:** Verify audio stems/build script trigger SFX cues (`/home/antigravity/.local/share/signal-monograph/audio/sfx/`) on visual cuts, marker wipes, stamp slams, zooms/whooshes, shutter strobes, risers, and reveals — no dry VO-only exports.
- [ ] **No unintended clipping, buzz, clicks, or dead air `>0.6 s`** (unless an intentional dramatic silence beat is scripted).

## 3. Media Provenance & Licensing Gate (`CREDITS.json` / `CREDITS`)

- [ ] **Real Stock + Nano Banana Hybrid Mix:** Verify the film uses real free-internet stock video/images (`scripts/fetch_stock.py`) and/or bespoke Nano Banana (`generate_image`) stills animated as B-roll — not 100% flat synthetic vector boxes unless explicitly requested by the user.
- [ ] **`CREDITS.json` / `CREDITS` Complete:** Every external stock clip/image lists source URL, license (`CC0`, `PD`, `CC-BY`, etc.), author/agency, and SHA-256 hash. Every Nano Banana generated plate is explicitly tagged as AI-generated (`generate_image`). Audio tracks/SFX provenance matches `/home/antigravity/.local/share/signal-monograph/audio/CREDITS.md` (no fabricated credits).
- [ ] **Zero Watermarks / Logos / Bypassed Gates:** No stock preview watermarks, ShutterStock/Getty/TikTok logos, or unintended browser/YouTube chrome.

## 4. Automated Readcheck (When Using `explainer-video`)

```bash
node /home/antigravity/.cache/doorlessai/explainer-video/core/render/readcheck.mjs \
  <project-dir-or-html> --aspect <16:9|9:16|both>
```

- [ ] `"passed": true` (zero text clipped near frame edges, zero label overlap `>32%`, zero blank/frozen frames).

## 5. High-Energy Motion Cadence & Keyframe Visual Inspection

Extract evenly spaced keyframes (plus densely sampled pairs on fast transitions if needed) and inspect them visually with `view_file`:

```bash
/usr/local/bin/ffmpeg -y -i output.mp4 -vf "fps=1/2" -frames:v 8 qa_frame_%02d.png
```

Check every inspected frame and cut sequence against these hard v2 invariants:

- [ ] **No Static Slide Stretches (`>3.0 s`):** Verify continuous visual energy — fresh visual beat, camera move/whip-pan, Z-depth blur rack, kinetic type slam, animated B-roll plate, or annotation every **`1.2–2.5 s`**. Compare consecutive 2 s frames to confirm unmistakable motion progression.
- [ ] **Zero Baked AI Text:** Inspect every Nano Banana (`generate_image`) plate closely — zero mangled rasterized words, fake signage, or baked typography. 100% of text is crisp vector HTML/Canvas/SVG.
- [ ] **Dual Polarity:** Warm tactile parchment (`#E7DECF`/`#E9E2DA`/`#EAE6E3`) or matte obsidian-slate (`#1E1F24`/`#1E2226`/`#08080C`) — no flat un-textured `#000`/`#FFF` glare or neon cyberpunk gradients.
- [ ] **Single-Accent Discipline:** One hero chromatic accent dominates (`≥90%` of accent weight). No rainbow charts or 3+ competing saturated hues.
- [ ] **WCAG Contrast Verified:**
  - Zero small `#DF702A` body text directly on cream `#E7DECF` (`2.43:1` FAIL).
  - Highlighter bars place **dark `#1B1A1D` ink ON `#DF702A` / `#EEE22A`** (`5.35:1+` AA).
  - Small warm labels on cream `#E7DECF` use `#B85200` (`3.71:1` AA Large) or `#1B1A1D` (`12.99:1` AAA).
  - Muted metadata/captions/footers on dark `#1E1F24` use `#8E8C93` (`4.95:1` AA), **not** `#6B6A72` (`3.08:1` FAIL).
  - Primary body text `≥ 4.5:1`; display text `≥ 3.0:1`.
- [ ] **Vector-Only Typography & Zero Typos:** Crisp anti-aliased installed Google Fonts (no fallback monospace/Times drift!), zero missing glyphs, zero spelling errors in titles, labels, dates, or captions.
- [ ] **Caption Compliance:**
  - `9:16` (`parchment`/`dossier`): matte-black pill `#1B1A1D`, `#FCFCFB` text, `1–3 words`, `y = 80–85%` (clear of bottom platform chrome!).
  - `16:9` (`dispatch`): bare floating text, center-locked during `>45 cpm` bursts, `1–4 words`.
  - `diorama`: Figma-style `#3556A3` bounding box with 4 hollow white corner nodes on active keyword.
- [ ] **Safe Zones & Breathing Room:** Top `10–12%`, bottom `14–16%` (`9:16`), and sides `7–8%` (`9:16`) / `5–6%` (`16:9`) respect clearance; `45–65%` open canvas in `parchment` without feeling static; no flash frames exceeding `0.50` white opacity.
- [ ] **Zero Source Artifacts:** No laptop bezel/dark room framing, no AE marketplace demo outros, no baked black letterbox bars, no AI-mangled text.

## 6. Clean Workspace Hygiene

- [ ] Remove temporary `qa_frame_*.png` probe files before final delivery (or store only in project scratch folder).
__SM_EOF_07_8D874EEBA8__

write_if_changed "$USER_HOME/.agents/skills/signal-monograph/references/media-and-sourcing.md" "0644" <<'__SM_EOF_08_54294066EA__'
# Signal Monograph v2 — Media Sourcing, Nano Banana & Compositing Guide

Signal Monograph v2 replaces pure-code placeholder rectangles with a **hybrid editorial media pipeline**: genuine archival footage & photography, bespoke **zero-text** Nano Banana (`generate_image`) art plates animated as smooth B-roll, and 100% crisp vector-rendered typography & motion graphics composited on top.

## 1. Priority Asset Waterfall (Strict Order)

Work down this waterfall for every visual beat. Only move to the next tier when the higher tier cannot supply a clean, license-safe, high-resolution asset matching the beat.

| Tier | Source | Tooling / Access | Notes |
|---:|---|---|---|
| **1. First-Party** | User-uploaded files, workspace assets, or Google Drive files | Local path or `gdrive` plugin | Highest authority. Always verify resolution, aspect ratio, and rights before use. |
| **2. Free Open Stock** | **Wikimedia Commons**, **NASA Image & Video Library**, **Internet Archive** *(Prelinger/NASA/**FedFlix**/CC/PD)*; **Destockd** (`https://destockd.com/` — manual CLIP visual search across 41,000+ FedFlix shots; *respect `robots.txt` `Disallow: /api/` — never scrape `/api/`*); **Archival-Footage** (`https://archival-footage.com/` — user-recommended source; unreachable from this remote VM, supply clips via Drive/upload); plus optional keyed hooks (**Pexels**, **Pixabay**, **Unsplash**) when `PEXELS_API_KEY`, `PIXABAY_API_KEY`, or `UNSPLASH_ACCESS_KEY` exist in env | `/home/antigravity/.agents/skills/signal-monograph/scripts/fetch_stock.py` | Watermark-free, no-key-required by default. Always logs SHA-256, source URL, author, and license into `CREDITS.json`. |
| **3. Nano Banana** | Bespoke studio illustrations, historical/editorial scene reconstructions, product macros, or abstract textures via **`generate_image`** | `generate_image` tool → save to `generated/` → animate via `fetch_stock.py animate-still` | Use whenever free stock lacks the exact shot, period, angle, or art direction. **Strictly zero baked text.** |

> **Hard rule:** Never scrape watermarked preview sites (Getty, Shutterstock, iStock, Alamy, Adobe Stock, Pond5 previews), never scrape paths disallowed by `robots.txt` (e.g. `destockd.com/api/`), never bypass login walls/CAPTCHAs/rate-limits, and never invent or guess license attributions.

---

## 2. `fetch_stock.py` Workflow & Cache Layout

Default local cache root: `/home/antigravity/.local/share/signal-monograph/media/`
(or pass `--out-dir <project>/media` for isolated per-project builds).

```
media/
├── CREDITS.json        # SHA-256 dedup & licensing ledger (canonical provenance)
├── raw/images/         # Original downloaded stock photos
├── raw/videos/         # Original downloaded stock clips (.mp4 / .webm / .ogv)
├── generated/          # Nano Banana (generate_image) zero-text PNG plates
├── prepped/            # Native full-bleed, letterbox-free, graded B-roll MP4s
└── manifests/          # Saved search --save-results JSON manifests
```

### Key Subcommands

```bash
SCRIPT=/home/antigravity/.agents/skills/signal-monograph/scripts/fetch_stock.py

# 1) Search free no-key open APIs (auto-enables Pexels/Pixabay/Unsplash if env keys exist)
$SCRIPT search "apollo earthrise" --type image --source all --limit 5 \
  --save-results /home/antigravity/.local/share/signal-monograph/media/manifests/earth.json

# Search public-domain/CC video clips on Internet Archive (Prelinger / FedFlix — upstream of destockd.com) & NASA
$SCRIPT search "rocket launch" --type video --source nasa,archive --ia-collection prelinger --limit 5 \
  --save-results /home/antigravity/.local/share/signal-monograph/media/manifests/launch.json

# Search FedFlix directly (13,556+ U.S. government archival films; check rights on Archive page)
$SCRIPT search "space" --type video --source archive --ia-collection FedFlix --limit 5 \
  --save-results /home/antigravity/.local/share/signal-monograph/media/manifests/fedflix.json

# 2) Download with min-resolution check, SHA-256 deduplication & CREDITS.json update
$SCRIPT download --from-results /home/antigravity/.local/share/signal-monograph/media/manifests/earth.json \
  --index 0 --min-width 800 --min-height 600

# Optional: record a direct open-license URL explicitly
$SCRIPT download --url "https://example.org/pd_photo.jpg" \
  --provider wikimedia --title "Subject Name" --author "Author" \
  --license "CC0 1.0" --source-url "https://example.org/page"

# 3) Prep real stock video → native full-bleed (auto-strips black letterbox bars!) + grade
$SCRIPT prep-video raw/videos/launch.mp4 -o prepped/launch_dispatch.mp4 \
  --aspect 16:9 --fps 30 --start 2.0 --duration 4.0 \
  --grade dispatch --vignette --credits CREDITS.json

# 4) Animate any static photo or Nano Banana PNG → butter-smooth sub-pixel B-roll MP4
$SCRIPT animate-still generated/hero_plate.png -o prepped/hero_dolly.mp4 \
  --aspect 16:9 --duration 3.5 --fps 30 --move dolly-in \
  --grade parchment --vignette --origin nano-banana --credits CREDITS.json

# 5) Verify every cached asset against CREDITS.json SHA-256 hashes
$SCRIPT credits --credits-file /home/antigravity/.local/share/signal-monograph/media/CREDITS.json --verify
```

### Supported Editorial Grades (`--grade`)

| Grade | Best Sub-Mode | Visual Character |
|---|---|---|
| `none` | Any | Clean resize/crop only (use when preserving true documentary color) |
| `desat` | `parchment` | Muted saturation (`0.28×`), subtle S-curve keeping Signal Amber `#DF702A` dominant |
| `bw` | `parchment` / `dispatch` | Weighted monochrome archival plate with lifted matte blacks |
| `bw-halftone` | `dossier` / `parchment` | Crisp B&W + anti-moiré 45°-rotated Ben-Day dot screen (`16 px` pitch at 1080p) |
| `obsidian` | Dark beats / `parchment` | Matte obsidian `#1E1F24` shadows, cool slate midtones, desaturated highlights |
| `parchment` | `parchment` | Warm cream `#E7DECF` highlights, lowered contrast (`0.94×`) ready for dark ink overlays |
| `dispatch` | `dispatch` | Crushed deep void `#08080C` blacks, high-contrast desaturated archival cinema |
| `dossier` | `dossier` | Charcoal `#1F1F1F` to newsprint `#DAD9D4` forensic contrast curve |

### Supported Still-to-B-Roll Moves (`animate-still --move`)

Uses exact float32 sub-pixel `cv2.warpAffine` (`INTER_CUBIC`) with Newton-Raphson cubic-bezier easing piped straight to FFmpeg H.264 `yuv420p` (zero integer `zoompan` jitter):

- `ken-burns-in` / `ken-burns-out`: smooth linear drift (`1.00 → 1.12` / `1.14 → 1.00`)
- `pan-left` / `pan-right` / `pan-up` / `pan-down`: overscanned parallax pan (`1.14×`, zero black edges)
- `dolly-in` / `dolly-out`: snappy `cubic-bezier(0.22, 1, 0.36, 1)` push/pull (`1.00 ↔ 1.22–1.24`)
- `whip-in`: high-energy `1.42 → 1.00` whip-zoom settle with directional motion blur over the opening `0.24 s`
- `focus-rack`: Z-depth Gaussian blur rack (`σ 14 → 0 px`) into crisp focus
- `strobe-plate`: fast `dispatch` micro-push + opening 2-frame exposure punch + analog film grain

---

## 3. Nano Banana (`generate_image`) Zero-Baked-Text Protocol

Whenever Tier 1 (user/Drive) and Tier 2 (free open stock) cannot deliver the exact shot, generate a clean still with **`generate_image`**, save it into `media/generated/`, and animate it with `animate-still` (or CSS/Three.js 2.5D transforms).

### Mandatory Zero-Text Prompt Rules

AI-baked typography causes misspelled gibberish (`"Sony Maciva"`, `"cutomers"` — a real artifact found in the reference corpus). **Every `generate_image` prompt MUST enforce:**

1. **Explicitly forbid text** at the end of every prompt:
   > *"Absolutely NO text, NO letters, NO words, NO numbers, NO captions, NO logos, NO watermarks, NO signage, NO UI labels anywhere in the image. Pure clean blank surfaces where labels or documents appear."*
2. **Match target aspect ratio natively** via `AspectRatio` (`16:9`, `9:16`, `4:3`, `1:1`) — never generate `1:1` and heavily crop out 55% of the frame for a `9:16` Short.
3. **Art-direct for Signal Monograph surfaces:**
   - **`parchment`:** warm cream studio background (`#E7DECF`), matte tactile paper feel, soft directional window-blind shadow, low saturation (`0.10–0.20`), subtle studio lighting, optional single `#DF702A` amber accent prop (e.g., anodized dial, wax seal, tape strip).
   - **`dispatch`:** high-contrast editorial film photograph, deep obsidian shadows (`#08080C`), dramatic rim lighting, subtle 35mm grain, desaturated palette.
   - **`dossier`:** overhead forensic tabletop flat-lay, archival paper textures, muted newsprint tones, sharp side lighting, blank evidence tags/cards (vector text overlaid later).
   - **`diorama`:** isometric miniature architectural cutaway or brushed-metal industrial macro on clean twilight navy (`#0D0C10`/`#191F4A`) studio stage with blueprint lighting.
4. **Add ALL words, numbers, stamps, UIchrome, mastheads, and charts in code** (HTML/SVG/Canvas/Three.js with installed Google Fonts).
5. **Visual inspection gate:** inspect every generated PNG before animating — if ANY stray letters, fake UI digits, or logos appear on packaging/screens/signs, regenerate or crop/mask them out cleanly.

### Example Prompt Template (Cutout / Hero Plate)

```
Editorial studio macro photograph of a vintage mechanical analog frequency analyzer on a clean warm parchment cream tabletop (#E7DECF), soft diagonal gobo window sunlight shadows, muted desaturated matte charcoal and brushed aluminum materials, one small anodized signal-amber (#DF702A) dial, shallow depth of field, tactile paper grain aesthetic. Absolutely NO text, NO numbers, NO dial markings, NO letters, NO logos, NO brand names, NO watermarks anywhere in the image.
```

### Converting Generated Stills into Dynamic Video Beats

- **Documentary / subtle beat (`2.5–4.5 s`):** `animate-still --move ken-burns-in` or `dolly-in --grade desat --vignette`
- **High-energy reveal (`1.0–2.0 s`):** `animate-still --move whip-in --grade dispatch` + sync `whoosh_fast.wav` + `sub_drop.wav`
- **Evidence arrival (`2.0–3.5 s`):** `animate-still --move focus-rack --grade parchment` + overlay vector highlighter wipe + `marker_wipe.wav`
- **Rapid montage burst (`0.25–0.45 s`):** `animate-still --move strobe-plate --duration 0.35 --grade bw-halftone` + sync `camera_shutter.wav` / `film_gate.wav`
- **2.5D Parallax (Lemo-Opuscar / HTML / Three.js):** place subject cutout on foreground layer (`scale 1.0 → 1.08`, translate `±18 px`), background plate moving slower (`0.4×` speed) with slight Gaussian blur (`2–6 px`), and vector dashed connectors/callouts locked to foreground coordinates.

---

## 4. Compositing Recipes (Stock/Generated + 100% Vector Text)

Combine real media with Signal Monograph's crisp typography in **FFmpeg**, **Lemo-Opuscar**, or **Explainer-Video**:

1. **Desaturated B&W Cutout on Accent Anchor (`parchment`):**
   - Grade portrait/object `--grade bw` (or `bw-halftone`), remove background (clean matte mask or soft feathered cutout), mount over a solid `#DF702A` circle anchor (`12–25%` bleed) or white-rimmed die-cut sticker outline (`6–10 px` `#FCFCFB`). Pair with giant ghosted serif/condensed background year (`1964`) at `10–14%` opacity.
2. **Polaroid Pin-Up (`parchment` / `dossier`):**
   - White card frame (`#FCFCFB`, `16 px` side/top border, `52 px` bottom chin), tilted `±2°–6°`, soft shadow (`0 12px 32px rgba(0,0,0,0.18)`), inner photo graded `desat`/`bw`. Place handwritten vector label in `Caveat` inside the bottom chin.
3. **Primary-Source News Receipt (`parchment` / `dossier`):**
   - Tilted crisp white card containing real screenshot/scan OR clean vector typeset quote. Apply **peripheral Z-depth Gaussian blur** outside the active quote band. Sweep a left-to-right `#DF702A` or `#EEE22A` highlighter bar **behind `#1B1A1D` dark ink** (`5.35:1` AA).
4. **CRT / Scanline & Glitch Frame (`dispatch` / `retro-dev`):**
   - Inset real `prepped/` stock clip inside thin `#565659` bezel with 4 corner L-brackets (`creativeslice7`/`mosycreate`). Overlay subtle horizontal scanlines (`6–10%` opacity, `2–4 px` pitch) and brief `2–3` frame horizontal slice offset synced with `glitch_short.wav`.
5. **50/50 Split-Screen B-Roll & Triptych (`16:9` / `9:16`):**
   - Pair live prepped archival clip on left (`bw`/`dispatch`) with crisp animated UI/metric card or modern clip on right (`parchment`/`diorama`), separated by a `1 px` `#53504F` hairline divider. For `dispatch` climax waves, run 3-column vertical strips cycling `0.3–0.5 s` clips offset by 1 beat.
6. **Ben-Day Halftone Dot Plate / Wipe:**
   - Use `--grade bw-halftone` (45° rotated `16 px` cell pitch at 1080p to prevent moiré) for historical maps, eyes, or archival reveals. Avoid dot spacing `< 12 px` at 1080p.

---

## 5. Hard Licensing, Safety & Artifact Rules

- **No watermarks or stock-site logos:** Inspect downloaded images and sampled video frames. Immediately delete any clip bearing Getty, Shutterstock, iStock, Envato, AE template chrome, or corner news bugs (unless intentionally framing a tiny verified primary-source receipt).
- **No fabricated credits:** Every asset in `CREDITS.json` must preserve the real `provider`, `source_url`, `author`, `license`, and `sha256`. Unknown licenses must be marked `"Unknown — verify before publishing"` and cleared before release.
- **No AI-baked text:** Zero misspelled signs, fake chart axes, or garbled newspaper headlines inside generated stills.
- **No baked black letterbox/pillarbox bars:** Always run `prep-video` (auto-crop enabled by default) and `animate-still` to export native full-bleed `16:9` (`1920×1080`), `9:16` (`1080×1920`), `4:3` (`1440×1080`), or `2:1` (`1920×960`), SAR `1:1`.
- **No anti-bot or access-control bypasses:** If a remote host returns HTTP `401`, `403`, `429`, or a CAPTCHA/HTML interstitial, stop cleanly, report the block, and fall back to another open API or Nano Banana.
- **Check WCAG contrast over media:** Never place raw `#DF702A` small text over cream or midtone footage (`2.43:1` fail). Use `#1B1A1D` ink inside `#DF702A` highlight pills (`5.35:1` AA) or scrim footage with a dark `#1E1F24`/`#08080C` gradient wash (`50–75%` opacity) under `#F0EBE3` light text.
__SM_EOF_08_54294066EA__

write_if_changed "$USER_HOME/.agents/skills/signal-monograph/references/corpus-index.md" "0644" <<'__SM_EOF_09_FFD155164E__'
# Signal Monograph — Reference Corpus Index (30 Unique Clips + 1 Duplicate)

Complete inventory of the Google Drive folder `Refrence style vid zip` (`1YoMmRAfBfSwLRiTmFDFLywjAtaxxDdAS`, **31 MP4 files**, `254,229,141` B total, **30 unique clips** totaling `1,687.83 s` / `28.13 min` across **12 creators**).

> **Duplicate Excluded:** `itswylvo_14051009_133621570.mp4` (`7,162,580` B) is **byte-identical** (`sha256: d190ba5e4f825c27cbfcc3ba756cfe08ff546ade123cec6791fa915e2ee2bd78`) to `itswylvo_14051009_133605721.mp4`.

## Creator Group Summary

| Creator | Unique Clips | Dur (s) | Aspect(s) | Avg cpm | Lum | Sat | Avg LUFS | Sub-Mode Mapping |
|---|---:|---:|---|---:|---:|---:|---:|---|
| `saasflash` | 10 | 667.2 | `9:16`, `16:9` | 21.9 | 0.50 | 0.17 | -14.1 | `parchment` (primary flagship) + `retro-dev` + `dispatch` hybrid |
| `vadimvisuals` | 4 | 57.2 | `9:16` (inner `16:9`) | 4.5 | 0.16* | 0.62* | -14.2 | `diorama` (*bezel-distorted capture — excluded!*) |
| `earn.edits` | 3 | 130.9 | `9:16` | 18.8 | 0.35 | 0.17 | -14.6 | `dossier` (*AE promo outros excluded!*) |
| `metromedia.house` | 3 | 256.1 | `16:9` | 67.2 | 0.32 | 0.33 | -14.4 | `dispatch` (core high-tempo editorial cinema) |
| `itswylvo` | 2 | 72.7 | `16:9` | 41.6 | 0.35 | 0.35 | -14.1 | `dispatch` (`133602903`) + `parchment` launch-UI (`133605721`) |
| `mosycreate` | 2 | 56.3 | `16:9`, `4:3` | 11.6 | 0.41 | 0.16 | -14.4 | `parchment` gallery (`021658542`) + `fintech-launch` (`021713625`) |
| `creativeslice7` | 1 | 37.0 | `16:9` | 35.7 | 0.54 | 0.22 | -14.6 | `dispatch` (`kinetic-zine` variant) |
| `dopemotionzone` | 1 | 55.6 | `4:3` | 90.7 | 0.30 | 0.46 | -14.3 | `dispatch` (hyper-montage financial thriller) |
| `orgn.media` | 1 | 87.1 | `16:9` | 37.9 | 0.44 | 0.26 | -14.2 | `dispatch` (archival → vermilion UI bridge) |
| `speedy_devv` | 1 | 92.5 | `9:16` | 8.4 | 0.20 | 0.57 | -14.1 | `diorama` (persistent isometric world + avatar) |
| `tminusonelabs` | 1 | 55.8 | `2:1` | 43.0 | 0.18 | 0.53 | -14.3 | `dispatch` (Univisium cosmic cinema) |
| `usvchq` | 1 | 119.5 | `16:9` | 43.7 | 0.42 | 0.08 | -14.2 | `dispatch` (museum monochrome) |

## All 30 Unique Reference Clips

| # | Safe Stem | Creator | Res (AR) | fps | Dur (s) | cpm | Key Palette | LUFS | BPM | Sp | Key Design Motif Observed |
|---:|---|---|---|---:|---:|---:|---|---:|---:|---:|---|
| 1 | `creativeslice7_14051009_133629527` | `creativeslice7` | `1268×718` (`16:9`) | 30.0 | 36.97 | 35.7 | `#FEFEFE #1B1917 #4B4030` | -14.6 | 94 | 1.00 | High-key white zine canvas, depth-masked type behind subject, curved CRT mask, L-brackets |
| 2 | `dopemotionzone_14051009_133539677` | `dopemotionzone` | `960×720` (`4:3`) | 30.0 | 55.57 | 90.7 | `#101013 #3C3835 #5A6666` | -14.3 | 110 | 0.97 | Corpus max `90.7 cpm`; green dot/bokeh capital motif (`#288122`), glowing centered numerals |
| 3 | `earn.edits_14051009_021725286` | `earn.edits` | `720×1280` (`9:16`) | 30.0 | 46.78 | 19.2 | `#202020 #DAD9D4 #444855` | -14.5 | 144 | 0.99 | MH370 halftone map, jetliner seat-dot matrix, cassette waveform, yellow marker newspaper |
| 4 | `earn.edits_14051009_021828479` | `earn.edits` | `720×1280` (`9:16`) | 30.0 | 43.14 | 18.1 | `#1F1F1F #3B3D3F #DBDDDE` | -14.6 | 125 | 0.99 | Single-hue hazard yellow (`#EEE22A`) over monochrome grain, mugshot wall, white-stroked SEAL ring |
| 5 | `earn.edits_14051009_133554842` | `earn.edits` | `720×1280` (`9:16`) | 30.0 | 40.96 | 19.0 | `#222824 #DADCDC #AFA7A2` | -14.8 | 125 | 0.99 | Cutout doctor walking between doors (visual pun), green descending chart, crimson cutting mat |
| 6 | `itswylvo_14051009_133602903` | `itswylvo` | `1280×720` (`16:9`) | 24.0 | 27.62 | 67.3 | `#08080C #454343 #292527` | -14.1 | 170 | 0.44 | Apollo mock-doc sincerity, 4-up NASA split, deliberate 56% silence/SFX, *The Wylvo Times* broadsheet |
| 7 | `itswylvo_14051009_133605721` | `itswylvo` | `1280×720` (`16:9`) | 30.0 | 45.12 | 16.0 | `#F1F0F3 #0C0914 #281E31` | -14.1 | 117 | 0.89 | Satirical launch-keynote UI, indigo-magenta dot grid, waffle charts (`183/100`), lasso bounding box |
| 8 | `metromedia.house_14051009_133428110` | `metromedia.house` | `1276×718` (`16:9`) | 24.0 | 75.79 | 72.8 | `#030509 #171A1E #2E4045` | -14.4 | 110 | 0.96 | Deep teal-obsidian void, amber telemetry (`#B46A08`), 4 corner fiducial squares, bare center captions |
| 9 | `metromedia.house_14051009_133559215` | `metromedia.house` | `1276×718` (`16:9`) | 25.0 | 84.03 | 67.8 | `#0A070A #938984 #C1B9B4` | -14.5 | 134 | 0.98 | Dark/light CAD blueprints (Cybertruck/Porsche), CRT chess overlay, tactical arrows, gold highlight |
| 10 | `metromedia.house_14051009_133915239` | `metromedia.house` | `1276×720` (`16:9`) | 23.976 | 96.27 | 61.1 | `#0D0C10 #6E5353 #312E3B` | -14.3 | 104 | 0.94 | Pixel-block de-blur transition, corkboard Polaroid w/ handwritten red underline, 4×4 DOF portrait grid |
| 11 | `mosycreate_14051009_021658542` | `mosycreate` | `960×720` (`4:3`) | 30.0 | 27.92 | 2.1 | `#D8D2CE #020202 #B7B3B0` | -14.4 | 134 | 0.82 | Museum stone paper (`sat 0.043`), hairline L-brackets, fingerprint closer (*letterbox excluded*) |
| 12 | `mosycreate_14051009_021713625` | `mosycreate` | `1280×720` (`16:9`) | 30.0 | 28.39 | 21.1 | `#1F201C #080504 #464736` | -14.3 | 94 | 0.92 | Dark glassmorphic trading cards, glowing green candlesticks (`#4F9C49`), red X stamps, ASCII matrix |
| 13 | `orgn.media_14051009_133533257` | `orgn.media` | `1276×718` (`16:9`) | 24.0 | 87.12 | 37.9 | `#EAE6E3 #0D090A #342E30` | -14.2 | 94 | 0.93 | Einstein CRT scanlines/glitch, engravings & papyrus → radial halftone iris → coral (`#FB5206`) UI |
| 14 | `saasflash_14051009_022559960` | `saasflash` | `1276×718` (`16:9`) | 24.0 | 80.92 | 40.0 | `#020302 #1C1F18 #444137` | -14.3 | 117 | 0.95 | General Magic archival montage, orange headline marker wipe, pink court ink wash, curved arrow |
| 15 | `saasflash_14051009_022632313` | `saasflash` | `720×1280` (`9:16`) | 24.0 | 74.53 | 7.2 | `#E8E0D2 #030405 #27282C` | -14.1 | 104 | 0.99 | OpenAI cream parchment (`64%`), amber coin stack, dashed orthogonal portrait graph, ghost `?` |
| 16 | `saasflash_14051009_022722243` | `saasflash` | `720×1280` (`9:16`) | 25.0 | 73.67 | 51.3 | `#0B0B0B #292628 #858080` | -14.2 | 110 | 0.97 | Dark noir B&W interview collage, single orange keyword captions, curved arrow to pill badge |
| 17 | `saasflash_14051009_022750395` | `saasflash` | `1276×718` (`16:9`) | 30.0 | 87.07 | 31.7 | `#010101 #F3EDE8 #AFA69E` | -14.3 | 125 | 0.93 | Dune film-essay hybrid, black lowercase intertitles (`Let me explain.`), 50/50 split, frosted glass UI |
| 18 | `saasflash_14051009_022825654` | `saasflash` | `720×1280` (`9:16`) | 25.0 | 58.93 | 19.4 | `#EAE0D2 #1E1B20 #C9BDB2` | -14.1 | 85 | 0.97 | Diagonal gobo window-blind shadows on cream, solid orange circle halo, staggered kinetic closer |
| 19 | `saasflash_14051009_022834610` | `saasflash` | `720×1280` (`9:16`) | 24.0 | 56.05 | 20.3 | `#DCD5C6 #373533 #A19F9E` | -14.2 | 125 | 0.99 | Fine drafting graph-paper cream grid, amber bounding-box timer, dual bar race (`52.57%`) |
| 20 | `saasflash_14051009_022906438` | `saasflash` | `720×1280` (`9:16`) | 30.0 | 62.34 | 26.0 | `#1B1A1D #E0D8CD #FCFBFC` | -14.0 | 117 | 0.99 | Cream ↔ obsidian polarity toggle, matte `#1E1F24` 3D GPU stage, `#EF7933` pie wedge & highlighter |
| 21 | `saasflash_14051009_022943105` | `saasflash` | `720×1280` (`9:16`) | 24.0 | 57.42 | 16.7 | `#DFD7C2 #F9F5F2 #53504F` | -14.1 | 117 | 0.99 | Signature `#DF702A` disc behind B&W cutouts, `P.A.` eye label bar, dashed radar rings, sparkline card |
| 22 | `saasflash_14051009_023002820` | `saasflash` | `720×1280` (`9:16`) | 24.0 | 62.20 | 1.9 | `#E6DFD8 #FCFCFB #C2B3A7` | -14.1 | 117 | 1.00 | Pure continuous-canvas world (`1.9 cpm`, `30.0 spikes/m`), ghosted `Medicine`, hairline KPI compare |
| 23 | `saasflash_14051009_023148351` | `saasflash` | `720×1280` (`9:16`) | 30.0 | 54.05 | 4.4 | `#1E2226 #E6E0D5 #D3B5A1` | -14.0 | 117 | 0.93 | Retro-dev slate terminal (`#D67E43` border), `Silkscreen` pixel headers, 4-point orange sparkle end card |
| 24 | `speedy_devv_14051009_133634019` | `speedy_devv` | `720×1280` (`9:16`) | 30.0 | 92.48 | 8.4 | `#0D0C10 #46322A #23274F` | -14.1 | 125 | 0.99 | 3-tier `TERAFAB` isometric world, Figma `#3556A3` bounding-box captions, debate-scale outro |
| 25 | `tminusonelabs_14051009_025706204` | `tminusonelabs` | `1280×640` (`2:1`) | 24.0 | 55.80 | 43.0 | `#0A0509 #2E2A2C #4F5A64` | -14.3 | 170 | 0.81 | Univisium `2:1` void, `42.8 spikes/m`, crimson eye slash (`#D80808`), Kardashev I/II/III meters |
| 26 | `usvchq_14051009_133544991` | `usvchq` | `1280×720` (`16:9`) | 25.0 | 119.49 | 43.7 | `#080808 #E0DEDB #B9B7B5` | -14.2 | 144 | 0.99 | Strict museum monochrome (`sat 0.08`), serif + condensed-sans spread, spaced words + `█` cursor |
| 27 | `vadimvisuals_sony_motion_graphics_720p` | `vadimvisuals` | `720×1280` (`9:16`) | 30.0 | 12.10 | 9.9 | `#050307 #32323D #C2BBB5` | -14.3 | 104 | 0.91 | Table-drop tilt from concrete shelves onto cyan Sony blueprint mat (*laptop bezel excluded*) |
| 28 | `vadimvisuals_14051009_021642444` | `vadimvisuals` | `720×1280` (`9:16`) | 30.0 | 15.09 | 4.0 | `#020104 #171525 #122E64` | -14.3 | 99 | 0.93 | Spotlighted hero-object swap (`56.25 spikes/m` in 1 cut!), navy glow → crimson cliffhanger |
| 29 | `vadimvisuals_14051009_021646433` | `vadimvisuals` | `720×1280` (`9:16`) | 30.0 | 15.02 | 4.0 | `#030105 #5D4F54 #222530` | -14.2 | 144 | 0.94 | 3D map diorama zooming out into taped Polaroid pinboard w/ dashed trajectory & `Caveat` label |
| 30 | `vadimvisuals_14051009_021651870` | `vadimvisuals` | `720×1280` (`9:16`) | 30.0 | 14.97 | 0.0 | `#050205 #376895 #253249` | -14.2 | 117 | 0.99 | Zero-cut nested-frame pull-out: desk → newspaper → moon → green screen → CRT living room |
__SM_EOF_09_FFD155164E__

write_if_changed "$USER_HOME/.agents/skills/signal-monograph/scripts/fetch_stock.py" "0755" <<'__SM_EOF_10_C108B1ED49__'
#!/home/antigravity/.local/share/video-tools-venv/bin/python
"""Signal Monograph v2 — Free Stock Media Sourcing & B-Roll Prep Pipeline.

Sources watermark-free, open-license stock photos and videos from no-key public
APIs (Wikimedia Commons, NASA Image & Video Library, Internet Archive), with
optional env-var hooks for Pexels, Pixabay, and Unsplash when API keys exist.

Subcommands:
  search         Search open stock sources and optionally save a JSON manifest.
  download       Download media from a search manifest, direct URL, or query;
                 enforces min resolution, SHA-256 dedup, and CREDITS.json ledger.
  prep-video     Crop/scale stock video to native 16:9 / 9:16 / 4:3 / 2:1 with
                 zero baked black letterbox bars and optional editorial grade.
  animate-still  Convert any photo or Nano Banana (generate_image) PNG into a
                 smooth, deterministic sub-pixel Ken Burns / pan / dolly /
                 whip-in / focus-rack / strobe-plate MP4 clip via OpenCV+FFmpeg.
  credits        Inspect or SHA-256 verify a CREDITS.json provenance ledger.

Respects API terms, robots policies, and rate limits. Never fabricates credits,
strips watermarks, or bypasses CAPTCHAs/bot checks.
"""

from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import html
import json
import math
import os
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.parse
from pathlib import Path
from typing import Any, Callable

import cv2
import numpy as np
import requests
from PIL import Image, ImageOps

# ---------------------------------------------------------------------------
# Constants & Defaults
# ---------------------------------------------------------------------------

SCHEMA_VERSION = "2.0.0"
DEFAULT_CACHE_DIR = Path("/home/antigravity/.local/share/signal-monograph/media")
FFMPEG = shutil.which("ffmpeg") or "/usr/local/bin/ffmpeg"
FFPROBE = shutil.which("ffprobe") or "/usr/local/bin/ffprobe"
USER_AGENT = (
    "SignalMonographMediaPipeline/2.0 "
    "(local editorial asset tool; respects rate limits)"
)

ASPECT_PRESETS: dict[str, tuple[int, int]] = {
    "16:9": (1920, 1080),
    "9:16": (1080, 1920),
    "4:3": (1440, 1080),
    "2:1": (1920, 960),
    "1:1": (1080, 1080),
}

GRADES = (
    "none",
    "desat",
    "bw",
    "bw-halftone",
    "obsidian",
    "parchment",
    "dispatch",
    "dossier",
)

ANIMATE_MOVES = (
    "ken-burns-in",
    "ken-burns-out",
    "pan-left",
    "pan-right",
    "pan-up",
    "pan-down",
    "dolly-in",
    "dolly-out",
    "whip-in",
    "focus-rack",
    "strobe-plate",
)

EASINGS = ("ease_out", "swiss", "ease_in_out", "linear")

ALLOWED_IMAGE_EXTS = {".jpg", ".jpeg", ".png", ".webp"}
ALLOWED_VIDEO_EXTS = {".mp4", ".webm", ".ogv", ".mov", ".m4v"}

ALLOWED_IMAGE_MIMES = {"image/jpeg", "image/jpg", "image/png", "image/webp"}
ALLOWED_VIDEO_MIMES = {
    "video/mp4",
    "video/webm",
    "video/ogg",
    "application/ogg",
    "video/quicktime",
    "video/x-m4v",
}

BLOCKED_LICENSE_SUBSTRINGS = (
    "non-free",
    "nonfree",
    "fair use",
    "copyrighted",
    "all rights reserved",
    "permission only",
    "restricted",
    "editorial only",
    "watermark",
)

FREE_LICENSE_SUBSTRINGS = (
    "public domain",
    "pd-",
    "pd ",
    "cc0",
    "cc-zero",
    "creative commons",
    "cc by",
    "cc-by",
    "cc sa",
    "cc-sa",
    "no known copyright",
    "usgov",
    "nasa",
    "pexels",
    "pixabay",
    "unsplash",
    "mit",
    "bsd",
    "gfdl",
    "fal",
    "open government",
)

# ---------------------------------------------------------------------------
# General Utilities
# ---------------------------------------------------------------------------


def utc_now_iso() -> str:
    return dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def strip_html(text: str | None) -> str:
    if not text:
        return ""
    cleaned = re.sub(r"<[^>]+>", " ", str(text))
    cleaned = html.unescape(cleaned)
    return re.sub(r"\s+", " ", cleaned).strip()


def slugify(text: str, max_len: int = 48) -> str:
    s = re.sub(r"[^a-zA-Z0-9]+", "_", text.strip().lower()).strip("_")
    return (s[:max_len].strip("_")) or "asset"


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        while chunk := f.read(1024 * 1024):
            h.update(chunk)
    return h.hexdigest()


def ensure_ffmpeg() -> None:
    if not Path(FFMPEG).exists():
        raise RuntimeError(f"FFmpeg not found at {FFMPEG}")
    if not Path(FFPROBE).exists():
        raise RuntimeError(f"FFprobe not found at {FFPROBE}")


def parse_aspect_dims(aspect: str, width: int | None, height: int | None) -> tuple[int, int]:
    if width and height:
        # Ensure even dimensions for yuv420p H.264
        w = width if width % 2 == 0 else width + 1
        h = height if height % 2 == 0 else height + 1
        return w, h
    if aspect not in ASPECT_PRESETS:
        raise ValueError(
            f"Unsupported aspect '{aspect}'. Choose from {sorted(ASPECT_PRESETS)} or pass --width/--height."
        )
    return ASPECT_PRESETS[aspect]


def matches_orientation(w: int | None, h: int | None, orientation: str) -> bool:
    if orientation == "any" or not w or not h:
        return True
    ratio = w / h
    if orientation == "landscape":
        return ratio >= 1.15
    if orientation == "portrait":
        return ratio <= 0.87
    if orientation == "square":
        return 0.87 < ratio < 1.15
    return True


def is_license_acceptable(license_text: str, strict: bool = True) -> bool:
    low = (license_text or "").lower().strip()
    if any(b in low for b in BLOCKED_LICENSE_SUBSTRINGS):
        return False
    if not strict:
        return True
    if not low or low == "unknown":
        return False
    return any(f in low for f in FREE_LICENSE_SUBSTRINGS)


def make_session() -> requests.Session:
    s = requests.Session()
    s.headers.update({"User-Agent": USER_AGENT, "Accept": "application/json, */*;q=0.8"})
    return s


def request_json(
    session: requests.Session,
    url: str,
    params: dict[str, Any] | None = None,
    headers: dict[str, str] | None = None,
    timeout: int = 20,
) -> Any:
    resp = session.get(url, params=params, headers=headers, timeout=timeout)
    if resp.status_code in (401, 403, 429):
        raise RuntimeError(
            f"HTTP {resp.status_code} from {url} — access denied or rate-limited; "
            "stopping cleanly (no bot/CAPTCHA bypass)."
        )
    resp.raise_for_status()
    ctype = (resp.headers.get("Content-Type") or "").lower()
    if "html" in ctype:
        raise RuntimeError(
            f"Expected JSON from {url} but received HTML ({ctype}); possible interstitial/CAPTCHA."
        )
    return resp.json()


def is_html_or_error_bytes(content_type: str, head: bytes) -> bool:
    ct = (content_type or "").lower()
    if any(t in ct for t in ("text/html", "application/xhtml", "application/json")):
        return True
    stripped = head.lstrip().lower()
    if stripped.startswith((b"<!doctype html", b"<html", b"<head", b"<?xml version=\"1.0\"?>\n<error")):
        return True
    return False


# ---------------------------------------------------------------------------
# Credits Ledger
# ---------------------------------------------------------------------------


def load_credits(credits_path: Path) -> dict[str, Any]:
    if not credits_path.exists():
        return {
            "schema_version": SCHEMA_VERSION,
            "updated_at": utc_now_iso(),
            "assets": [],
        }
    with credits_path.open("r", encoding="utf-8") as f:
        data = json.load(f)
    if "assets" not in data or not isinstance(data["assets"], list):
        data["assets"] = []
    return data


def save_credits(credits_path: Path, data: dict[str, Any]) -> None:
    credits_path.parent.mkdir(parents=True, exist_ok=True)
    data["schema_version"] = SCHEMA_VERSION
    data["updated_at"] = utc_now_iso()
    fd, tmp_name = tempfile.mkstemp(prefix=".credits_", suffix=".json", dir=str(credits_path.parent))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(data, f, indent=2, ensure_ascii=False)
            f.write("\n")
        os.replace(tmp_name, credits_path)
    except Exception:
        if os.path.exists(tmp_name):
            os.unlink(tmp_name)
        raise


def find_credit_by_sha256(credits_path: Path, digest: str) -> dict[str, Any] | None:
    data = load_credits(credits_path)
    for asset in data["assets"]:
        if asset.get("sha256") == digest:
            return asset
    return None


def find_credit_by_path(credits_path: Path, target_path: Path) -> dict[str, Any] | None:
    if not credits_path.exists() or not target_path.exists():
        return None
    digest = sha256_file(target_path)
    return find_credit_by_sha256(credits_path, digest)


def upsert_credit(credits_path: Path, entry: dict[str, Any]) -> None:
    data = load_credits(credits_path)
    digest = entry.get("sha256")
    for idx, existing in enumerate(data["assets"]):
        if digest and existing.get("sha256") == digest:
            merged = {**existing, **entry}
            data["assets"][idx] = merged
            save_credits(credits_path, data)
            return
    data["assets"].append(entry)
    save_credits(credits_path, data)


# ---------------------------------------------------------------------------
# Media Probing & Letterbox Detection
# ---------------------------------------------------------------------------


def probe_media(path: Path) -> dict[str, Any]:
    ext = path.suffix.lower()
    if ext in ALLOWED_IMAGE_EXTS:
        with Image.open(path) as img:
            img.load()
            w, h = img.size
            return {
                "media_type": "image",
                "width": int(w),
                "height": int(h),
                "duration_s": None,
                "fps": None,
                "codec": img.format,
                "has_audio": False,
            }

    ensure_ffmpeg()
    cmd = [
        FFPROBE,
        "-v",
        "error",
        "-print_format",
        "json",
        "-show_streams",
        "-show_format",
        str(path),
    ]
    res = subprocess.run(cmd, capture_output=True, text=True, check=False)
    if res.returncode != 0:
        raise RuntimeError(f"ffprobe failed on {path}: {res.stderr.strip()}")
    info = json.loads(res.stdout)
    streams = info.get("streams", [])
    vstream = next((s for s in streams if s.get("codec_type") == "video"), None)
    astream = next((s for s in streams if s.get("codec_type") == "audio"), None)
    if not vstream:
        raise RuntimeError(f"No video stream found in {path}")
    fps_val = None
    r_fps = vstream.get("r_frame_rate") or vstream.get("avg_frame_rate")
    if r_fps and "/" in r_fps:
        num, den = r_fps.split("/", 1)
        if float(den) > 0:
            fps_val = round(float(num) / float(den), 3)
    dur_val = None
    raw_dur = vstream.get("duration") or info.get("format", {}).get("duration")
    if raw_dur is not None:
        try:
            dur_val = round(float(raw_dur), 3)
        except ValueError:
            dur_val = None
    return {
        "media_type": "video",
        "width": int(vstream.get("width", 0)),
        "height": int(vstream.get("height", 0)),
        "duration_s": dur_val,
        "fps": fps_val,
        "codec": vstream.get("codec_name"),
        "sar": vstream.get("sample_aspect_ratio", "1:1"),
        "pix_fmt": vstream.get("pix_fmt"),
        "has_audio": astream is not None,
    }


def detect_letterbox_crop(video_path: Path, dark_thresh: int = 16, min_bar_px: int = 12) -> tuple[int, int, int, int] | None:
    """Sample up to 5 frames and return (x, y, w, h) active content box if baked
    black letterbox/pillarbox bars are consistently present, else None."""
    cap = cv2.VideoCapture(str(video_path))
    if not cap.isOpened():
        return None
    try:
        total = int(cap.get(cv2.CAP_PROP_FRAME_COUNT) or 0)
        fw = int(cap.get(cv2.CAP_PROP_FRAME_WIDTH) or 0)
        fh = int(cap.get(cv2.CAP_PROP_FRAME_HEIGHT) or 0)
        if fw < 32 or fh < 32:
            return None
        sample_indices = (
            [int(total * f) for f in (0.1, 0.3, 0.5, 0.7, 0.9)]
            if total >= 10
            else [0]
        )
        max_profile_y = np.zeros(fh, dtype=np.float32)
        max_profile_x = np.zeros(fw, dtype=np.float32)
        sampled = 0
        for idx in sample_indices:
            cap.set(cv2.CAP_PROP_POS_FRAMES, idx)
            ok, frame = cap.read()
            if not ok or frame is None:
                continue
            gray = cv2.cvtColor(frame, cv2.COLOR_BGR2GRAY)
            # Use 95th percentile per row/col so small subtitles don't fool edge scan,
            # while genuine bright content marks active region.
            max_profile_y = np.maximum(max_profile_y, np.percentile(gray, 95, axis=1))
            max_profile_x = np.maximum(max_profile_x, np.percentile(gray, 95, axis=0))
            sampled += 1
        if sampled == 0:
            return None
        active_y = np.where(max_profile_y > dark_thresh)[0]
        active_x = np.where(max_profile_x > dark_thresh)[0]
        if len(active_y) < fh * 0.45 or len(active_x) < fw * 0.45:
            # Frame is overwhelmingly dark/night scene — avoid destructive auto-crop
            return None
        top = int(active_y[0])
        bottom = int(active_y[-1]) + 1
        left = int(active_x[0])
        right = int(active_x[-1]) + 1
        has_bar = (
            top >= min_bar_px
            or (fh - bottom) >= min_bar_px
            or left >= min_bar_px
            or (fw - right) >= min_bar_px
        )
        if not has_bar:
            return None
        cw = right - left
        ch = bottom - top
        # Even dimensions for codec cleanliness
        cw -= cw % 2
        ch -= ch % 2
        left -= left % 2
        top -= top % 2
        return (left, top, cw, ch)
    finally:
        cap.release()


def check_frame_edges_black(video_path: Path, dark_thresh: float = 6.0, flat_std: float = 2.0) -> dict[str, Any]:
    """Quick QA check verifying exported video has no flat baked black letterbox bars."""
    cap = cv2.VideoCapture(str(video_path))
    if not cap.isOpened():
        return {"ok": False, "reason": "unreadable"}
    try:
        total = int(cap.get(cv2.CAP_PROP_FRAME_COUNT) or 0)
        cap.set(cv2.CAP_PROP_POS_FRAMES, max(0, total // 2))
        ok, frame = cap.read()
        if not ok or frame is None:
            return {"ok": False, "reason": "empty frame"}
        gray = cv2.cvtColor(frame, cv2.COLOR_BGR2GRAY)
        h, w = gray.shape
        band = max(4, min(h, w) // 80)
        strips = {
            "top": gray[:band, :],
            "bottom": gray[-band:, :],
            "left": gray[:, :band],
            "right": gray[:, -band:],
        }
        means = {k: float(s.mean()) for k, s in strips.items()}
        stds = {k: float(s.std()) for k, s in strips.items()}
        bars = [k for k in strips if means[k] < dark_thresh and stds[k] < flat_std]
        return {
            "ok": len(bars) == 0,
            "suspected_dark_edges": bars,
            "edge_luma": {k: round(v, 2) for k, v in means.items()},
            "edge_std": {k: round(v, 2) for k, v in stds.items()},
        }
    finally:
        cap.release()


# ---------------------------------------------------------------------------
# Search Providers
# ---------------------------------------------------------------------------


def _wikimedia_query_one(
    session: requests.Session,
    query: str,
    kind: str,
    limit: int,
    min_w: int,
    min_h: int,
    orientation: str,
    strict_license: bool,
) -> list[dict[str, Any]]:
    filetype_clause = "filetype:bitmap" if kind == "image" else "filetype:video"
    params = {
        "action": "query",
        "generator": "search",
        "gsrnamespace": 6,
        "gsrsearch": f"{filetype_clause} {query}",
        "gsrlimit": min(50, max(limit * 3, 10)),
        "prop": "imageinfo",
        "iiprop": "url|size|mime|extmetadata|mediatype",
        "format": "json",
    }
    data = request_json(session, "https://commons.wikimedia.org/w/api.php", params=params)
    pages = list(data.get("query", {}).get("pages", {}).values())
    pages.sort(key=lambda p: p.get("index", 9999))
    results: list[dict[str, Any]] = []
    for p in pages:
        ii_list = p.get("imageinfo") or []
        if not ii_list:
            continue
        ii = ii_list[0]
        mime = (ii.get("mime") or "").lower()
        if kind == "image" and mime not in ALLOWED_IMAGE_MIMES:
            continue
        if kind == "video" and mime not in ALLOWED_VIDEO_MIMES:
            continue
        w = ii.get("width")
        h = ii.get("height")
        if kind == "image" and ((w and w < min_w) or (h and h < min_h)):
            continue
        if kind == "video" and ((w and w < min(min_w, 480)) or (h and h < min(min_h, 270))):
            continue
        if not matches_orientation(w, h, orientation):
            continue
        em = ii.get("extmetadata") or {}
        lic_short = strip_html(em.get("LicenseShortName", {}).get("value"))
        lic_terms = strip_html(em.get("UsageTerms", {}).get("value"))
        license_label = lic_short or lic_terms or "unknown"
        if not is_license_acceptable(f"{lic_short} {lic_terms}", strict=strict_license):
            continue
        artist = (
            strip_html(em.get("Artist", {}).get("value"))
            or strip_html(em.get("Credit", {}).get("value"))
            or strip_html(em.get("Attribution", {}).get("value"))
            or "Unknown creator (see Wikimedia page)"
        )
        desc = strip_html(em.get("ImageDescription", {}).get("value"))[:280]
        dl_url = ii.get("url") or ""
        if not dl_url:
            continue
        page_title = p.get("title", "")
        page_url = ii.get("descriptionurl") or (
            "https://commons.wikimedia.org/wiki/" + urllib.parse.quote(page_title.replace(" ", "_"))
        )
        results.append(
            {
                "id": f"wikimedia:{page_title}",
                "provider": "wikimedia",
                "media_type": kind,
                "title": page_title.removeprefix("File:"),
                "author": artist,
                "license": license_label,
                "license_url": strip_html(em.get("LicenseUrl", {}).get("value")),
                "page_url": page_url,
                "download_url": dl_url,
                "width": w,
                "height": h,
                "duration_s": round(float(ii["duration"]), 2) if ii.get("duration") else None,
                "mime": mime,
                "description": desc,
                "query": query,
                "asset_manifest_url": None,
                "archive_identifier": None,
            }
        )
        if len(results) >= limit:
            break
    return results


def search_wikimedia(
    session: requests.Session,
    query: str,
    media_type: str,
    limit: int,
    min_w: int,
    min_h: int,
    orientation: str,
    strict_license: bool,
) -> list[dict[str, Any]]:
    kinds = ["image", "video"] if media_type == "all" else [media_type]
    out: list[dict[str, Any]] = []
    for k in kinds:
        out.extend(
            _wikimedia_query_one(session, query, k, limit, min_w, min_h, orientation, strict_license)
        )
    return out[:limit] if media_type != "all" else out


def search_nasa(
    session: requests.Session,
    query: str,
    media_type: str,
    limit: int,
    min_w: int,
    min_h: int,
    orientation: str,
    strict_license: bool,
) -> list[dict[str, Any]]:
    del min_w, min_h, orientation, strict_license  # resolved at download from collection manifest
    params: dict[str, Any] = {
        "q": query,
        "page_size": min(50, max(limit * 2, 10)),
    }
    if media_type in ("image", "video"):
        params["media_type"] = media_type
    else:
        params["media_type"] = "image,video"
    data = request_json(session, "https://images-api.nasa.gov/search", params=params)
    items = data.get("collection", {}).get("items", [])
    results: list[dict[str, Any]] = []
    for item in items:
        dlist = item.get("data") or []
        if not dlist:
            continue
        d = dlist[0]
        mtype = d.get("media_type", "")
        if mtype not in ("image", "video"):
            continue
        nasa_id = d.get("nasa_id", "")
        href = item.get("href", "")
        if not nasa_id or not href:
            continue
        author = d.get("photographer") or d.get("center") or "NASA"
        results.append(
            {
                "id": f"nasa:{nasa_id}",
                "provider": "nasa",
                "media_type": mtype,
                "title": strip_html(d.get("title") or nasa_id),
                "author": strip_html(author),
                "license": "Public Domain (NASA Media Usage Guidelines — verify third-party notices)",
                "license_url": "https://www.nasa.gov/nasa-brand-center/images-and-media/",
                "page_url": f"https://images.nasa.gov/details/{urllib.parse.quote(nasa_id)}",
                "download_url": "",  # resolved lazily from asset_manifest_url
                "width": None,
                "height": None,
                "duration_s": None,
                "mime": "image/jpeg" if mtype == "image" else "video/mp4",
                "description": strip_html(d.get("description"))[:280],
                "query": query,
                "asset_manifest_url": href,
                "archive_identifier": None,
            }
        )
        if len(results) >= limit:
            break
    return results


def resolve_nasa_asset(session: requests.Session, manifest_url: str, media_type: str) -> str:
    urls = request_json(session, manifest_url, timeout=20)
    if not isinstance(urls, list) or not urls:
        raise RuntimeError(f"Empty NASA asset manifest: {manifest_url}")
    clean = [u for u in urls if isinstance(u, str) and u.startswith("http")]
    if media_type == "image":
        prefs = ["~large.jpg", "~medium.jpg", "~orig.jpg", "~orig.png", ".jpg", ".png"]
    else:
        # Prefer high-quality derivative mp4 before huge multi-GB orig masters
        prefs = ["~large.mp4", "~medium.mp4", "~orig.mp4", "~mobile.mp4", ".mp4"]
    for p in prefs:
        for u in clean:
            if u.lower().endswith(p) and "thumb" not in u.lower() and "metadata" not in u.lower():
                return u.replace("http://", "https://", 1) if u.startswith("http://images-assets.nasa.gov") else u
    raise RuntimeError(f"No suitable {media_type} URL found in NASA manifest {manifest_url}")


def search_archive(
    session: requests.Session,
    query: str,
    media_type: str,
    limit: int,
    min_w: int,
    min_h: int,
    orientation: str,
    strict_license: bool,
    ia_collection: str | None = None,
) -> list[dict[str, Any]]:
    del min_w, min_h, orientation  # resolved at download from item metadata
    mt_clause = (
        "mediatype:image"
        if media_type == "image"
        else "mediatype:movies"
        if media_type == "video"
        else "(mediatype:movies OR mediatype:image)"
    )
    parts = [f"({query})", mt_clause]
    if ia_collection:
        parts.append(f"collection:{ia_collection}")
    if strict_license:
        parts.append(
            "(licenseurl:*publicdomain* OR licenseurl:*creativecommons* OR collection:prelinger OR collection:nasa OR collection:FedFlix)"
        )
    params = {
        "q": " AND ".join(parts),
        "fl[]": ["identifier", "title", "creator", "licenseurl", "mediatype", "description", "downloads"],
        "sort[]": "downloads desc",
        "rows": min(50, max(limit * 2, 10)),
        "output": "json",
    }
    data = request_json(session, "https://archive.org/advancedsearch.php", params=params)
    docs = data.get("response", {}).get("docs", [])
    results: list[dict[str, Any]] = []
    for doc in docs:
        ident = doc.get("identifier")
        if not ident:
            continue
        raw_mt = doc.get("mediatype", "")
        norm_mt = "video" if raw_mt == "movies" else "image" if raw_mt == "image" else ""
        if not norm_mt:
            continue
        lic_url = doc.get("licenseurl") or ""
        if isinstance(lic_url, list):
            lic_url = lic_url[0] if lic_url else ""
        if lic_url:
            if "publicdomain" in lic_url.lower():
                lic_label = "Public Domain (Internet Archive licenseurl)"
            elif "creativecommons" in lic_url.lower():
                lic_label = f"Creative Commons ({lic_url})"
            else:
                lic_label = lic_url
        else:
            # Never fabricate a license — mark explicitly for verification
            lic_label = "Verify on Internet Archive page (collection-scoped)"
        creator = doc.get("creator") or "Unknown creator (see Archive page)"
        if isinstance(creator, list):
            creator = ", ".join(str(c) for c in creator[:3])
        desc = doc.get("description") or ""
        if isinstance(desc, list):
            desc = " ".join(str(x) for x in desc)
        results.append(
            {
                "id": f"archive:{ident}",
                "provider": "archive",
                "media_type": norm_mt,
                "title": strip_html(str(doc.get("title") or ident)),
                "author": strip_html(str(creator)),
                "license": lic_label,
                "license_url": str(lic_url),
                "page_url": f"https://archive.org/details/{urllib.parse.quote(ident)}",
                "download_url": "",  # resolved lazily from archive_identifier
                "width": None,
                "height": None,
                "duration_s": None,
                "mime": "video/mp4" if norm_mt == "video" else "image/jpeg",
                "description": strip_html(str(desc))[:280],
                "query": query,
                "asset_manifest_url": None,
                "archive_identifier": ident,
            }
        )
        if len(results) >= limit:
            break
    return results


def resolve_archive_asset(
    session: requests.Session,
    identifier: str,
    media_type: str,
    max_mb: float,
) -> tuple[str, dict[str, Any]]:
    meta = request_json(session, f"https://archive.org/metadata/{urllib.parse.quote(identifier)}")
    if meta.get("is_dark") or meta.get("metadata", {}).get("access-restricted-item") == "true":
        raise RuntimeError(f"Internet Archive item '{identifier}' is restricted/dark; skipping cleanly.")
    files = meta.get("files") or []
    max_bytes = int(max_mb * 1024 * 1024)
    candidates: list[tuple[int, int, str]] = []
    for fobj in files:
        name = fobj.get("name") or ""
        low = name.lower()
        if any(skip in low for skip in ("__ia_thumb", "_thumb", "spectrogram", ".gif", ".asr.")):
            continue
        if fobj.get("private") in (True, "true", "True"):
            continue
        try:
            size = int(fobj.get("size") or 0)
        except ValueError:
            size = 0
        if max_bytes > 0 and size > max_bytes:
            continue
        ext = Path(low).suffix
        if media_type == "video" and ext in ALLOWED_VIDEO_EXTS:
            # Prefer clean h.264 mp4
            prio = 0 if ext == ".mp4" else 1 if ext == ".webm" else 2
            candidates.append((prio, -size, name))
        elif media_type == "image" and ext in ALLOWED_IMAGE_EXTS:
            prio = 0 if ext in (".jpg", ".jpeg") else 1 if ext == ".png" else 2
            candidates.append((prio, -size, name))
    if not candidates:
        raise RuntimeError(
            f"No public {media_type} file under {max_mb} MB found in Internet Archive item '{identifier}'."
        )
    candidates.sort()
    chosen = candidates[0][2]
    url = f"https://archive.org/download/{urllib.parse.quote(identifier)}/{urllib.parse.quote(chosen)}"
    md = meta.get("metadata") or {}
    extra = {
        "license_url": md.get("licenseurl") or "",
        "author": md.get("creator") if isinstance(md.get("creator"), str) else ", ".join(md.get("creator", [])[:3]) if isinstance(md.get("creator"), list) else "",
        "title": md.get("title") or identifier,
    }
    return url, extra


def search_pexels(
    session: requests.Session,
    query: str,
    media_type: str,
    limit: int,
    min_w: int,
    min_h: int,
    orientation: str,
    strict_license: bool,
) -> list[dict[str, Any]]:
    del strict_license
    key = os.environ.get("PEXELS_API_KEY", "").strip()
    if not key:
        return []
    headers = {"Authorization": key}
    results: list[dict[str, Any]] = []
    kinds = ["image", "video"] if media_type == "all" else [media_type]
    for kind in kinds:
        if kind == "image":
            params: dict[str, Any] = {"query": query, "per_page": min(40, limit)}
            if orientation in ("landscape", "portrait", "square"):
                params["orientation"] = orientation
            data = request_json(session, "https://api.pexels.com/v1/search", params=params, headers=headers)
            for ph in data.get("photos", []):
                w, h = ph.get("width"), ph.get("height")
                if (w and w < min_w) or (h and h < min_h):
                    continue
                src = ph.get("src") or {}
                dl = src.get("large2x") or src.get("original") or src.get("large")
                if not dl:
                    continue
                results.append(
                    {
                        "id": f"pexels:photo:{ph.get('id')}",
                        "provider": "pexels",
                        "media_type": "image",
                        "title": ph.get("alt") or f"Pexels photo {ph.get('id')}",
                        "author": ph.get("photographer") or "Pexels contributor",
                        "license": "Pexels License (free, no attribution required — verify restrictions)",
                        "license_url": "https://www.pexels.com/license/",
                        "page_url": ph.get("url") or "",
                        "download_url": dl,
                        "width": w,
                        "height": h,
                        "duration_s": None,
                        "mime": "image/jpeg",
                        "description": ph.get("alt") or "",
                        "query": query,
                        "asset_manifest_url": None,
                        "archive_identifier": None,
                    }
                )
        else:
            params = {"query": query, "per_page": min(40, limit)}
            if orientation in ("landscape", "portrait", "square"):
                params["orientation"] = orientation
            data = request_json(session, "https://api.pexels.com/videos/search", params=params, headers=headers)
            for vid in data.get("videos", []):
                files = [f for f in (vid.get("video_files") or []) if f.get("file_type") == "video/mp4"]
                if not files:
                    continue
                # Pick closest to 1080p
                files.sort(key=lambda f: abs((f.get("width") or 0) - 1920))
                best = files[0]
                results.append(
                    {
                        "id": f"pexels:video:{vid.get('id')}",
                        "provider": "pexels",
                        "media_type": "video",
                        "title": f"Pexels video {vid.get('id')}",
                        "author": (vid.get("user") or {}).get("name") or "Pexels contributor",
                        "license": "Pexels License (free, no attribution required — verify restrictions)",
                        "license_url": "https://www.pexels.com/license/",
                        "page_url": vid.get("url") or "",
                        "download_url": best.get("link") or "",
                        "width": best.get("width"),
                        "height": best.get("height"),
                        "duration_s": vid.get("duration"),
                        "mime": "video/mp4",
                        "description": "",
                        "query": query,
                        "asset_manifest_url": None,
                        "archive_identifier": None,
                    }
                )
    return results[:limit] if media_type != "all" else results


def search_pixabay(
    session: requests.Session,
    query: str,
    media_type: str,
    limit: int,
    min_w: int,
    min_h: int,
    orientation: str,
    strict_license: bool,
) -> list[dict[str, Any]]:
    del strict_license
    key = os.environ.get("PIXABAY_API_KEY", "").strip()
    if not key:
        return []
    results: list[dict[str, Any]] = []
    kinds = ["image", "video"] if media_type == "all" else [media_type]
    for kind in kinds:
        if kind == "image":
            params: dict[str, Any] = {
                "key": key,
                "q": query,
                "per_page": min(50, max(3, limit)),
                "safesearch": "true",
                "min_width": min_w,
                "min_height": min_h,
            }
            if orientation in ("landscape", "portrait"):
                params["orientation"] = "horizontal" if orientation == "landscape" else "vertical"
            data = request_json(session, "https://pixabay.com/api/", params=params)
            for hit in data.get("hits", []):
                dl = hit.get("largeImageURL") or hit.get("webformatURL")
                if not dl:
                    continue
                results.append(
                    {
                        "id": f"pixabay:image:{hit.get('id')}",
                        "provider": "pixabay",
                        "media_type": "image",
                        "title": hit.get("tags") or f"Pixabay image {hit.get('id')}",
                        "author": hit.get("user") or "Pixabay contributor",
                        "license": "Pixabay Content License (free — no resale/standalone redistribution)",
                        "license_url": "https://pixabay.com/service/license-summary/",
                        "page_url": hit.get("pageURL") or "",
                        "download_url": dl,
                        "width": hit.get("imageWidth"),
                        "height": hit.get("imageHeight"),
                        "duration_s": None,
                        "mime": "image/jpeg",
                        "description": hit.get("tags") or "",
                        "query": query,
                        "asset_manifest_url": None,
                        "archive_identifier": None,
                    }
                )
        else:
            params = {
                "key": key,
                "q": query,
                "per_page": min(50, max(3, limit)),
                "safesearch": "true",
            }
            data = request_json(session, "https://pixabay.com/api/videos/", params=params)
            for hit in data.get("hits", []):
                vids = hit.get("videos") or {}
                best = vids.get("large") or vids.get("medium") or vids.get("small")
                if not best or not best.get("url"):
                    continue
                results.append(
                    {
                        "id": f"pixabay:video:{hit.get('id')}",
                        "provider": "pixabay",
                        "media_type": "video",
                        "title": hit.get("tags") or f"Pixabay video {hit.get('id')}",
                        "author": hit.get("user") or "Pixabay contributor",
                        "license": "Pixabay Content License (free — no resale/standalone redistribution)",
                        "license_url": "https://pixabay.com/service/license-summary/",
                        "page_url": hit.get("pageURL") or "",
                        "download_url": best["url"],
                        "width": best.get("width"),
                        "height": best.get("height"),
                        "duration_s": hit.get("duration"),
                        "mime": "video/mp4",
                        "description": hit.get("tags") or "",
                        "query": query,
                        "asset_manifest_url": None,
                        "archive_identifier": None,
                    }
                )
    return results[:limit] if media_type != "all" else results


def search_unsplash(
    session: requests.Session,
    query: str,
    media_type: str,
    limit: int,
    min_w: int,
    min_h: int,
    orientation: str,
    strict_license: bool,
) -> list[dict[str, Any]]:
    del strict_license
    key = os.environ.get("UNSPLASH_ACCESS_KEY", "").strip()
    if not key or media_type == "video":
        return []
    headers = {"Authorization": f"Client-ID {key}"}
    params: dict[str, Any] = {"query": query, "per_page": min(30, limit)}
    if orientation in ("landscape", "portrait", "square"):
        params["orientation"] = "squarish" if orientation == "square" else orientation
    data = request_json(session, "https://api.unsplash.com/search/photos", params=params, headers=headers)
    results: list[dict[str, Any]] = []
    for ph in data.get("results", []):
        w, h = ph.get("width"), ph.get("height")
        if (w and w < min_w) or (h and h < min_h):
            continue
        urls = ph.get("urls") or {}
        dl = urls.get("regular") or urls.get("full")
        if not dl:
            continue
        user = ph.get("user") or {}
        results.append(
            {
                "id": f"unsplash:{ph.get('id')}",
                "provider": "unsplash",
                "media_type": "image",
                "title": ph.get("alt_description") or ph.get("description") or f"Unsplash {ph.get('id')}",
                "author": user.get("name") or user.get("username") or "Unsplash photographer",
                "license": "Unsplash License (free; attribution appreciated)",
                "license_url": "https://unsplash.com/license",
                "page_url": (ph.get("links") or {}).get("html") or "",
                "download_url": dl,
                "width": w,
                "height": h,
                "duration_s": None,
                "mime": "image/jpeg",
                "description": ph.get("description") or ph.get("alt_description") or "",
                "query": query,
                "asset_manifest_url": None,
                "archive_identifier": None,
            }
        )
    return results


# ---------------------------------------------------------------------------
# Download Logic
# ---------------------------------------------------------------------------


def guess_extension(url: str, content_type: str, media_type: str) -> str:
    parsed_ext = Path(urllib.parse.urlparse(url).path).suffix.lower()
    if parsed_ext in ALLOWED_IMAGE_EXTS | ALLOWED_VIDEO_EXTS:
        return parsed_ext
    ct = (content_type or "").lower()
    if "jpeg" in ct or "jpg" in ct:
        return ".jpg"
    if "png" in ct:
        return ".png"
    if "webp" in ct:
        return ".webp"
    if "webm" in ct:
        return ".webm"
    if "ogg" in ct:
        return ".ogv"
    if "quicktime" in ct:
        return ".mov"
    if "mp4" in ct or media_type == "video":
        return ".mp4"
    return ".jpg"


def download_item(
    session: requests.Session,
    item: dict[str, Any],
    out_dir: Path,
    min_w: int,
    min_h: int,
    max_mb: float,
    strict_license: bool,
) -> dict[str, Any]:
    credits_path = out_dir / "CREDITS.json"
    dl_url = item.get("download_url") or ""
    provider = item.get("provider") or "direct"
    mtype = item.get("media_type") or "image"

    if not dl_url and provider == "nasa" and item.get("asset_manifest_url"):
        dl_url = resolve_nasa_asset(session, item["asset_manifest_url"], mtype)
    elif not dl_url and provider == "archive" and item.get("archive_identifier"):
        dl_url, extra = resolve_archive_asset(session, item["archive_identifier"], mtype, max_mb)
        if extra.get("license_url") and not item.get("license_url"):
            item["license_url"] = extra["license_url"]
            if "publicdomain" in extra["license_url"].lower():
                item["license"] = "Public Domain (Internet Archive licenseurl)"
            elif "creativecommons" in extra["license_url"].lower():
                item["license"] = f"Creative Commons ({extra['license_url']})"
        if extra.get("author") and "Unknown creator" in item.get("author", ""):
            item["author"] = extra["author"]

    if not dl_url:
        raise RuntimeError(f"No downloadable URL resolved for item {item.get('id')}")

    if strict_license and provider not in ("direct", "archive") and not is_license_acceptable(item.get("license", ""), strict=True):
        raise RuntimeError(f"License '{item.get('license')}' blocked under strict mode for {item.get('id')}")

    subdir = out_dir / "raw" / ("videos" if mtype == "video" else "images")
    subdir.mkdir(parents=True, exist_ok=True)

    max_bytes = int(max_mb * 1024 * 1024) if max_mb > 0 else 0
    resp = session.get(dl_url, stream=True, timeout=45, allow_redirects=True)
    if resp.status_code in (401, 403, 429):
        raise RuntimeError(
            f"HTTP {resp.status_code} downloading {dl_url} — stopped cleanly (no bypass)."
        )
    resp.raise_for_status()

    ctype = resp.headers.get("Content-Type") or ""
    clen = resp.headers.get("Content-Length")
    if max_bytes and clen and clen.isdigit() and int(clen) > max_bytes:
        resp.close()
        raise RuntimeError(
            f"Remote file exceeds --max-mb ({int(clen) / (1024*1024):.1f} MB > {max_mb} MB): {dl_url}"
        )

    ext = guess_extension(resp.url or dl_url, ctype, mtype)
    fd, tmp_name = tempfile.mkstemp(prefix=".dl_", suffix=ext, dir=str(subdir))
    tmp_path = Path(tmp_name)
    hasher = hashlib.sha256()
    total = 0
    first_chunk = b""
    try:
        with os.fdopen(fd, "wb") as f:
            for chunk in resp.iter_content(chunk_size=1024 * 256):
                if not chunk:
                    continue
                if not first_chunk:
                    first_chunk = chunk[:512]
                    if is_html_or_error_bytes(ctype, first_chunk):
                        raise RuntimeError(
                            f"Received HTML/error response instead of media from {dl_url} ({ctype})."
                        )
                total += len(chunk)
                if max_bytes and total > max_bytes:
                    raise RuntimeError(f"Download exceeded --max-mb ({max_mb} MB); aborted.")
                hasher.update(chunk)
                f.write(chunk)
        if total == 0:
            raise RuntimeError(f"Downloaded 0 bytes from {dl_url}")

        digest = hasher.hexdigest()

        # Validate media integrity & resolution before committing
        info = probe_media(tmp_path)
        w, h = info["width"], info["height"]
        if mtype == "image" and (w < min_w or h < min_h):
            raise RuntimeError(f"Image below minimum resolution ({w}x{h} < {min_w}x{min_h}): {dl_url}")
        if mtype == "video" and (w < min(min_w, 480) or h < min(min_h, 270)):
            raise RuntimeError(f"Video below minimum resolution ({w}x{h}): {dl_url}")

        # SHA-256 deduplication against CREDITS.json
        existing = find_credit_by_sha256(credits_path, digest)
        if existing:
            existing_path = out_dir / existing.get("rel_path", "")
            if existing_path.exists():
                tmp_path.unlink(missing_ok=True)
                return {**existing, "deduplicated": True, "path": str(existing_path)}

        slug = slugify(item.get("title") or item.get("id") or "asset", 42)
        final_name = f"{provider}_{slug}_{digest[:10]}{ext}"
        final_path = subdir / final_name
        os.replace(tmp_path, final_path)

        rel_path = str(final_path.relative_to(out_dir))
        entry: dict[str, Any] = {
            "id": item.get("id") or f"{provider}:{digest[:12]}",
            "filename": final_name,
            "rel_path": rel_path,
            "sha256": digest,
            "bytes": total,
            "media_type": info["media_type"],
            "width": w,
            "height": h,
            "duration_s": info.get("duration_s"),
            "fps": info.get("fps"),
            "codec": info.get("codec"),
            "provider": provider,
            "source_url": item.get("page_url") or dl_url,
            "page_url": item.get("page_url") or dl_url,
            "download_url": dl_url,
            "title": item.get("title") or final_name,
            "author": item.get("author") or "Unknown — verify before publishing",
            "license": item.get("license") or "Unknown — verify before publishing",
            "license_url": item.get("license_url") or "",
            "query": item.get("query") or "",
            "downloaded_at": utc_now_iso(),
            "notes": item.get("description") or "",
        }
        upsert_credit(credits_path, entry)
        return {**entry, "deduplicated": False, "path": str(final_path)}
    except Exception:
        tmp_path.unlink(missing_ok=True)
        raise
    finally:
        resp.close()


# ---------------------------------------------------------------------------
# Easing & Grading Helpers (Signal Monograph Visual DNA)
# ---------------------------------------------------------------------------


def cubic_bezier_y(x: float, x1: float, y1: float, x2: float, y2: float) -> float:
    """Exact cubic-bezier evaluation via Newton-Raphson for t given x."""
    x = max(0.0, min(1.0, x))
    if x <= 0.0:
        return 0.0
    if x >= 1.0:
        return 1.0

    def sample_x(t: float) -> float:
        return ((1 - 3 * x2 + 3 * x1) * t + (3 * x2 - 6 * x1)) * t * t + 3 * x1 * t

    def sample_dx(t: float) -> float:
        return (3 * (1 - 3 * x2 + 3 * x1) * t + 2 * (3 * x2 - 6 * x1)) * t + 3 * x1

    def sample_y(t: float) -> float:
        return ((1 - 3 * y2 + 3 * y1) * t + (3 * y2 - 6 * y1)) * t * t + 3 * y1 * t

    t = x
    for _ in range(8):
        err = sample_x(t) - x
        if abs(err) < 1e-6:
            break
        dx = sample_dx(t)
        if abs(dx) < 1e-6:
            break
        t = max(0.0, min(1.0, t - err / dx))
    return max(0.0, min(1.0, sample_y(t)))


def apply_easing(t: float, name: str) -> float:
    t = max(0.0, min(1.0, t))
    if name == "linear":
        return t
    if name == "ease_out":
        return cubic_bezier_y(t, 0.22, 1.0, 0.36, 1.0)
    if name == "swiss":
        return cubic_bezier_y(t, 0.7, 0.0, 0.2, 1.0)
    if name == "ease_in_out":
        return cubic_bezier_y(t, 0.42, 0.0, 0.58, 1.0)
    return t


def build_vignette_mask(w: int, h: int, strength: float) -> np.ndarray:
    """Float32 vignette multiplier in [1-strength, 1.0], shape (h, w, 1)."""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    nx = (xx - (w - 1) * 0.5) / max(1.0, w * 0.5)
    ny = (yy - (h - 1) * 0.5) / max(1.0, h * 0.5)
    r2 = nx * nx + ny * ny
    # Keep inner ~50% untouched, gentle falloff to corners
    falloff = np.clip((r2 - 0.35) / 1.65, 0.0, 1.0)
    mask = 1.0 - strength * (falloff ** 1.35)
    return mask[:, :, None].astype(np.float32)


def build_halftone_screen(w: int, h: int, cell_px: int = 16) -> np.ndarray:
    """Anti-moiré Ben-Day dot modulation grid (values 0.0..1.0, shape (h, w))."""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    # 45-degree rotated screen eliminates horizontal/vertical banding
    ang = math.radians(45.0)
    ca, sa = math.cos(ang), math.sin(ang)
    rx = xx * ca - yy * sa
    ry = xx * sa + yy * ca
    gx = (np.mod(rx, cell_px) / cell_px) - 0.5
    gy = (np.mod(ry, cell_px) / cell_px) - 0.5
    dist = np.sqrt(gx * gx + gy * gy) / 0.7071  # 0 at cell center, ~1 at corner
    return np.clip(dist, 0.0, 1.0).astype(np.float32)


def write_halftone_overlay_png(out_path: Path, w: int, h: int, cell_px: int = 16, opacity: float = 0.24) -> None:
    """Generate a subtle seamless Ben-Day dot RGBA overlay for FFmpeg compositing."""
    screen = build_halftone_screen(w, h, cell_px=cell_px)
    # Smooth dot mask (dark rings/dots with soft anti-aliased edges)
    dots = np.clip((0.55 - screen) * 6.0, 0.0, 1.0)
    alpha = (dots * opacity * 255.0).astype(np.uint8)
    rgba = np.zeros((h, w, 4), dtype=np.uint8)
    rgba[:, :, :3] = 24  # near-obsidian ink dots (#181818)
    rgba[:, :, 3] = alpha
    Image.fromarray(rgba, mode="RGBA").save(out_path)


def apply_grade_cv(
    frame_bgr: np.ndarray,
    grade: str,
    grain_amount: float,
    vignette_mask: np.ndarray | None,
    halftone_screen: np.ndarray | None,
    rng: np.random.Generator,
) -> np.ndarray:
    """Apply Signal Monograph editorial grade + film grain + vignette (BGR uint8)."""
    if grade == "none" and grain_amount <= 0 and vignette_mask is None:
        return frame_bgr

    img = frame_bgr.astype(np.float32) / 255.0
    if grade != "none":
        # OpenCV BGR -> luminance
        luma = 0.114 * img[:, :, 0] + 0.587 * img[:, :, 1] + 0.299 * img[:, :, 2]
        luma3 = luma[:, :, None]

        if grade == "desat":
            img = luma3 + (img - luma3) * 0.28
            # Mild S-curve contrast
            img = np.clip((img - 0.5) * 1.12 + 0.5, 0.0, 1.0)
        elif grade == "bw":
            g = np.clip((luma - 0.5) * 1.24 + 0.5, 0.0, 1.0)
            g = 0.055 + g * 0.90  # subtle matte blacks & soft whites
            img = np.repeat(g[:, :, None], 3, axis=2)
        elif grade == "bw-halftone":
            g = np.clip((luma - 0.5) * 1.28 + 0.5, 0.0, 1.0)
            if halftone_screen is not None:
                # Soft-blend Ben-Day dot threshold with continuous tone so faces remain legible
                ht = np.clip((g - halftone_screen * 0.72 + 0.20) * 3.0, 0.0, 1.0)
                g = g * 0.62 + ht * 0.38
            # Slight warm museum-paper tint (#EAE6E3 / #1B1A1D)
            b = 0.095 + g * 0.805
            gr = 0.090 + g * 0.820
            r = 0.095 + g * 0.835
            img = np.stack([b, gr, r], axis=2)
        elif grade == "obsidian":
            img = luma3 + (img - luma3) * 0.24
            img = np.clip((img - 0.48) * 1.18 + 0.46, 0.0, 1.0)
            # Matte obsidian #1E1F24 lift in shadows, slight cool slate bias
            shadow_bgr = np.array([0.141, 0.122, 0.118], dtype=np.float32)  # #1E1F24
            img = shadow_bgr + img * (np.array([0.92, 0.91, 0.90], dtype=np.float32) - shadow_bgr)
        elif grade == "parchment":
            img = luma3 + (img - luma3) * 0.26
            img = np.clip((img - 0.5) * 0.94 + 0.52, 0.0, 1.0)
            # Shadows #2A2622 -> Highlights #E7DECF (warm parchment editorial paper)
            shadow_bgr = np.array([0.133, 0.149, 0.165], dtype=np.float32)
            hi_bgr = np.array([0.812, 0.871, 0.906], dtype=np.float32)
            img = shadow_bgr + img * (hi_bgr - shadow_bgr)
        elif grade == "dispatch":
            # Deep #08080C void blacks, crisp high-contrast desaturated cinema
            img = luma3 + (img - luma3) * 0.32
            img = np.clip((img - 0.46) * 1.32 + 0.44, 0.0, 1.0)
            shadow_bgr = np.array([0.047, 0.031, 0.031], dtype=np.float32)
            hi_bgr = np.array([0.953, 0.933, 0.925], dtype=np.float32)
            img = shadow_bgr + img * (hi_bgr - shadow_bgr)
        elif grade == "dossier":
            # Forensic newsprint #1F1F1F charcoal -> #DAD9D4 paper
            g = np.clip((luma - 0.5) * 1.28 + 0.5, 0.0, 1.0)
            shadow_bgr = np.array([0.122, 0.122, 0.122], dtype=np.float32)
            hi_bgr = np.array([0.831, 0.851, 0.855], dtype=np.float32)
            img = shadow_bgr + g[:, :, None] * (hi_bgr - shadow_bgr)

    if vignette_mask is not None:
        img = img * vignette_mask

    if grain_amount > 0:
        sigma = (grain_amount / 100.0) * 0.085
        # Half-res grain upsampled slightly feels more like organic 35mm silver halide
        gh, gw = max(2, img.shape[0] // 2), max(2, img.shape[1] // 2)
        noise = rng.normal(0.0, sigma, (gh, gw)).astype(np.float32)
        noise_full = cv2.resize(noise, (img.shape[1], img.shape[0]), interpolation=cv2.INTER_LINEAR)
        img = img + noise_full[:, :, None]

    return np.clip(img * 255.0 + 0.5, 0, 255).astype(np.uint8)


def ffmpeg_grade_chain(grade: str, grain_amount: float, vignette: bool) -> list[str]:
    """Return FFmpeg video filter clauses for fast native stock-video grading."""
    filters: list[str] = []
    if grade == "desat":
        filters.append("eq=saturation=0.28:contrast=1.08:brightness=0.01")
    elif grade == "bw":
        filters.append("format=gray,eq=contrast=1.22:brightness=0.01,format=yuv420p")
    elif grade == "bw-halftone":
        filters.append("hue=s=0,eq=contrast=1.28:brightness=0.01")
    elif grade == "obsidian":
        filters.append("hue=s=0.24,eq=contrast=1.18:brightness=-0.04")
        filters.append("colorbalance=rs=-0.03:gs=-0.01:bs=0.04:rm=-0.02:bm=0.02")
    elif grade == "parchment":
        filters.append("hue=s=0.26,eq=contrast=0.94:brightness=0.04")
        filters.append("colorbalance=rs=0.05:gs=0.02:bs=-0.05:rh=0.06:gh=0.03:bh=-0.06")
    elif grade == "dispatch":
        filters.append("hue=s=0.32,eq=contrast=1.30:brightness=-0.04")
        filters.append("colorbalance=rs=-0.01:gs=-0.01:bs=0.03")
    elif grade == "dossier":
        filters.append("hue=s=0.05,eq=contrast=1.26:brightness=0.00")
        filters.append("colorbalance=rs=0.02:gs=0.02:bs=-0.01")

    if grain_amount > 0:
        strength = max(1, min(35, int(round(grain_amount * 0.45))))
        filters.append(f"noise=alls={strength}:allf=t+u")
    if vignette:
        filters.append("vignette=angle=PI/5")
    return filters


# ---------------------------------------------------------------------------
# Subcommand Handlers
# ---------------------------------------------------------------------------


def cmd_search(args: argparse.Namespace) -> int:
    session = make_session()
    all_providers: dict[str, Callable[..., list[dict[str, Any]]]] = {
        "wikimedia": search_wikimedia,
        "nasa": search_nasa,
        "archive": search_archive,
        "pexels": search_pexels,
        "pixabay": search_pixabay,
        "unsplash": search_unsplash,
    }
    if args.source == "all":
        selected = ["wikimedia", "nasa", "archive"]
        if os.environ.get("PEXELS_API_KEY"):
            selected.append("pexels")
        if os.environ.get("PIXABAY_API_KEY"):
            selected.append("pixabay")
        if os.environ.get("UNSPLASH_ACCESS_KEY"):
            selected.append("unsplash")
    else:
        selected = [s.strip() for s in args.source.split(",") if s.strip()]
        for s in selected:
            if s not in all_providers:
                print(f"ERROR: Unknown source '{s}'. Choices: all, {', '.join(all_providers)}", file=sys.stderr)
                return 2
            env_map = {
                "pexels": "PEXELS_API_KEY",
                "pixabay": "PIXABAY_API_KEY",
                "unsplash": "UNSPLASH_ACCESS_KEY",
            }
            if s in env_map and not os.environ.get(env_map[s]):
                print(f"NOTICE: {env_map[s]} not set; skipping optional provider '{s}'.", file=sys.stderr)

    results: list[dict[str, Any]] = []
    errors: list[dict[str, str]] = []
    for prov in selected:
        try:
            if prov == "archive":
                hits = search_archive(
                    session,
                    args.query,
                    args.type,
                    args.limit,
                    args.min_width,
                    args.min_height,
                    args.orientation,
                    not args.include_unlicensed,
                    ia_collection=args.ia_collection,
                )
            else:
                hits = all_providers[prov](
                    session,
                    args.query,
                    args.type,
                    args.limit,
                    args.min_width,
                    args.min_height,
                    args.orientation,
                    not args.include_unlicensed,
                )
            results.extend(hits)
        except Exception as exc:
            errors.append({"provider": prov, "error": str(exc)})
            print(f"WARN [{prov}]: {exc}", file=sys.stderr)

    payload = {
        "schema_version": SCHEMA_VERSION,
        "queried_at": utc_now_iso(),
        "query": args.query,
        "type": args.type,
        "sources": selected,
        "count": len(results),
        "errors": errors,
        "results": results,
    }

    if args.save_results:
        out_path = Path(args.save_results).expanduser().resolve()
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    if args.json:
        print(json.dumps(payload, indent=2, ensure_ascii=False))
    else:
        if not results:
            print(f"No results found for '{args.query}' across {selected}.")
            return 0
        print(f"Found {len(results)} result(s) for '{args.query}' ({args.type}):")
        for idx, r in enumerate(results):
            dims = f"{r['width']}x{r['height']}" if r.get("width") and r.get("height") else "resolve-on-dl"
            dur = f" {r['duration_s']}s" if r.get("duration_s") else ""
            print(
                f"  [{idx}] {r['provider']:9s} | {r['media_type']:5s} | {dims:>13s}{dur} | "
                f"{r['title'][:58]} | lic={r['license'][:42]}"
            )
            print(f"       id={r['id']}  page={r['page_url']}")
        if args.save_results:
            print(f"\nSaved manifest: {Path(args.save_results).resolve()}")
    return 0


def cmd_download(args: argparse.Namespace) -> int:
    session = make_session()
    out_dir = Path(args.out_dir).expanduser().resolve()
    items: list[dict[str, Any]] = []

    if args.from_results:
        manifest_path = Path(args.from_results).expanduser().resolve()
        data = json.loads(manifest_path.read_text(encoding="utf-8"))
        all_results = data.get("results", [])
        if args.id:
            items = [r for r in all_results if r.get("id") == args.id]
            if not items:
                print(f"ERROR: No item with id '{args.id}' in {manifest_path}", file=sys.stderr)
                return 2
        elif args.all:
            items = all_results
        else:
            indices = [int(x.strip()) for x in str(args.index).split(",") if x.strip() != ""]
            for i in indices:
                if i < 0 or i >= len(all_results):
                    print(f"ERROR: Index {i} out of range (0..{len(all_results)-1})", file=sys.stderr)
                    return 2
                items.append(all_results[i])
    elif args.url:
        mtype = args.media_type
        if not mtype:
            ext = Path(urllib.parse.urlparse(args.url).path).suffix.lower()
            mtype = "video" if ext in ALLOWED_VIDEO_EXTS else "image"
        items.append(
            {
                "id": f"{args.provider}:{slugify(args.title or Path(urllib.parse.urlparse(args.url).path).stem, 32)}",
                "provider": args.provider,
                "media_type": mtype,
                "title": args.title or Path(urllib.parse.urlparse(args.url).path).name or "direct_download",
                "author": args.author or "Unknown — verify before publishing",
                "license": args.license or "Unknown — verify before publishing",
                "license_url": args.license_url or "",
                "page_url": args.source_url or args.url,
                "download_url": args.url,
                "query": args.query or "",
                "description": args.notes or "",
            }
        )
    else:
        print("ERROR: Provide either --from-results <manifest.json> or --url <url>.", file=sys.stderr)
        return 2

    downloaded: list[dict[str, Any]] = []
    failures = 0
    for item in items:
        try:
            res = download_item(
                session=session,
                item=item,
                out_dir=out_dir,
                min_w=args.min_width,
                min_h=args.min_height,
                max_mb=args.max_mb,
                strict_license=not args.include_unlicensed,
            )
            downloaded.append(res)
            tag = "DEDUP" if res.get("deduplicated") else "SAVED"
            print(
                f"[{tag}] {res['path']} ({res['width']}x{res['height']}, "
                f"sha256={res['sha256'][:12]}..., lic={res['license']})"
            )
        except Exception as exc:
            failures += 1
            print(f"[FAIL] {item.get('id')}: {exc}", file=sys.stderr)

    if args.json:
        print(json.dumps({"downloaded": downloaded, "failures": failures}, indent=2))
    return 1 if failures and not downloaded else 0


def cmd_prep_video(args: argparse.Namespace) -> int:
    ensure_ffmpeg()
    in_path = Path(args.input).expanduser().resolve()
    out_path = Path(args.output).expanduser().resolve()
    out_path.parent.mkdir(parents=True, exist_ok=True)
    if not in_path.exists():
        print(f"ERROR: Input not found: {in_path}", file=sys.stderr)
        return 2

    target_w, target_h = parse_aspect_dims(args.aspect, args.width, args.height)
    crop_box = None if args.no_auto_crop_bars else detect_letterbox_crop(in_path)
    filters: list[str] = []
    if crop_box:
        cx, cy, cw, ch = crop_box
        print(f"Auto-cropping baked black bars: crop={cw}:{ch}:{cx}:{cy}")
        filters.append(f"crop={cw}:{ch}:{cx}:{cy}")

    fx = max(0.0, min(1.0, args.focus_x))
    fy = max(0.0, min(1.0, args.focus_y))
    filters.append(
        f"scale={target_w}:{target_h}:force_original_aspect_ratio=increase,"
        f"crop={target_w}:{target_h}:(in_w-out_w)*{fx:.4f}:(in_h-out_h)*{fy:.4f},"
        f"setsar=1,fps={args.fps}"
    )

    grain = args.grain if args.grain is not None else (0.0 if args.grade == "none" else 14.0)
    filters.extend(ffmpeg_grade_chain(args.grade, grain, args.vignette))

    tmp_halftone: Path | None = None
    try:
        cmd = [FFMPEG, "-y", "-hide_banner", "-loglevel", "error"]
        if args.start is not None:
            cmd += ["-ss", str(args.start)]
        cmd += ["-i", str(in_path)]
        if args.duration is not None:
            cmd += ["-t", str(args.duration)]

        if args.grade == "bw-halftone":
            fd, ht_name = tempfile.mkstemp(prefix=".sm_ht_", suffix=".png")
            os.close(fd)
            tmp_halftone = Path(ht_name)
            cell = max(12, min(22, int(round(min(target_w, target_h) / 68))))
            write_halftone_overlay_png(tmp_halftone, target_w, target_h, cell_px=cell, opacity=0.22)
            cmd += ["-loop", "1", "-i", str(tmp_halftone)]
            vf = f"[0:v]{','.join(filters)}[base];[base][1:v]overlay=0:0:shortest=1,format=yuv420p[vout]"
            cmd += ["-filter_complex", vf, "-map", "[vout]"]
        else:
            filters.append("format=yuv420p")
            cmd += ["-vf", ",".join(filters)]

        if args.keep_audio:
            cmd += ["-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2"]
        else:
            cmd += ["-an"]

        cmd += [
            "-c:v",
            "libx264",
            "-preset",
            args.preset,
            "-crf",
            str(args.crf),
            "-pix_fmt",
            "yuv420p",
            "-movflags",
            "+faststart",
            str(out_path),
        ]
        res = subprocess.run(cmd, capture_output=True, text=True, check=False)
        if res.returncode != 0:
            print(f"ERROR: FFmpeg prep-video failed:\n{res.stderr}", file=sys.stderr)
            return 1
    finally:
        if tmp_halftone:
            tmp_halftone.unlink(missing_ok=True)

    info = probe_media(out_path)
    edge_check = check_frame_edges_black(out_path)
    print(
        f"[PREPPED] {out_path} ({info['width']}x{info['height']}, {info['fps']} fps, "
        f"{info['duration_s']}s, sar={info['sar']}, grade={args.grade}, "
        f"edge_check={'OK' if edge_check['ok'] else 'WARN:' + str(edge_check.get('suspected_dark_edges'))})"
    )

    if args.credits:
        cpath = Path(args.credits).expanduser().resolve()
        parent = find_credit_by_path(cpath, in_path)
        entry = {
            "id": f"prepped:{out_path.stem}",
            "filename": out_path.name,
            "rel_path": str(out_path.relative_to(cpath.parent)) if out_path.is_relative_to(cpath.parent) else str(out_path),
            "sha256": sha256_file(out_path),
            "bytes": out_path.stat().st_size,
            "media_type": "video",
            "width": info["width"],
            "height": info["height"],
            "duration_s": info["duration_s"],
            "fps": info["fps"],
            "codec": info["codec"],
            "provider": parent["provider"] if parent else "derived-video",
            "source_url": parent["source_url"] if parent else str(in_path),
            "title": out_path.stem,
            "author": parent["author"] if parent else "Unknown — verify before publishing",
            "license": parent["license"] if parent else "Derived — inherit source license",
            "license_url": parent.get("license_url", "") if parent else "",
            "derived_from_sha256": parent["sha256"] if parent else sha256_file(in_path),
            "grade": args.grade,
            "downloaded_at": utc_now_iso(),
        }
        upsert_credit(cpath, entry)
    return 0


def _load_still_bgr(path: Path, bg_hex: str) -> np.ndarray:
    with Image.open(path) as im:
        im = ImageOps.exif_transpose(im)
        if im.mode in ("RGBA", "LA") or (im.mode == "P" and "transparency" in im.info):
            rgba = im.convert("RGBA")
            hx = bg_hex.lstrip("#")
            bg_rgb = tuple(int(hx[i : i + 2], 16) for i in (0, 2, 4)) if len(hx) == 6 else (231, 222, 207)
            canvas = Image.new("RGBA", rgba.size, (*bg_rgb, 255))
            canvas.alpha_composite(rgba)
            rgb = canvas.convert("RGB")
        else:
            rgb = im.convert("RGB")
        arr = np.asarray(rgb, dtype=np.uint8)
        return cv2.cvtColor(arr, cv2.COLOR_RGB2BGR)


def _cover_fit_canvas(img_bgr: np.ndarray, target_w: int, target_h: int, overscan: float) -> np.ndarray:
    """Cover-fit image onto working canvas (target * overscan) with zero black edges."""
    sh, sw = img_bgr.shape[:2]
    cw = int(math.ceil(target_w * overscan))
    ch = int(math.ceil(target_h * overscan))
    scale = max(cw / sw, ch / sh)
    nw = max(cw, int(math.ceil(sw * scale)))
    nh = max(ch, int(math.ceil(sh * scale)))
    interp = cv2.INTER_AREA if scale < 1.0 else cv2.INTER_CUBIC
    resized = cv2.resize(img_bgr, (nw, nh), interpolation=interp)
    return resized


def _directional_blur(frame_bgr: np.ndarray, ksize: int) -> np.ndarray:
    if ksize < 3:
        return frame_bgr
    k = ksize if ksize % 2 == 1 else ksize + 1
    kernel = np.zeros((k, k), dtype=np.float32)
    kernel[k // 2, :] = 1.0 / k
    return cv2.filter2D(frame_bgr, -1, kernel, borderType=cv2.BORDER_REPLICATE)


def cmd_animate_still(args: argparse.Namespace) -> int:
    ensure_ffmpeg()
    in_path = Path(args.input).expanduser().resolve()
    out_path = Path(args.output).expanduser().resolve()
    out_path.parent.mkdir(parents=True, exist_ok=True)
    if not in_path.exists():
        print(f"ERROR: Input image not found: {in_path}", file=sys.stderr)
        return 2

    target_w, target_h = parse_aspect_dims(args.aspect, args.width, args.height)
    fps = args.fps
    duration = float(args.duration)
    n_frames = max(2, int(round(duration * fps)))

    default_bg = "#1E1F24" if args.grade in ("obsidian", "dispatch", "dossier") else "#E7DECF"
    img_bgr = _load_still_bgr(in_path, args.bg_color or default_bg)

    move = args.move
    # Default zoom bounds per move
    move_defaults = {
        "ken-burns-in": (1.00, 1.12, "linear"),
        "ken-burns-out": (1.14, 1.00, "linear"),
        "pan-left": (1.14, 1.14, "ease_in_out"),
        "pan-right": (1.14, 1.14, "ease_in_out"),
        "pan-up": (1.14, 1.14, "ease_in_out"),
        "pan-down": (1.14, 1.14, "ease_in_out"),
        "dolly-in": (1.00, 1.22, "ease_out"),
        "dolly-out": (1.24, 1.00, "ease_out"),
        "whip-in": (1.42, 1.00, "ease_out"),
        "focus-rack": (1.00, 1.08, "ease_out"),
        "strobe-plate": (1.02, 1.09, "ease_out"),
    }
    def_z0, def_z1, def_ease = move_defaults[move]
    z0 = args.zoom_start if args.zoom_start is not None else def_z0
    z1 = args.zoom_end if args.zoom_end is not None else def_z1
    easing = args.easing or def_ease

    max_zoom = max(z0, z1, 1.05)
    overscan = min(2.0, max(1.06, max_zoom * 1.08))
    canvas = _cover_fit_canvas(img_bgr, target_w, target_h, overscan=overscan)
    ch, cw = canvas.shape[:2]

    # Normalized focus anchor inside [0, 1]
    fx = max(0.0, min(1.0, args.focus_x))
    fy = max(0.0, min(1.0, args.focus_y))

    grain = args.grain if args.grain is not None else (16.0 if move == "strobe-plate" else (0.0 if args.grade == "none" else 11.0))
    vig_strength = args.vignette_strength if args.vignette else 0.0
    vignette_mask = build_vignette_mask(target_w, target_h, vig_strength) if vig_strength > 0 else None
    ht_cell = max(12, min(22, int(round(min(target_w, target_h) / 68))))
    halftone_screen = build_halftone_screen(target_w, target_h, cell_px=ht_cell) if args.grade == "bw-halftone" else None

    cmd = [
        FFMPEG,
        "-y",
        "-hide_banner",
        "-loglevel",
        "error",
        "-f",
        "rawvideo",
        "-pix_fmt",
        "bgr24",
        "-s",
        f"{target_w}x{target_h}",
        "-r",
        str(fps),
        "-i",
        "-",
        "-vf",
        "setsar=1",
        "-an",
        "-c:v",
        "libx264",
        "-preset",
        args.preset,
        "-crf",
        str(args.crf),
        "-pix_fmt",
        "yuv420p",
        "-movflags",
        "+faststart",
        str(out_path),
    ]

    proc = subprocess.Popen(cmd, stdin=subprocess.PIPE, stderr=subprocess.PIPE)
    assert proc.stdin is not None
    try:
        for i in range(n_frames):
            u = i / max(1, n_frames - 1)
            e = apply_easing(u, easing)
            zoom = z0 + (z1 - z0) * e

            # Base crop size in canvas pixels so zoom=1 fits the largest safe viewport
            base_scale = min(cw / target_w, ch / target_h)
            crop_w = (target_w * base_scale) / zoom
            crop_h = (target_h * base_scale) / zoom
            slack_x = max(0.0, cw - crop_w)
            slack_y = max(0.0, ch - crop_h)

            if move == "pan-left":
                px, py = 1.0 - e, fy
            elif move == "pan-right":
                px, py = e, fy
            elif move == "pan-up":
                px, py = fx, 1.0 - e
            elif move == "pan-down":
                px, py = fx, e
            elif move == "whip-in":
                px = min(1.0, fx + 0.35 * (1.0 - e))
                py = fy
            elif move == "ken-burns-in":
                px = max(0.0, min(1.0, fx + (e - 0.5) * 0.18))
                py = max(0.0, min(1.0, fy + (e - 0.5) * 0.10))
            elif move == "ken-burns-out":
                px = max(0.0, min(1.0, fx - (e - 0.5) * 0.18))
                py = max(0.0, min(1.0, fy - (e - 0.5) * 0.10))
            else:
                px, py = fx, fy

            x0 = slack_x * px
            y0 = slack_y * py

            # Exact float32 affine warp: maps target (0,0)->(x0,y0), (target_w,target_h)->(x0+crop_w,y0+crop_h)
            sx = target_w / crop_w
            sy = target_h / crop_h
            M = np.array([[sx, 0.0, -x0 * sx], [0.0, sy, -y0 * sy]], dtype=np.float32)
            frame = cv2.warpAffine(
                canvas,
                M,
                (target_w, target_h),
                flags=cv2.INTER_CUBIC,
                borderMode=cv2.BORDER_REPLICATE,
            )

            # Optional directional whip blur on opening frames
            if move == "whip-in":
                t_sec = i / fps
                if t_sec < 0.24:
                    amt = (1.0 - t_sec / 0.24) ** 2
                    k = int(round(3 + amt * 26))
                    frame = _directional_blur(frame, k)

            # Focus-rack Z-depth Gaussian blur arrival
            if move == "focus-rack" or args.blur_start > 0 or args.blur_end > 0:
                if move == "focus-rack" and args.blur_start == 0 and args.blur_end == 0:
                    rack_u = min(1.0, (i / fps) / min(0.75, duration * 0.45))
                    sigma = (1.0 - apply_easing(rack_u, "ease_out")) * 14.0
                else:
                    sigma = args.blur_start + (args.blur_end - args.blur_start) * e
                if sigma > 0.35:
                    frame = cv2.GaussianBlur(frame, (0, 0), sigmaX=sigma, sigmaY=sigma)

            # Subtle strobe exposure punch for dispatch beats
            if move == "strobe-plate":
                pulse = 1.0 + (0.14 if i == 0 else 0.07 if i == 1 else 0.0)
                if pulse != 1.0:
                    frame = np.clip(frame.astype(np.float32) * pulse, 0, 255).astype(np.uint8)

            rng = np.random.default_rng(args.seed + i)
            frame = apply_grade_cv(frame, args.grade, grain, vignette_mask, halftone_screen, rng)
            proc.stdin.write(frame.tobytes())
        proc.stdin.close()
        stderr = proc.stderr.read().decode("utf-8", errors="replace") if proc.stderr else ""
        rc = proc.wait()
        if rc != 0:
            print(f"ERROR: FFmpeg animate-still failed (rc={rc}):\n{stderr}", file=sys.stderr)
            return 1
    except BrokenPipeError:
        stderr = proc.stderr.read().decode("utf-8", errors="replace") if proc.stderr else ""
        proc.wait()
        print(f"ERROR: FFmpeg pipe closed early:\n{stderr}", file=sys.stderr)
        return 1

    info = probe_media(out_path)
    edge_check = check_frame_edges_black(out_path)
    print(
        f"[ANIMATED] {out_path} ({info['width']}x{info['height']}, {info['fps']} fps, "
        f"{info['duration_s']}s, move={move}, grade={args.grade}, easing={easing}, "
        f"edge_check={'OK' if edge_check['ok'] else 'WARN:' + str(edge_check.get('suspected_dark_edges'))})"
    )

    if args.credits:
        cpath = Path(args.credits).expanduser().resolve()
        parent = find_credit_by_path(cpath, in_path)
        is_nano = args.origin == "nano-banana" or "generated" in str(in_path).split(os.sep)
        entry = {
            "id": f"animated:{out_path.stem}",
            "filename": out_path.name,
            "rel_path": str(out_path.relative_to(cpath.parent)) if out_path.is_relative_to(cpath.parent) else str(out_path),
            "sha256": sha256_file(out_path),
            "bytes": out_path.stat().st_size,
            "media_type": "video",
            "width": info["width"],
            "height": info["height"],
            "duration_s": info["duration_s"],
            "fps": info["fps"],
            "codec": info["codec"],
            "provider": parent["provider"] if parent else ("nano-banana" if is_nano else "local-still"),
            "source_url": parent["source_url"] if parent else ("generate_image (Nano Banana)" if is_nano else str(in_path)),
            "title": out_path.stem,
            "author": parent["author"] if parent else ("AI-generated via Nano Banana (zero baked text)" if is_nano else "Local asset"),
            "license": parent["license"] if parent else ("AI-generated (Nano Banana)" if is_nano else "User/local asset — verify rights"),
            "license_url": parent.get("license_url", "") if parent else "",
            "derived_from_sha256": parent["sha256"] if parent else sha256_file(in_path),
            "move": move,
            "grade": args.grade,
            "downloaded_at": utc_now_iso(),
        }
        upsert_credit(cpath, entry)
    return 0


def cmd_credits(args: argparse.Namespace) -> int:
    cpath = Path(args.credits_file).expanduser().resolve()
    if not cpath.exists():
        print(f"No CREDITS.json found at {cpath}")
        return 0
    data = load_credits(cpath)
    assets = data.get("assets", [])
    print(f"CREDITS ledger: {cpath} ({len(assets)} asset(s), updated {data.get('updated_at')})")
    mismatches = 0
    missing = 0
    for a in assets:
        p = cpath.parent / a.get("rel_path", "")
        status = ""
        if args.verify:
            if not p.exists():
                status = " [MISSING]"
                missing += 1
            else:
                actual = sha256_file(p)
                if actual != a.get("sha256"):
                    status = " [SHA256 MISMATCH]"
                    mismatches += 1
                else:
                    status = " [OK]"
        print(
            f"  - {a.get('provider', '?'):11s} | {a.get('media_type', '?'):5s} | "
            f"{a.get('width', '?')}x{a.get('height', '?')} | {a.get('filename', '?')} | "
            f"lic={a.get('license', 'unknown')[:40]}{status}"
        )
    if args.verify:
        print(f"Verify summary: ok={len(assets)-missing-mismatches}, missing={missing}, mismatches={mismatches}")
        return 1 if (missing or mismatches) else 0
    return 0


# ---------------------------------------------------------------------------
# CLI Definition
# ---------------------------------------------------------------------------


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(
        prog="fetch_stock.py",
        description="Signal Monograph v2 free stock sourcing, grading, and still-animation pipeline.",
    )
    sub = p.add_subparsers(dest="command", required=True)

    # search
    ps = sub.add_parser("search", help="Search free open stock APIs (no keys required by default).")
    ps.add_argument("query", help="Search terms.")
    ps.add_argument("--source", default="all", help="all | wikimedia | nasa | archive | pexels | pixabay | unsplash (comma-separated allowed).")
    ps.add_argument("--type", choices=("image", "video", "all"), default="all", help="Media type filter.")
    ps.add_argument("--limit", type=int, default=6, help="Max results per source.")
    ps.add_argument("--min-width", type=int, default=800, help="Min width for images (videos use <=480 floor).")
    ps.add_argument("--min-height", type=int, default=450, help="Min height for images.")
    ps.add_argument("--orientation", choices=("any", "landscape", "portrait", "square"), default="any")
    ps.add_argument("--ia-collection", default=None, help="Optional Internet Archive collection (e.g. prelinger, nasa).")
    ps.add_argument("--include-unlicensed", action="store_true", help="Include items lacking explicit PD/CC metadata (manual review required).")
    ps.add_argument("--save-results", default=None, help="Save normalized results to JSON manifest.")
    ps.add_argument("--json", action="store_true", help="Print JSON output to stdout.")
    ps.set_defaults(func=cmd_search)

    # download
    pd = sub.add_parser("download", help="Download stock media with SHA-256 dedup, resolution check, and CREDITS.json logging.")
    pd.add_argument("--from-results", default=None, help="Path to JSON manifest created by search --save-results.")
    pd.add_argument("--index", default="0", help="Result index or comma-separated indices (e.g. 0,2).")
    pd.add_argument("--id", default=None, help="Exact item id from manifest.")
    pd.add_argument("--all", action="store_true", help="Download all items in manifest.")
    pd.add_argument("--url", default=None, help="Direct download URL (non-manifest mode).")
    pd.add_argument("--provider", default="direct", help="Provider label for --url mode.")
    pd.add_argument("--media-type", choices=("image", "video"), default=None)
    pd.add_argument("--title", default=None)
    pd.add_argument("--author", default=None)
    pd.add_argument("--license", default=None)
    pd.add_argument("--license-url", default=None)
    pd.add_argument("--source-url", default=None)
    pd.add_argument("--query", default=None)
    pd.add_argument("--notes", default=None)
    pd.add_argument("--out-dir", default=str(DEFAULT_CACHE_DIR), help="Media cache root (holds raw/ and CREDITS.json).")
    pd.add_argument("--min-width", type=int, default=640)
    pd.add_argument("--min-height", type=int, default=360)
    pd.add_argument("--max-mb", type=float, default=120.0, help="Max download size in MB (0 = unlimited).")
    pd.add_argument("--include-unlicensed", action="store_true", help="Allow items without strict PD/CC label (manual review required).")
    pd.add_argument("--json", action="store_true")
    pd.set_defaults(func=cmd_download)

    # prep-video
    pv = sub.add_parser("prep-video", help="Crop/scale video to native aspect ratio (zero letterbox bars) + editorial grade.")
    pv.add_argument("input", help="Input video file path.")
    pv.add_argument("-o", "--output", required=True, help="Output MP4 path.")
    pv.add_argument("--aspect", default="16:9", choices=sorted(ASPECT_PRESETS), help="Target native aspect ratio.")
    pv.add_argument("--width", type=int, default=None, help="Custom width override.")
    pv.add_argument("--height", type=int, default=None, help="Custom height override.")
    pv.add_argument("--fps", type=int, default=30, help="Target FPS.")
    pv.add_argument("--start", type=float, default=None, help="Trim start offset (seconds).")
    pv.add_argument("--duration", type=float, default=None, help="Trim duration (seconds).")
    pv.add_argument("--focus-x", type=float, default=0.5, help="Horizontal crop anchor [0..1].")
    pv.add_argument("--focus-y", type=float, default=0.5, help="Vertical crop anchor [0..1].")
    pv.add_argument("--no-auto-crop-bars", action="store_true", help="Disable auto-removal of baked black bars.")
    pv.add_argument("--grade", choices=GRADES, default="none", help="Editorial color/surface grade.")
    pv.add_argument("--grain", type=float, default=None, help="Film grain amount [0..100].")
    pv.add_argument("--vignette", action="store_true", help="Add subtle radial vignette.")
    pv.add_argument("--keep-audio", action="store_true", help="Preserve source audio (default strips for clean B-roll).")
    pv.add_argument("--preset", default="medium")
    pv.add_argument("--crf", type=int, default=18)
    pv.add_argument("--credits", default=None, help="Optional CREDITS.json path to record derived clip.")
    pv.set_defaults(func=cmd_prep_video)

    # animate-still
    pa = sub.add_parser("animate-still", help="Animate any static photo or Nano Banana PNG into smooth B-roll MP4.")
    pa.add_argument("input", help="Input image path (JPG/PNG/WebP).")
    pa.add_argument("-o", "--output", required=True, help="Output MP4 path.")
    pa.add_argument("--aspect", default="16:9", choices=sorted(ASPECT_PRESETS))
    pa.add_argument("--width", type=int, default=None)
    pa.add_argument("--height", type=int, default=None)
    pa.add_argument("--duration", type=float, default=3.0, help="Output duration in seconds.")
    pa.add_argument("--fps", type=int, default=30)
    pa.add_argument("--move", choices=ANIMATE_MOVES, default="ken-burns-in")
    pa.add_argument("--easing", choices=EASINGS, default=None, help="Override easing curve.")
    pa.add_argument("--zoom-start", type=float, default=None)
    pa.add_argument("--zoom-end", type=float, default=None)
    pa.add_argument("--focus-x", type=float, default=0.5)
    pa.add_argument("--focus-y", type=float, default=0.5)
    pa.add_argument("--blur-start", type=float, default=0.0, help="Opening Gaussian blur sigma.")
    pa.add_argument("--blur-end", type=float, default=0.0, help="Ending Gaussian blur sigma.")
    pa.add_argument("--grade", choices=GRADES, default="none")
    pa.add_argument("--grain", type=float, default=None, help="Film grain amount [0..100].")
    pa.add_argument("--vignette", action="store_true")
    pa.add_argument("--vignette-strength", type=float, default=0.34)
    pa.add_argument("--bg-color", default=None, help="RGBA composite background hex (default matches grade polarity).")
    pa.add_argument("--seed", type=int, default=42, help="Deterministic RNG seed for film grain.")
    pa.add_argument("--origin", default="auto", choices=("auto", "nano-banana", "stock", "local"), help="Credit origin tag.")
    pa.add_argument("--preset", default="medium")
    pa.add_argument("--crf", type=int, default=18)
    pa.add_argument("--credits", default=None, help="Optional CREDITS.json path to record derived clip.")
    pa.set_defaults(func=cmd_animate_still)

    # credits
    pc = sub.add_parser("credits", help="Inspect or SHA-256 verify CREDITS.json ledger.")
    pc.add_argument("--credits-file", default=str(DEFAULT_CACHE_DIR / "CREDITS.json"))
    pc.add_argument("--verify", action="store_true", help="Re-hash files on disk and check against ledger.")
    pc.set_defaults(func=cmd_credits)

    return p


def main() -> int:
    parser = build_parser()
    args = parser.parse_args()
    return args.func(args)


if __name__ == "__main__":
    raise SystemExit(main())
__SM_EOF_10_C108B1ED49__

write_if_changed "$USER_HOME/.agents/skills/signal-monograph/scripts/build_audio_assets.py" "0755" <<'__SM_EOF_11_8E4D33C1D4__'
#!/usr/bin/env python3
"""
Signal Monograph — Reproducible Audio Asset Builder & Mastering Mixer.

Builds the reusable 48 kHz stereo PCM-24 SFX/Foley pack and 3 seamless loopable
BGM beds for Signal Monograph (parchment, dispatch, dossier sub-modes) using
deterministic procedural synthesis (seed-locked), plus optional `--fetch-cc0`
ingestion of verified Public Domain / CC0 Wikimedia Commons camera shutter clips.

Also provides `--mix` mode for editorial timeline assembly:
  - Loops sub-mode BGM seamlessly to target duration
  - Applies dramatic beat-drop silence windows (optional)
  - Sidechain-ducks BGM smoothly under voiceover (-18 to -22 dB target separation)
  - Places frame-accurate stereo SFX/Foley events with gain/pan control
  - Masters with 2-pass linear FFmpeg `loudnorm` (-14.0 LUFS, TP=-1.5 dBTP,
    LRA=7, 48 kHz stereo) so final AAC encodes stay safely <= -1.0 dBTP.

All generated assets are deterministically reproducible offline with:
  /home/antigravity/.local/share/video-tools-venv/bin/python \\
      /home/antigravity/.agents/skills/signal-monograph/scripts/build_audio_assets.py \\
      --verify
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.error
import urllib.request
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

import numpy as np
import soundfile as sf
from scipy.signal import butter, fftconvolve, sosfilt, sosfiltfilt

SR = 48000
FFMPEG = "/usr/local/bin/ffmpeg" if os.path.exists("/usr/local/bin/ffmpeg") else (shutil.which("ffmpeg") or "ffmpeg")
FFPROBE = "/usr/local/bin/ffprobe" if os.path.exists("/usr/local/bin/ffprobe") else (shutil.which("ffprobe") or "ffprobe")
DEFAULT_OUT_DIR = Path("/home/antigravity/.local/share/signal-monograph/audio")
DEFAULT_SEED = 20260417

# Verified open-licensed (Public Domain / CC0) real recordings on Wikimedia Commons.
# Downloaded ONLY when `--fetch-cc0` is passed; offline builds stay 100% self-contained.
CC0_SOURCES = [
    {
        "filename": "cc0_holga_shutter.wav",
        "title": "File:Holga shuttersound.ogg",
        "url": "https://upload.wikimedia.org/wikipedia/commons/e/ec/Holga_shuttersound.ogg",
        "page_url": "https://commons.wikimedia.org/wiki/File:Holga_shuttersound.ogg",
        "author": "nl:User:Doitashimashite (Wikimedia Commons)",
        "license": "Public Domain (explicit creator dedication, 2006-09-19)",
        "description": "Real mechanical shutter sound of a Holga 120S medium-format film camera.",
        "trim_start": 0.0,
        "trim_duration": None,
        "target_peak_db": -1.5,
        "tags": ["shutter", "camera", "analog", "holga", "real-recording", "public-domain"],
    },
    {
        "filename": "cc0_slr_burst.wav",
        "title": "File:Auslösegeräusch SLR Serienaufnahme mit AF Schärfepriorität.ogg",
        "url": "https://upload.wikimedia.org/wikipedia/commons/b/b9/Ausl%C3%B6seger%C3%A4usch_SLR_Serienaufnahme_mit_AF_Sch%C3%A4rfepriorit%C3%A4t.ogg",
        "page_url": "https://commons.wikimedia.org/wiki/File:Ausl%C3%B6seger%C3%A4usch_SLR_Serienaufnahme_mit_AF_Sch%C3%A4rfepriorit%C3%A4t.ogg",
        "author": "User:Smial (Wikimedia Commons)",
        "license": "CC0 1.0 Universal (Public Domain Dedication)",
        "description": "Real DSLR continuous-burst shutter sequence trimmed to a tight archival strobe burst.",
        "trim_start": 0.0,
        "trim_duration": 1.85,
        "target_peak_db": -1.5,
        "tags": ["shutter", "burst", "strobe", "dispatch", "real-recording", "cc0"],
    },
]


# ---------------------------------------------------------------------------
# DSP Utility Primitives
# ---------------------------------------------------------------------------

def t_axis(duration: float) -> np.ndarray:
    return np.arange(int(round(duration * SR)), dtype=np.float64) / SR


def db_to_lin(db: float) -> float:
    return 10.0 ** (db / 20.0)


def lin_to_db(val: float, floor: float = -120.0) -> float:
    if val <= 0.0:
        return floor
    return float(max(floor, 20.0 * math.log10(val)))


def butter_lp(x: np.ndarray, fc: float, order: int = 2) -> np.ndarray:
    fc = float(np.clip(fc, 20.0, SR * 0.47))
    return sosfilt(butter(order, fc, "low", fs=SR, output="sos"), x, axis=0)


def butter_hp(x: np.ndarray, fc: float, order: int = 2) -> np.ndarray:
    fc = float(np.clip(fc, 15.0, SR * 0.47))
    return sosfilt(butter(order, fc, "high", fs=SR, output="sos"), x, axis=0)


def butter_bp(x: np.ndarray, lo: float, hi: float, order: int = 2) -> np.ndarray:
    lo = float(np.clip(lo, 15.0, SR * 0.45))
    hi = float(np.clip(hi, lo + 25.0, SR * 0.47))
    return sosfilt(butter(order, [lo, hi], "band", fs=SR, output="sos"), x, axis=0)


def butter_lp_zero(x: np.ndarray, fc: float, order: int = 2) -> np.ndarray:
    fc = float(np.clip(fc, 20.0, SR * 0.47))
    return sosfiltfilt(butter(order, fc, "low", fs=SR, output="sos"), x, axis=0)


def peaking_eq_biquad(x: np.ndarray, fc: float, gain_db: float, q: float = 1.1) -> np.ndarray:
    """Gentle RBJ peaking EQ using sosfilt-compatible second-order section."""
    A = 10.0 ** (gain_db / 40.0)
    w0 = 2.0 * math.pi * fc / SR
    alpha = math.sin(w0) / (2.0 * q)
    b0 = 1.0 + alpha * A
    b1 = -2.0 * math.cos(w0)
    b2 = 1.0 - alpha * A
    a0 = 1.0 + alpha / A
    a1 = -2.0 * math.cos(w0)
    a2 = 1.0 - alpha / A
    sos = np.array([[b0 / a0, b1 / a0, b2 / a0, 1.0, a1 / a0, a2 / a0]], dtype=np.float64)
    return sosfilt(sos, x, axis=0)


def pink_noise(n: int, rng: np.random.Generator) -> np.ndarray:
    """Voss-free spectral 1/f pink noise normalized to unit std."""
    w = rng.standard_normal(n)
    spec = np.fft.rfft(w)
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    scale = 1.0 / np.maximum(freqs, 25.0) ** 0.5
    scale[0] = 0.0
    p = np.fft.irfft(spec * scale, n=n)
    std = np.std(p)
    return p / std if std > 1e-12 else p


def brown_noise(n: int, rng: np.random.Generator) -> np.ndarray:
    w = np.cumsum(rng.standard_normal(n))
    w -= np.linspace(w[0], w[-1], n)
    w = butter_hp(w, 22.0, order=2)
    m = np.max(np.abs(w))
    return w / m if m > 1e-12 else w


def soft_saturate(x: np.ndarray, drive: float = 1.25) -> np.ndarray:
    """Warm odd-harmonic tape-style soft clipping preserving near-unity gain."""
    return np.tanh(x * drive) / math.tanh(drive)


def pan_mono(x: np.ndarray, pan: float | np.ndarray) -> np.ndarray:
    """Equal-power stereo panning (-1.0 left .. +1.0 right)."""
    ang = (np.clip(pan, -1.0, 1.0) + 1.0) * (math.pi / 4.0)
    l = np.cos(ang)
    r = np.sin(ang)
    return np.stack([x * l, x * r], axis=1)


def stereo_widen(st: np.ndarray, amount: float = 1.2) -> np.ndarray:
    mid = 0.5 * (st[:, 0] + st[:, 1])
    side = 0.5 * (st[:, 0] - st[:, 1]) * amount
    return np.stack([mid + side, mid - side], axis=1)


def fade_edges(x: np.ndarray, fade_in_s: float = 0.002, fade_out_s: float = 0.008) -> np.ndarray:
    y = x.copy()
    ni = min(len(y) // 2, int(round(fade_in_s * SR)))
    no = min(len(y) // 2, int(round(fade_out_s * SR)))
    if ni > 0:
        curve = np.sin(np.linspace(0.0, math.pi / 2.0, ni)) ** 2
        y[:ni] *= curve[:, None] if y.ndim == 2 else curve
    if no > 0:
        curve = np.cos(np.linspace(0.0, math.pi / 2.0, no)) ** 2
        y[-no:] *= curve[:, None] if y.ndim == 2 else curve
    return y


def normalize_peak(x: np.ndarray, target_db: float = -1.5) -> np.ndarray:
    peak = float(np.max(np.abs(x)))
    if peak < 1e-12:
        return x
    return x * (db_to_lin(target_db) / peak)


def remove_dc(x: np.ndarray) -> np.ndarray:
    return x - np.mean(x, axis=0, keepdims=True)


def circular_master_chain(buf: np.ndarray, fn) -> np.ndarray:
    """Run causal mastering filters over a wrapped pad so the loop seam has zero discontinuity."""
    pad = min(len(buf), SR)
    wrapped = np.concatenate([buf[-pad:], buf, buf[:pad]], axis=0)
    out = fn(wrapped)
    return out[pad : pad + len(buf)]


def circular_add(buf: np.ndarray, clip: np.ndarray, start_idx: int, gain: float = 1.0) -> None:
    """Add stereo/mono clip into loop buffer with exact modular wrap-around."""
    total = len(buf)
    n = len(clip)
    s = start_idx % total
    if s + n <= total:
        buf[s : s + n] += clip * gain
    else:
        first = total - s
        buf[s:] += clip[:first] * gain
        rem = n - first
        if rem <= total:
            buf[:rem] += clip[first:] * gain
        else:
            # Handle tails longer than one loop by folding
            pos = first
            while pos < n:
                chunk = min(total, n - pos)
                buf[:chunk] += clip[pos : pos + chunk] * gain
                pos += chunk


def swept_bandpass_noise(
    n: int,
    f_start: float,
    f_end: float,
    rng: np.random.Generator,
    q: float = 2.0,
    shape: str = "linear",
    use_pink: bool = True,
    block: int = 256,
) -> np.ndarray:
    """Time-varying swept bandpass filter with overlap context (click-free)."""
    src = pink_noise(n, rng) if use_pink else rng.standard_normal(n)
    out = np.zeros(n, dtype=np.float64)
    zi_len = 2400
    for i in range(0, n, block):
        hi = min(n, i + block)
        frac = (i + 0.5 * (hi - i)) / max(1, n)
        if shape == "arch":
            u = math.sin(math.pi * frac)
        elif shape == "exp":
            u = frac ** 1.7
        elif shape == "inv_exp":
            u = 1.0 - (1.0 - frac) ** 1.7
        else:
            u = frac
        fc = f_start * ((f_end / f_start) ** u) if f_start > 0 and f_end > 0 else f_start + (f_end - f_start) * u
        bw = fc / q
        lo = float(np.clip(fc - bw * 0.5, 25.0, SR * 0.44))
        hi_f = float(np.clip(fc + bw * 0.5, lo + 40.0, SR * 0.47))
        ctx_s = max(0, i - zi_len)
        seg = butter_bp(src[ctx_s:hi], lo, hi_f, order=2)
        out[i:hi] = seg[-(hi - i) :]
    m = np.max(np.abs(out))
    return out / m if m > 1e-12 else out


def make_room_ir(rt60: float, rng: np.random.Generator, brightness_hz: float = 4200.0) -> np.ndarray:
    """Warm stereo synthetic room impulse response for editorial depth."""
    n = int(round(rt60 * 1.15 * SR))
    t = np.arange(n, dtype=np.float64) / SR
    ir = np.zeros((n, 2), dtype=np.float64)
    # Discrete early reflections (stereo Asymmetric)
    early_ms = [
        (7.3, 0.42, 0.24),
        (11.9, 0.20, 0.39),
        (17.4, 0.31, 0.16),
        (24.1, 0.14, 0.29),
        (31.8, 0.22, 0.12),
        (41.2, 0.11, 0.18),
    ]
    for ms, gl, gr in early_ms:
        idx = int(round(ms * 0.001 * SR))
        if idx < n:
            ir[idx, 0] += gl
            ir[idx, 1] += gr
    # Decorrelated damped noise tail
    decay = np.exp(-6.9078 * t / rt60) * np.minimum(1.0, t / 0.014)
    for ch in range(2):
        tail = rng.standard_normal(n) * decay * 0.09
        tail = butter_lp(tail, brightness_hz, order=2)
        tail = butter_hp(tail, 110.0, order=1)
        ir[:, ch] += tail
    energy = float(np.sqrt(np.mean(np.sum(ir ** 2, axis=0))))
    return ir / max(energy * 22.0, 1e-9)


def circular_reverb(st: np.ndarray, ir: np.ndarray, wet: float = 0.20) -> np.ndarray:
    """Convolve stereo signal with room IR and fold tail circularly for seamless loops."""
    n = len(st)
    out = np.zeros_like(st)
    for ch in range(2):
        conv = fftconvolve(st[:, ch], ir[:, ch], mode="full")
        folded = np.zeros(n, dtype=np.float64)
        pos = 0
        while pos < len(conv):
            chunk = min(n, len(conv) - pos)
            folded[:chunk] += conv[pos : pos + chunk]
            pos += chunk
        out[:, ch] = folded
    return st * (1.0 - wet * 0.35) + out * wet


def circular_pingpong_delay(st: np.ndarray, delay_s: float, feedback: float = 0.36, wet: float = 0.26, lp_hz: float = 3400.0) -> np.ndarray:
    """Multi-tap circular stereo ping-pong delay preserving loop boundaries."""
    n = len(st)
    d = max(1, int(round(delay_s * SR)))
    acc = np.zeros_like(st)
    tap_l = butter_lp(st[:, 0], lp_hz, order=1)
    tap_r = butter_lp(st[:, 1], lp_hz, order=1)
    cur_l, cur_r = tap_l, tap_r
    for k in range(1, 6):
        g = feedback ** k
        if g < 0.015:
            break
        shift = (k * d) % n
        if k % 2 == 1:
            acc[:, 0] += np.roll(cur_r, shift) * g
            acc[:, 1] += np.roll(cur_l, shift) * g
        else:
            acc[:, 0] += np.roll(cur_l, shift) * g
            acc[:, 1] += np.roll(cur_r, shift) * g
        cur_l = butter_lp(cur_l, max(900.0, lp_hz * 0.78), order=1)
        cur_r = butter_lp(cur_r, max(900.0, lp_hz * 0.78), order=1)
    return st + acc * wet


def midi_hz(m: float) -> float:
    return 440.0 * (2.0 ** ((m - 69.0) / 12.0))


def note_hz(name: str) -> float:
    match = re.fullmatch(r"([A-Ga-g])([#b]?)(-?\d+)", name.strip())
    if not match:
        raise ValueError(f"Invalid note: {name!r}")
    base = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}[match.group(1).upper()]
    acc = {"": 0, "#": 1, "b": -1}[match.group(2)]
    octv = int(match.group(3))
    return midi_hz((octv + 1) * 12 + base + acc)


# ---------------------------------------------------------------------------
# Musical Instrument Voices (warm, non-harsh, studio editorial palette)
# ---------------------------------------------------------------------------

def rhodes_voice(freq: float, dur: float, vel: float = 0.8) -> np.ndarray:
    """Warm Rhodes-style electric piano chord note (fundamental + mellow FM tine)."""
    t = t_axis(dur)
    att = np.minimum(1.0, t / 0.009)
    env_body = att * np.exp(-t / max(0.35, dur * 0.95))
    env_tine = att * np.exp(-t / 0.22)
    env_rel = np.minimum(1.0, (dur - t) / 0.06)
    mod = np.sin(2.0 * math.pi * freq * 1.0 * t) * 0.85 * env_tine
    body = np.sin(2.0 * math.pi * freq * t + 0.35 * mod)
    h2 = 0.26 * np.sin(2.0 * math.pi * freq * 2.0 * t) * np.exp(-t / (dur * 0.65))
    tine = 0.14 * np.sin(2.0 * math.pi * freq * 7.0 * t) * np.exp(-t / 0.06)
    # Soft stereo-like detune shimmer handled by caller panning/chord voicing
    y = (body * env_body + h2 * env_body + tine * env_tine) * env_rel * vel
    return butter_lp(y, min(3800.0, freq * 8.0), order=2)


def muted_pluck(freq: float, dur: float, vel: float = 0.7, brightness: float = 0.45) -> np.ndarray:
    """Warm analog marimba / kalimba-like editorial ostinato pluck."""
    t = t_axis(dur)
    env = np.minimum(1.0, t / 0.004) * np.exp(-t / (0.14 + 0.22 * (1.0 - min(1.0, freq / 900.0))))
    env_hi = np.minimum(1.0, t / 0.002) * np.exp(-t / 0.045)
    sig = (
        np.sin(2.0 * math.pi * freq * t)
        + 0.32 * brightness * np.sin(2.0 * math.pi * freq * 2.0 * t) * env_hi
        + 0.18 * brightness * np.sin(2.0 * math.pi * freq * 3.01 * t) * env_hi
        + 0.08 * np.sin(2.0 * math.pi * freq * 4.0 * t) * np.exp(-t / 0.025)
    )
    rel = np.minimum(1.0, (dur - t) / 0.015)
    return butter_lp(sig * env * rel * vel, 1800.0 + 2800.0 * brightness, order=2)


def felt_piano_voice(freq: float, dur: float, vel: float = 0.75, rng: np.random.Generator | None = None) -> np.ndarray:
    """Soft felt-piano tone with subtle hammer thump and harmonic decay."""
    t = t_axis(dur)
    att = np.minimum(1.0, t / 0.011)
    env = att * np.exp(-t / max(0.55, dur * 0.85))
    y = np.zeros_like(t)
    for h, amp, d_fac in [(1, 1.0, 1.0), (2, 0.38, 0.65), (3, 0.14, 0.42), (4, 0.06, 0.25)]:
        fh = freq * h * (1.0 + 0.0004 * h * h)
        y += amp * np.sin(2.0 * math.pi * fh * t) * np.exp(-t / max(0.12, dur * d_fac))
    y *= att
    if rng is not None:
        hammer = butter_lp(rng.standard_normal(len(t)), 900.0, order=2) * np.exp(-t / 0.012) * 0.08
        y += hammer
    y = butter_lp(y, 2400.0, order=2)
    rel = np.minimum(1.0, (dur - t) / 0.09)
    return y * rel * vel


def warm_bass_note(freq: float, dur: float, vel: float = 0.85, drive: float = 1.4, cutoff: float = 520.0) -> np.ndarray:
    """Rounded analog sub/mid bass note with controlled harmonic warmth."""
    t = t_axis(dur)
    att = np.minimum(1.0, t / 0.012)
    rel = np.minimum(1.0, (dur - t) / 0.035)
    env = att * np.exp(-t / max(0.28, dur * 0.9)) * rel
    saw = 2.0 * ((t * freq) % 1.0) - 1.0
    sub = np.sin(2.0 * math.pi * freq * t)
    sig = 0.68 * sub + 0.32 * butter_lp(saw, cutoff * 1.25, order=2)
    sig = soft_saturate(sig, drive)
    return butter_lp(sig, cutoff, order=2) * env * vel


def soft_pad_chord(freqs: list[float], dur: float, vel: float = 0.5, cutoff: float = 1100.0) -> np.ndarray:
    """Lush wide stereo detuned warm analog pad chord."""
    t = t_axis(dur)
    fade_in = np.sin(np.minimum(1.0, t / max(0.4, dur * 0.28)) * math.pi / 2.0)
    fade_out = np.cos(np.maximum(0.0, (t - dur * 0.72) / max(0.4, dur * 0.28)) * math.pi / 2.0)
    env = np.clip(fade_in * fade_out, 0.0, 1.0)
    l = np.zeros_like(t)
    r = np.zeros_like(t)
    for i, f in enumerate(freqs):
        det = 0.0045 + 0.0012 * (i % 3)
        for d, ch_buf in [(-det, l), (det, r)]:
            saw = 2.0 * ((t * f * (1.0 + d) + 0.17 * i) % 1.0) - 1.0
            tri = 2.0 * np.abs(2.0 * ((t * f * (1.0 - d * 0.5) + 0.31 * i) % 1.0) - 1.0) - 1.0
            ch_buf += (0.55 * saw + 0.45 * tri) / len(freqs)
    st = np.stack([l, r], axis=1)
    st = butter_lp(st, cutoff, order=2)
    st = butter_hp(st, 110.0, order=1)
    return st * env[:, None] * vel


def synth_kick(f_hi: float = 135.0, f_lo: float = 44.0, dur: float = 0.28, click_amt: float = 0.18, rng: np.random.Generator | None = None) -> np.ndarray:
    t = t_axis(dur)
    f = f_lo + (f_hi - f_lo) * np.exp(-t / 0.032)
    phase = 2.0 * math.pi * np.cumsum(f) / SR
    body = np.sin(phase) * np.exp(-t / 0.088)
    click = np.zeros_like(t)
    if rng is not None and click_amt > 0:
        click = butter_bp(rng.standard_normal(len(t)), 1400.0, 4200.0, order=2) * np.exp(-t / 0.0045) * click_amt
    return fade_edges(soft_saturate(body * 1.15 + click, 1.35), 0.001, 0.015)


def synth_rim_brush(rng: np.random.Generator, mode: str = "rim") -> np.ndarray:
    dur = 0.16 if mode == "rim" else 0.22
    t = t_axis(dur)
    if mode == "rim":
        wood = (
            np.sin(2.0 * math.pi * 410.0 * t) * np.exp(-t / 0.016) * 0.55
            + np.sin(2.0 * math.pi * 1120.0 * t) * np.exp(-t / 0.009) * 0.40
        )
        snap = butter_bp(rng.standard_normal(len(t)), 1500.0, 5200.0, order=2) * np.exp(-t / 0.018) * 0.45
        return fade_edges(wood + snap, 0.001, 0.01)
    # Soft editorial brush snare
    brush = butter_bp(pink_noise(len(t), rng), 700.0, 5200.0, order=2) * np.exp(-t / 0.055) * 0.72
    body = np.sin(2.0 * math.pi * 195.0 * t) * np.exp(-t / 0.025) * 0.30
    return fade_edges(brush + body, 0.002, 0.02)


def synth_shaker(rng: np.random.Generator, accent: float = 1.0, dur: float = 0.075, brightness: float = 6500.0) -> np.ndarray:
    t = t_axis(dur)
    env = np.minimum(1.0, t / 0.004) * np.exp(-t / 0.022)
    n = butter_bp(rng.standard_normal(len(t)), brightness * 0.65, min(14500.0, brightness * 1.65), order=2)
    return fade_edges(n * env * accent, 0.001, 0.008)


def synth_tock(freq: float = 980.0, dur: float = 0.055, rng: np.random.Generator | None = None) -> np.ndarray:
    """Dry newsroom clockwork tick."""
    t = t_axis(dur)
    sig = np.sin(2.0 * math.pi * freq * t) * np.exp(-t / 0.007) * 0.65
    sig += np.sin(2.0 * math.pi * freq * 2.4 * t) * np.exp(-t / 0.0035) * 0.35
    if rng is not None:
        sig += butter_hp(rng.standard_normal(len(t)), 2800.0, order=2) * np.exp(-t / 0.0025) * 0.32
    return fade_edges(sig, 0.0005, 0.005)


# ---------------------------------------------------------------------------
# 3 Loopable BGM Beds (48 kHz stereo, mathematically seamless loop endpoints)
# ---------------------------------------------------------------------------

def build_bgm_parchment(rng: np.random.Generator) -> tuple[np.ndarray, dict[str, Any]]:
    """117 BPM warm tactile editorial pulse (parchment sub-mode)."""
    bpm = 117.0
    beat_s = 60.0 / bpm
    bar_s = 4.0 * beat_s
    n_bars = 16
    total_s = n_bars * bar_s
    total_n = int(round(total_s * SR))
    buf = np.zeros((total_n, 2), dtype=np.float64)
    harp_bus = np.zeros((total_n, 2), dtype=np.float64)

    # Dm9 -> Bbmaj7 -> Fmaj9 -> C6/9 (2 bars each, x2 cycles)
    chords = [
        (["D3", "F3", "A3", "C4", "E4"], "D2", ["D4", "F4", "A4", "E5", "A4", "F4", "C5", "A4"]),
        (["Bb2", "D3", "F3", "A3", "C4"], "Bb1", ["D4", "F4", "A4", "C5", "A4", "F4", "D4", "F4"]),
        (["F2", "C3", "E3", "G3", "A3"], "F1", ["C4", "F4", "G4", "A4", "C5", "A4", "G4", "F4"]),
        (["C3", "E3", "G3", "A3", "D4"], "C2", ["E4", "G4", "A4", "D5", "C5", "A4", "G4", "E4"]),
    ]

    for bar in range(n_bars):
        ci = (bar // 2) % len(chords)
        notes, bass_note, arp = chords[ci]
        is_b = bar >= 8
        bar_pos = int(round(bar * bar_s * SR))

        # 1. Warm Rhodes chord swells on even bars (and gentle re-articulation on odd bars in B)
        if bar % 2 == 0 or (is_b and bar % 2 == 1):
            c_dur = bar_s * (1.92 if bar % 2 == 0 and not is_b else 1.05)
            for idx, nm in enumerate(notes):
                vel = (0.14 if not is_b else 0.16) * (0.9 if idx == 0 else 0.78)
                v = rhodes_voice(note_hz(nm), c_dur, vel=vel)
                pan = -0.35 + 0.70 * (idx / max(1, len(notes) - 1))
                circular_add(buf, pan_mono(v, pan), bar_pos + int(idx * 0.014 * SR))

        # 2. Muted marimba/kalimba editorial ostinato (8th notes with slight human swing)
        for step in range(8):
            swing = 0.011 if step % 2 == 1 else 0.0
            step_t = bar * bar_s + step * (beat_s * 0.5) + swing
            if not is_b and step in (3, 7) and bar % 2 == 0:
                continue  # breathing space in A-section
            nm = arp[step % len(arp)]
            vel = 0.13 * (1.0 if step in (0, 2, 4, 6) else 0.68) * (1.12 if is_b else 1.0)
            p_v = muted_pluck(note_hz(nm), 0.36, vel=vel, brightness=0.42 if not is_b else 0.62)
            pan = -0.45 if step % 2 == 0 else 0.45
            circular_add(harp_bus, pan_mono(p_v, pan), int(round(step_t * SR)))

        # 3. Syncopated warm bass
        bass_pattern = [(0.0, 1.45, 0.32), (1.5, 0.8, 0.20), (2.5, 1.25, 0.26)]
        if bar % 2 == 1:
            bass_pattern.append((3.5, 0.45, 0.18))
        for b_off, b_len, b_vel in bass_pattern:
            bn = warm_bass_note(note_hz(bass_note), b_len * beat_s, vel=b_vel * (1.08 if is_b else 0.95), drive=1.35, cutoff=430.0)
            circular_add(buf, pan_mono(bn, 0.0), int(round((bar * bar_s + b_off * beat_s) * SR)))

        # 4. Warm minimal kit: kick + brushed rim/snare + swung shaker
        kicks = [0.0, 2.5] if bar % 2 == 0 else [0.0, 1.75, 2.5]
        for ko in kicks:
            k = synth_kick(118.0, 46.0, 0.25, click_amt=0.14, rng=rng) * 0.36
            circular_add(buf, pan_mono(k, 0.0), int(round((bar * bar_s + ko * beat_s) * SR)))

        for so in [1.0, 3.0]:
            sn = synth_rim_brush(rng, mode="brush" if is_b else "rim") * (0.20 if is_b else 0.16)
            circular_add(buf, pan_mono(sn, 0.08 if so == 1.0 else -0.06), int(round((bar * bar_s + so * beat_s) * SR)))

        for s16 in range(16):
            if not is_b and s16 % 2 == 1 and s16 not in (7, 15):
                continue
            swing = 0.012 if s16 % 2 == 1 else 0.0
            acc = 0.065 if s16 % 4 == 2 else (0.045 if s16 % 2 == 0 else 0.032)
            sh = synth_shaker(rng, accent=acc, dur=0.065, brightness=5800.0)
            circular_add(buf, pan_mono(sh, -0.28 + 0.56 * ((s16 % 4) / 3.0)), int(round((bar * bar_s + s16 * 0.25 * beat_s + swing) * SR)))

    # Ping-pong echo on plucked ostinato (dotted 8th = 0.75 beat)
    harp_wet = circular_pingpong_delay(harp_bus, delay_s=0.75 * beat_s, feedback=0.34, wet=0.34, lp_hz=2800.0)
    buf += harp_wet

    # Subtle warm room tone bed (seam-free filtered circular noise)
    air = pink_noise(total_n, rng)
    air_st = np.stack([air, np.roll(air, 1777)], axis=1)
    air_st = butter_bp(air_st, 220.0, 3600.0, order=2) * 0.0045
    buf += air_st

    # Circular room reverb + VO-pocket EQ + gentle tape glue
    ir = make_room_ir(0.68, rng, brightness_hz=3800.0)
    buf = circular_reverb(buf, ir, wet=0.22)
    buf = stereo_widen(buf, 1.12)
    buf = circular_master_chain(buf, lambda x: butter_lp(peaking_eq_biquad(butter_hp(x, 34.0, order=2), 2900.0, gain_db=-3.2, q=0.9), 10500.0, order=2))
    buf = soft_saturate(buf, 1.18)
    buf = remove_dc(buf)
    buf = normalize_peak(buf, -3.0)

    return buf, {
        "sub_mode": "parchment",
        "bpm": bpm,
        "bars": n_bars,
        "key": "D minor / F major (Dm9-Bbmaj7-Fmaj9-C6/9)",
        "loopable": True,
        "description": "Warm editorial Rhodes + muted kalimba/marimba 8th ostinato + rounded sub-bass + brushed percussion.",
    }


def build_bgm_dispatch(rng: np.random.Generator) -> tuple[np.ndarray, dict[str, Any]]:
    """124 BPM urgent investigative newsroom pulse (dispatch sub-mode)."""
    bpm = 124.0
    beat_s = 60.0 / bpm
    bar_s = 4.0 * beat_s
    n_bars = 16
    total_s = n_bars * bar_s
    total_n = int(round(total_s * SR))
    buf = np.zeros((total_n, 2), dtype=np.float64)
    tick_bus = np.zeros((total_n, 2), dtype=np.float64)

    # Cm -> Abmaj7 -> Fm9 -> G7sus4 (driving newsroom tension)
    prog = [
        (["C3", "G3", "Eb4", "Bb4"], "C2"),
        (["Ab2", "Eb3", "C4", "G4"], "Ab1"),
        (["F2", "C3", "Ab3", "G4"], "F1"),
        (["G2", "D3", "C4", "F4"], "G1"),
    ]

    for bar in range(n_bars):
        ci = (bar // 2) % len(prog)
        chord_notes, bass_root = prog[ci]
        is_b = bar >= 8
        bar_pos = int(round(bar * bar_s * SR))

        # 1. Slow dark analog pad per 2-bar chord
        if bar % 2 == 0:
            pad_c = soft_pad_chord([note_hz(n) for n in chord_notes], 2.0 * bar_s, vel=0.14 if not is_b else 0.18, cutoff=780.0 if not is_b else 1180.0)
            circular_add(buf, pad_c, bar_pos)

        # 2. Driving 16th-note muted bass pulse (sidechain-like quarter-note ducking baked in)
        bf = note_hz(bass_root)
        for s16 in range(16):
            pos_t = bar * bar_s + s16 * 0.25 * beat_s
            in_beat = s16 % 4
            sc = 0.55 if in_beat == 0 else (0.85 if in_beat == 1 else 1.0)
            oct_jump = 2.0 if (is_b and s16 in (6, 14)) else 1.0
            acc = 1.0 if s16 % 4 == 2 else (0.78 if s16 % 2 == 0 else 0.56)
            bn = warm_bass_note(bf * oct_jump, 0.21 * beat_s, vel=0.26 * sc * acc, drive=1.65, cutoff=560.0 if not is_b else 760.0)
            circular_add(buf, pan_mono(bn, 0.0), int(round(pos_t * SR)))

        # 3. Staccato low-mid investigative ostinato stabs (eighth-note tension)
        if is_b or bar >= 2:
            stab_f = note_hz(chord_notes[2]) * 0.5
            for off in [0.0, 0.75, 1.5, 2.5, 3.25]:
                vel = 0.11 if is_b else 0.075
                st = muted_pluck(stab_f, 0.18, vel=vel, brightness=0.58 if is_b else 0.35)
                circular_add(buf, pan_mono(st, -0.32 if off < 2.0 else 0.32), int(round((bar * bar_s + off * beat_s) * SR)))

        # 4. Newsroom clockwork ticks (16th-note telegraph feel)
        for s16 in range(16):
            pos_t = bar * bar_s + s16 * 0.25 * beat_s
            if not is_b and s16 % 2 == 1 and s16 not in (11, 15):
                continue
            freq = 1480.0 if s16 % 4 == 0 else 1120.0
            tk = synth_tock(freq=freq, dur=0.045, rng=rng) * (0.095 if s16 % 4 == 0 else 0.055)
            pan = -0.38 if s16 % 2 == 0 else 0.38
            circular_add(tick_bus, pan_mono(tk, pan), int(round(pos_t * SR)))

        # 5. Tight urgent kick + dry rim/clap + turnaround tom fill at bars 7 & 15
        kick_steps = [0.0, 1.5, 2.0, 3.5] if is_b else [0.0, 2.0, 3.5]
        for ko in kick_steps:
            k = synth_kick(152.0, 42.0, 0.24, click_amt=0.22, rng=rng) * 0.42
            circular_add(buf, pan_mono(k, 0.0), int(round((bar * bar_s + ko * beat_s) * SR)))

        for so in [1.0, 3.0]:
            sn = synth_rim_brush(rng, mode="rim") * (0.24 if is_b else 0.18)
            circular_add(buf, pan_mono(sn, 0.0), int(round((bar * bar_s + so * beat_s) * SR)))

        if bar in (7, 15):
            for idx, (to, tf) in enumerate([(3.0, 140.0), (3.25, 120.0), (3.5, 102.0), (3.75, 86.0)]):
                tom = synth_kick(tf * 1.4, tf * 0.72, 0.16, click_amt=0.12, rng=rng) * (0.22 + 0.04 * idx)
                circular_add(buf, pan_mono(tom, -0.3 + 0.2 * idx), int(round((bar * bar_s + to * beat_s) * SR)))

    # Stereo subtle dotted-16th delay on clock ticks
    buf += circular_pingpong_delay(tick_bus, delay_s=0.375 * beat_s, feedback=0.28, wet=0.25, lp_hz=4200.0)

    # Low newsroom rumble floor
    sub_bed = brown_noise(total_n, rng)
    sub_bed = butter_lp(sub_bed, 160.0, order=2) * 0.014
    buf += pan_mono(sub_bed, 0.0)

    # Darker reverb + weight in 1300-1700 Hz + VO carve around 3 kHz
    ir = make_room_ir(0.55, rng, brightness_hz=3100.0)
    buf = circular_reverb(buf, ir, wet=0.18)
    buf = stereo_widen(buf, 1.18)
    buf = circular_master_chain(buf, lambda x: butter_lp(peaking_eq_biquad(butter_hp(x, 32.0, order=2), 2900.0, gain_db=-3.5, q=0.9), 9800.0, order=2))
    buf = soft_saturate(buf, 1.28)
    buf = remove_dc(buf)
    buf = normalize_peak(buf, -3.0)

    return buf, {
        "sub_mode": "dispatch",
        "bpm": bpm,
        "bars": n_bars,
        "key": "C minor (Cm-Abmaj7-Fm9-G7sus4)",
        "loopable": True,
        "description": "Urgent 124 BPM investigative pulse: 16th muted bass, clockwork ticks, dark analog pad, punchy dry percussion.",
    }


def build_bgm_dossier(rng: np.random.Generator) -> tuple[np.ndarray, dict[str, Any]]:
    """92 BPM slow forensic noir atmosphere (dossier sub-mode)."""
    bpm = 92.0
    beat_s = 60.0 / bpm
    bar_s = 4.0 * beat_s
    n_bars = 12
    total_s = n_bars * bar_s
    total_n = int(round(total_s * SR))
    buf = np.zeros((total_n, 2), dtype=np.float64)
    motif_bus = np.zeros((total_n, 2), dtype=np.float64)

    # Em9 -> Cmaj7 -> Am9 -> B7b9 (3 full 4-bar noir cycles)
    chords = [
        (["E2", "B2", "G3", "D4", "F#4"], "E1", ["B4", "G4", "F#4"]),
        (["C2", "G2", "B2", "E3", "G3"], "C1", ["E4", "B4", "G4"]),
        (["A2", "E3", "G3", "B3", "C4"], "A1", ["C5", "B4", "G4"]),
        (["B2", "D#3", "A3", "C4", "F#4"], "B1", ["F#4", "D#4", "C4"]),
    ]

    for bar in range(n_bars):
        ci = bar % len(chords)
        cycle = bar // len(chords)  # 0, 1, 2
        c_notes, bass_root, motif = chords[ci]
        bar_pos = int(round(bar * bar_s * SR))

        # 1. Bowed dark pad / sub drone
        pad = soft_pad_chord([note_hz(n) for n in c_notes[:4]], bar_s * 1.08, vel=0.19 if cycle > 0 else 0.15, cutoff=680.0 + 180.0 * cycle)
        circular_add(buf, pad, bar_pos)

        # 2. Deep double-bass swell
        bn = warm_bass_note(note_hz(bass_root) * 2.0, bar_s * 0.92, vel=0.28, drive=1.45, cutoff=310.0)
        circular_add(buf, pan_mono(bn, 0.0), bar_pos)

        # 3. Sparse felt-piano chords with gentle roll
        for idx, nm in enumerate(c_notes[1:]):
            roll = int(idx * 0.042 * SR)
            fp = felt_piano_voice(note_hz(nm), bar_s * 0.95, vel=0.13 + 0.02 * cycle, rng=rng)
            pan = -0.32 + 0.22 * idx
            circular_add(buf, pan_mono(fp, pan), bar_pos + roll)

        # 4. Eerie vibraphone/glass motif in cycles 1 and 2
        if cycle >= 1:
            offsets = [1.5, 2.75, 3.5] if cycle == 1 else [0.75, 1.5, 3.0]
            for j, off in enumerate(offsets):
                f = note_hz(motif[j % len(motif)])
                t = t_axis(1.6)
                bell = (np.sin(2.0 * math.pi * f * t) + 0.25 * np.sin(2.0 * math.pi * f * 2.0 * t)) * np.minimum(1.0, t / 0.015) * np.exp(-t / 0.82)
                circular_add(motif_bus, pan_mono(bell * 0.085, 0.42 if j % 2 == 0 else -0.42), int(round((bar * bar_s + off * beat_s) * SR)))

        # 5. Slow half-time heartbeat kick + forensic rim click on beat 3
        k1 = synth_kick(96.0, 38.0, 0.34, click_amt=0.06, rng=rng) * 0.34
        circular_add(buf, pan_mono(k1, 0.0), bar_pos)
        if bar % 2 == 1:
            k2 = synth_kick(88.0, 36.0, 0.30, click_amt=0.05, rng=rng) * 0.22
            circular_add(buf, pan_mono(k2, 0.0), int(round((bar * bar_s + 0.52 * beat_s) * SR)))

        if cycle >= 1 or bar % 2 == 1:
            rim = synth_rim_brush(rng, mode="rim") * 0.14
            circular_add(buf, pan_mono(rim, -0.14), int(round((bar * bar_s + 2.0 * beat_s) * SR)))

    # Circular stereo tape delay on vibraphone motif
    buf += circular_pingpong_delay(motif_bus, delay_s=0.75 * beat_s, feedback=0.45, wet=0.42, lp_hz=2300.0)

    # Archival vinyl crackle & room hiss (deterministic, sparse, non-distracting)
    crackle_l = np.zeros(total_n, dtype=np.float64)
    crackle_r = np.zeros(total_n, dtype=np.float64)
    n_pops = int(total_s * 14)
    pop_idx = rng.integers(0, total_n, size=n_pops)
    pop_amp = rng.uniform(0.008, 0.045, size=n_pops) * rng.choice([-1.0, 1.0], size=n_pops)
    for i, a in zip(pop_idx, pop_amp):
        if rng.random() < 0.5:
            crackle_l[i] += a
        else:
            crackle_r[i] += a
    crackle = np.stack([butter_bp(crackle_l, 1200.0, 6200.0, order=1), butter_bp(crackle_r, 1200.0, 6200.0, order=1)], axis=1)
    hiss = pink_noise(total_n, rng)
    hiss_st = butter_bp(np.stack([hiss, np.roll(hiss, 2503)], axis=1), 350.0, 3200.0, order=1) * 0.0055
    buf += crackle + hiss_st

    # Subtle cyclic tape pitch drift (exact integer cycles => seamless loop!)
    t_all = np.arange(total_n, dtype=np.float64)
    drift = 16.0 * np.sin(2.0 * math.pi * 2.0 * t_all / total_n) + 7.0 * np.sin(2.0 * math.pi * 5.0 * t_all / total_n)
    idx_f = (t_all + drift) % total_n
    idx0 = np.floor(idx_f).astype(np.int64)
    frac = (idx_f - idx0)[:, None]
    buf = buf[idx0] * (1.0 - frac) + buf[(idx0 + 1) % total_n] * frac

    # Lush dark circular noir room reverb
    ir = make_room_ir(1.15, rng, brightness_hz=2600.0)
    buf = circular_reverb(buf, ir, wet=0.30)
    buf = stereo_widen(buf, 1.22)
    buf = circular_master_chain(buf, lambda x: butter_lp(peaking_eq_biquad(butter_hp(x, 30.0, order=2), 2700.0, gain_db=-3.0, q=0.9), 7800.0, order=2))
    buf = soft_saturate(buf, 1.22)
    buf = remove_dc(buf)
    buf = normalize_peak(buf, -3.0)

    return buf, {
        "sub_mode": "dossier",
        "bpm": bpm,
        "bars": n_bars,
        "key": "E minor noir (Em9-Cmaj7-Am9-B7b9)",
        "loopable": True,
        "description": "92 BPM forensic noir atmosphere: felt piano, bowed dark pad, double-bass swell, vinyl crackle, tape drift, vibraphone motif.",
    }


# ---------------------------------------------------------------------------
# 18 Core Editorial Motion-Graphics SFX/Foley Cues (48 kHz stereo PCM-24)
# ---------------------------------------------------------------------------

def sfx_whoosh_fast(rng: np.random.Generator) -> tuple[np.ndarray, list[str], str]:
    d = 0.34
    t = t_axis(d)
    n = len(t)
    env = np.sin(math.pi * (t / d) ** 0.78) ** 2.2
    core = swept_bandpass_noise(n, 380.0, 4200.0, rng, q=1.5, shape="arch", use_pink=True) * env
    air = swept_bandpass_noise(n, 2600.0, 7200.0, rng, q=2.2, shape="exp", use_pink=False) * env * 0.36
    sub = np.sin(2.0 * math.pi * np.cumsum(135.0 - 70.0 * (t / d)) / SR) * np.sin(math.pi * t / d) ** 2 * 0.32
    pan = np.linspace(-0.72, 0.72, n)
    st = pan_mono(core + air, pan) + pan_mono(sub, 0.0)
    return normalize_peak(fade_edges(remove_dc(st), 0.004, 0.025), -1.5), ["whoosh", "transition", "fast"], "Tight L-to-R editorial transition swoosh with subtle sub air."


def sfx_whoosh_soft(rng: np.random.Generator) -> tuple[np.ndarray, list[str], str]:
    d = 0.68
    t = t_axis(d)
    n = len(t)
    env = np.sin(math.pi * t / d) ** 1.9
    body = swept_bandpass_noise(n, 240.0, 1950.0, rng, q=1.3, shape="arch", use_pink=True) * env
    velvet = butter_lp(pink_noise(n, rng), 920.0, order=2) * env * 0.38
    pan = np.linspace(0.45, -0.45, n)
    st = pan_mono(body + velvet, pan)
    return normalize_peak(fade_edges(remove_dc(st), 0.015, 0.06), -1.8), ["whoosh", "slide", "soft"], "Silky low-mid R-to-L slide swoosh for cards and gentle transitions."


def sfx_whip_pan(rng: np.random.Generator) -> tuple[np.ndarray, list[str], str]:
    d = 0.25
    t = t_axis(d)
    n = len(t)
    # Rapid Doppler air snap + crisp transient mid punch
    env = (np.sin(math.pi * (t / d) ** 0.65) ** 2.6)
    swoop = swept_bandpass_noise(n, 4800.0, 420.0, rng, q=1.7, shape="inv_exp", use_pink=True) * env
    snap = butter_bp(rng.standard_normal(n), 900.0, 5200.0, order=2) * np.exp(-((t - 0.065) / 0.018) ** 2) * 0.65
    thump = np.sin(2.0 * math.pi * np.cumsum(160.0 * np.exp(-t / 0.05) + 52.0) / SR) * np.exp(-t / 0.055) * 0.42
    pan = np.sin(np.linspace(-1.0, 1.0, n) * math.pi * 0.5) * 0.85
    st = pan_mono(swoop + snap, pan) + pan_mono(thump, 0.0)
    return normalize_peak(fade_edges(remove_dc(st), 0.002, 0.02), -1.2), ["whip", "pan", "camera", "cut"], "High-energy camera whip-pan with Doppler air sweep and tight transient."


def sfx_paper_flip(rng: np.random.Generator) -> tuple[np.ndarray, list[str], str]:
    d = 0.40
    t = t_axis(d)
    n = len(t)
    # 3 micro-stages: lift friction -> crisp page curl crackle -> soft settle flap
    e1 = np.exp(-((t - 0.055) / 0.032) ** 2) * 0.45
    e2 = np.exp(-((t - 0.165) / 0.058) ** 2) * 1.0
    e3 = np.exp(-((t - 0.295) / 0.042) ** 2) * 0.55
    base = butter_bp(pink_noise(n, rng), 900.0, 5400.0, order=2) * (e1 + e2 + e3)
    crisp = butter_hp(rng.standard_normal(n), 2800.0, order=2)
    crackle_gate = (rng.random(n) > 0.992).astype(np.float64)
    crackle = butter_lp(crackle_gate * crisp, 8500.0, order=1) * e2 * 5.0
    flap = butter_lp(pink_noise(n, rng), 420.0, order=2) * np.exp(-((t - 0.285) / 0.025) ** 2) * 0.55
    pan = np.linspace(-0.28, 0.32, n)
    st = pan_mono(base + crackle * 0.38, pan) + pan_mono(flap, 0.12)
    return normalize_peak(fade_edges(remove_dc(st), 0.003, 0.03), -1.5), ["paper", "flip", "page", "dossier"], "Multi-stage tactile archival page turn: lift, curl crackle, soft settle."


def sfx_paper_slide(rng: np.random.Generator) -> tuple[np.ndarray, list[str], str]:
    d = 0.46
    t = t_axis(d)
    n = len(t)
    env = np.minimum(1.0, t / 0.035) * np.exp(-np.maximum(0.0, t - 0.14) / 0.11)
    fric = butter_bp(pink_noise(n, rng), 650.0, 3900.0, order=2) * env
    texture = butter_bp(rng.standard_normal(n), 1800.0, 6200.0, order=2) * env * 0.24 * (0.7 + 0.3 * np.sin(2.0 * math.pi * 24.0 * t))
    stop_tap = np.sin(2.0 * math.pi * 230.0 * t) * np.exp(-((t - 0.31) / 0.015) ** 2) * 0.18
    pan = np.linspace(-0.42, 0.18, n)
    st = pan_mono(fric + texture, pan) + pan_mono(stop_tap, 0.18)
    return normalize_peak(fade_edges(remove_dc(st), 0.005, 0.035), -1.8), ["paper", "slide", "polaroid", "card"], "Cardstock or Polaroid gliding across a matte desk with gentle stop tap."


def sfx_marker_wipe(rng: np.random.Generator) -> tuple[np.ndarray, list[str], str]:
    d = 0.42
    t = t_axis(d)
    n = len(t)
    # Felt chisel-tip highlighter swoosh across textured paper
    env = np.sin(math.pi * np.clip(t / d, 0.0, 1.0)) ** 0.72
    wobble = 0.82 + 0.18 * np.sin(2.0 * math.pi * 17.0 * t)
    stroke = swept_bandpass_noise(n, 1650.0, 3300.0, rng, q=2.1, shape="linear", use_pink=True) * env * wobble
    fiber = butter_bp(rng.standard_normal(n), 3200.0, 7400.0, order=2) * env * 0.28
    # Light tip press-on at start
    press = butter_lp(rng.standard_normal(n), 600.0, order=2) * np.exp(-t / 0.014) * 0.32
    pan = np.linspace(-0.55, 0.55, n)
    st = pan_mono(stroke + fiber + press, pan)
    return normalize_peak(fade_edges(remove_dc(st), 0.004, 0.02), -1.8), ["marker", "highlight", "amber", "pen"], "Crisp felt-tip highlighter wipe across toothy parchment paper."


def sfx_camera_shutter(rng: np.random.Generator) -> tuple[np.ndarray, list[str], str]:
    d = 0.19
    t = t_axis(d)
    n = len(t)
    # Two-stage mechanical SLR shutter: mirror slap/blade open (t=0.004) + blade close/return (t=0.088)
    s1 = (
        butter_hp(rng.standard_normal(n), 2100.0, order=2) * np.exp(-((t - 0.004) / 0.0028) ** 2) * 1.0
        + np.sin(2.0 * math.pi * 1450.0 * t) * np.exp(-((t - 0.005) / 0.008) ** 2) * 0.45
        + np.sin(2.0 * math.pi * 240.0 * t) * np.exp(-((t - 0.007) / 0.016) ** 2) * 0.55
    )
    s2 = (
        butter_bp(rng.standard_normal(n), 1500.0, 6200.0, order=2) * np.exp(-((t - 0.088) / 0.0038) ** 2) * 0.78
        + np.sin(2.0 * math.pi * 920.0 * t) * np.exp(-((t - 0.090) / 0.007) ** 2) * 0.35
        + butter_lp(rng.standard_normal(n), 780.0, order=2) * np.exp(-((t - 0.096) / 0.018) ** 2) * 0.32
    )
    body = np.where(t >= 0.002, s1 + s2, 0.0)
    st = pan_mono(body, 0.0)
    # Subtle micro stereo housing reflection
    st[:, 0] += np.roll(body, 11) * 0.14
    st[:, 1] += np.roll(body, 19) * 0.14
    return normalize_peak(fade_edges(remove_dc(st), 0.001, 0.015), -1.5), ["shutter", "camera", "strobe", "photo"], "Synthesized mechanical SLR shutter click + mirror return clack."


def sfx_stamp_slam(rng: np.random.Generator) -> tuple[np.ndarray, list[str], str]:
    d = 0.34
    t = t_axis(d)
    n = len(t)
    # Pitch-dropping heavy rubber/wood stamp slam + crisp surface smack + micro bounce
    f_env = 148.0 * np.exp(-t / 0.026) + 52.0
    thump = np.sin(2.0 * math.pi * np.cumsum(f_env) / SR) * np.exp(-t / 0.072)
    wood = (
        np.sin(2.0 * math.pi * 310.0 * t) * np.exp(-t / 0.024) * 0.42
        + np.sin(2.0 * math.pi * 680.0 * t) * np.exp(-t / 0.014) * 0.25
    )
    smack = butter_bp(rng.standard_normal(n), 600.0, 4200.0, order=2) * np.exp(-t / 0.011) * 0.85
    bounce = np.sin(2.0 * math.pi * 118.0 * t) * np.exp(-((t - 0.115) / 0.022) ** 2) * 0.22
    sig = soft_saturate(thump * 1.1 + wood + smack + bounce, 1.45)
    st = pan_mono(sig, 0.0)
    st = stereo_widen(np.stack([st[:, 0], np.roll(st[:, 1], 7)], axis=1), 1.05)
    return normalize_peak(fade_edges(remove_dc(st), 0.001, 0.025), -1.2), ["stamp", "slam", "impact", "redact"], "Heavy rubber stamp slam with pitch-dropping body thump and wood desk bounce."


def sfx_sub_drop(rng: np.random.Generator) -> tuple[np.ndarray, list[str], str]:
    d = 1.38
    t = t_axis(d)
    # Glide 118 Hz -> 34 Hz with subtle 2nd harmonic so it reads on laptop/phone speakers
    f = 34.0 + 84.0 * np.exp(-t / 0.145)
    phase = 2.0 * math.pi * np.cumsum(f) / SR
    att = np.minimum(1.0, t / 0.006)
    env = att * np.exp(-t / 0.56)
    sub = np.sin(phase) * env
    harm2 = 0.22 * np.sin(2.0 * phase) * att * np.exp(-t / 0.28)
    air = butter_lp(pink_noise(len(t), rng), 260.0, order=2) * np.exp(-t / 0.12) * 0.28
    sig = soft_saturate(sub + harm2 + air, 1.30)
    st = pan_mono(sig, 0.0)
    return normalize_peak(fade_edges(remove_dc(st), 0.002, 0.08), -1.2), ["sub", "drop", "bass", "stat", "kpi"], "Clean cinematic sub-bass drop (118 -> 34 Hz) with audible 2nd-harmonic warmth."


def sfx_impact_boom(rng: np.random.Generator) -> tuple[np.ndarray, list[str], str]:
    d = 1.85
    t = t_axis(d)
    n = len(t)
    f = 36.0 + 130.0 * np.exp(-t / 0.065)
    sub = np.sin(2.0 * math.pi * np.cumsum(f) / SR) * np.minimum(1.0, t / 0.004) * np.exp(-t / 0.62)
    punch = butter_bp(rng.standard_normal(n), 180.0, 2200.0, order=2) * np.exp(-t / 0.042) * 0.85
    blast = butter_lp(pink_noise(n, rng), 920.0, order=2) * np.minimum(1.0, t / 0.015) * np.exp(-t / 0.45) * 0.62
    mono = soft_saturate(sub * 1.15 + punch + blast, 1.5)
    st = pan_mono(mono, 0.0)
    ir = make_room_ir(1.25, rng, brightness_hz=2100.0)
    wet_l = fftconvolve(st[:, 0], ir[:, 0], mode="full")[:n]
    wet_r = fftconvolve(st[:, 1], ir[:, 1], mode="full")[:n]
    st = st * 0.90 + np.stack([wet_l, wet_r], axis=1) * 0.28
    st = butter_hp(st, 28.0, order=2)
    return normalize_peak(fade_edges(remove_dc(st), 0.002, 0.14), -1.2), ["impact", "boom", "hit", "reveal"], "Full-weight title/reveal boom with crisp mid punch and dark room tail."


def _build_riser(d: float, rng: np.random.Generator, wide: bool = False) -> np.ndarray:
    t = t_axis(d)
    n = len(t)
    u = t / d
    amp = (u ** 2.15) * np.minimum(1.0, (d - t) / 0.008)
    noise_sweep = swept_bandpass_noise(n, 180.0, 6200.0 if not wide else 8400.0, rng, q=1.8, shape="exp", use_pink=True) * amp
    # Detuned rising fifth + octave harmonic synth tension
    f0 = 110.0 * (2.0 ** (u * 2.0))
    p1 = 2.0 * math.pi * np.cumsum(f0 * 0.996) / SR
    p2 = 2.0 * math.pi * np.cumsum(f0 * 1.004) / SR
    p3 = 2.0 * math.pi * np.cumsum(f0 * 1.498) / SR
    synth_l = (np.sin(p1) + 0.45 * np.sin(p3)) * amp * 0.34
    synth_r = (np.sin(p2) + 0.45 * np.sin(p3 + 0.4)) * amp * 0.34
    # Accelerating micro-pulse flutter for momentum
    rate = 4.0 + 18.0 * (u ** 2.0)
    pulse = 0.72 + 0.28 * np.sin(2.0 * math.pi * np.cumsum(rate) / SR)
    st = np.stack([noise_sweep * 0.65 * pulse + synth_l, np.roll(noise_sweep, 13) * 0.65 * pulse + synth_r], axis=1)
    if wide:
        sub = np.sin(2.0 * math.pi * np.cumsum(42.0 + 38.0 * u) / SR) * (u ** 2.6) * 0.42
        st += pan_mono(sub, 0.0)
    st = stereo_widen(st, 1.0 + 0.45 * (1.0 if wide else 0.5))
    st = butter_lp(st, 10500.0, order=2)
    return normalize_peak(fade_edges(remove_dc(st), 0.025, 0.005), -1.5)


def sfx_riser_2s(rng: np.random.Generator) -> tuple[np.ndarray, list[str], str]:
    return _build_riser(2.0, rng, wide=False), ["riser", "build", "tension", "2s"], "Tight 2.0 s rising tension sweep cutting sharply at apex for silence drops."


def sfx_riser_4s(rng: np.random.Generator) -> tuple[np.ndarray, list[str], str]:
    return _build_riser(4.0, rng, wide=True), ["riser", "build", "climax", "4s"], "Dramatic 4.0 s stereo act-climax build with sub swell and accelerating pulse."


def sfx_glitch_short(rng: np.random.Generator) -> tuple[np.ndarray, list[str], str]:
    d = 0.23
    t = t_axis(d)
    n = len(t)
    # Gated micro-stutter slices with bit-crushed FM chirps (non-piercing)
    out_l = np.zeros(n, dtype=np.float64)
    out_r = np.zeros(n, dtype=np.float64)
    slice_bounds = [0.0, 0.032, 0.056, 0.095, 0.125, 0.168, 0.205, d]
    for i in range(len(slice_bounds) - 1):
        s0 = int(round(slice_bounds[i] * SR))
        s1 = int(round(slice_bounds[i + 1] * SR))
        sl_t = t[s0:s1] - slice_bounds[i]
        mode = i % 3
        if mode == 0:
            # FM CRT chirp
            fc = 320.0 + 980.0 * rng.random()
            fm = np.sin(2.0 * math.pi * fc * sl_t + 3.2 * np.sin(2.0 * math.pi * 92.0 * sl_t))
            seg = np.round(fm * 5.0) / 5.0 * 0.65
        elif mode == 1:
            # Filtered VHS static burst
            seg = butter_bp(rng.standard_normal(len(sl_t)), 700.0, 5200.0, order=2) * 0.85
        else:
            # Low sync buzz
            seg = np.sign(np.sin(2.0 * math.pi * (110.0 + 60.0 * i) * sl_t)) * 0.32
        pan = -0.55 if i % 2 == 0 else 0.55
        st_s = pan_mono(seg, pan)
        out_l[s0:s1] = st_s[:, 0]
        out_r[s0:s1] = st_s[:, 1]
    st = butter_lp(np.stack([out_l, out_r], axis=1), 6200.0, order=2)
    return normalize_peak(fade_edges(remove_dc(st), 0.002, 0.012), -2.0), ["glitch", "crt", "vhs", "static"], "Controlled CRT/VHS digital glitch burst with stereo slice gating."


def sfx_typewriter_tick(rng: np.random.Generator) -> tuple[np.ndarray, list[str], str]:
    d = 0.11
    t = t_axis(d)
    n = len(t)
    # Mechanical key lever + platen thock + tiny metallic bar ping
    click = butter_hp(rng.standard_normal(n), 2200.0, order=2) * np.exp(-t / 0.0022) * 0.95
    platen = np.sin(2.0 * math.pi * 290.0 * t) * np.exp(-t / 0.011) * 0.62
    ping = np.sin(2.0 * math.pi * 3420.0 * t) * np.exp(-t / 0.016) * 0.24
    spring = np.sin(2.0 * math.pi * 1950.0 * t) * np.exp(-((t - 0.028) / 0.007) ** 2) * 0.18
    st = pan_mono(click + platen + ping + spring, 0.05)
    return normalize_peak(fade_edges(remove_dc(st), 0.0005, 0.008), -1.8), ["typewriter", "keystroke", "tick", "text"], "Crisp mechanical typewriter key strike and platen thock."


def sfx_data_tick(rng: np.random.Generator) -> tuple[np.ndarray, list[str], str]:
    d = 0.075
    t = t_axis(d)
    n = len(t)
    # Precision relay / HUD counter micro-tick
    tr = butter_bp(rng.standard_normal(n), 1900.0, 6800.0, order=2) * np.exp(-t / 0.0018) * 0.72
    res = (
        np.sin(2.0 * math.pi * 1680.0 * t) * np.exp(-t / 0.009) * 0.55
        + np.sin(2.0 * math.pi * 2890.0 * t) * np.exp(-t / 0.006) * 0.30
    )
    body = np.sin(2.0 * math.pi * 420.0 * t) * np.exp(-t / 0.008) * 0.25
    st = pan_mono(tr + res + body, 0.0)
    return normalize_peak(fade_edges(remove_dc(st), 0.0005, 0.006), -2.2), ["tick", "data", "counter", "click", "ui"], "Dry precision relay/counter tick for ticking stats and terminal lines."


def sfx_ui_pop(rng: np.random.Generator) -> tuple[np.ndarray, list[str], str]:
    d = 0.15
    t = t_axis(d)
    f = 340.0 + 780.0 * (1.0 - np.exp(-t / 0.022))
    bubble = np.sin(2.0 * math.pi * np.cumsum(f) / SR) * np.minimum(1.0, t / 0.003) * np.exp(-t / 0.042)
    wood = np.sin(2.0 * math.pi * 520.0 * t) * np.exp(-t / 0.011) * 0.28
    snap = butter_bp(rng.standard_normal(len(t)), 1400.0, 3800.0, order=2) * np.exp(-t / 0.003) * 0.22
    st = pan_mono(butter_lp(bubble + wood + snap, 4800.0, order=2), 0.0)
    return normalize_peak(fade_edges(remove_dc(st), 0.001, 0.012), -2.0), ["pop", "ui", "badge", "callout"], "Clean tactile editorial badge/callout pop without cartoon chirp."


def sfx_radar_ping(rng: np.random.Generator) -> tuple[np.ndarray, list[str], str]:
    d = 1.15
    t = t_axis(d)
    att = np.minimum(1.0, t / 0.004)
    tone = (
        np.sin(2.0 * math.pi * 1174.66 * t) * np.exp(-t / 0.34)
        + 0.26 * np.sin(2.0 * math.pi * 2349.32 * t) * np.exp(-t / 0.18)
        + 0.08 * np.sin(2.0 * math.pi * 3523.98 * t) * np.exp(-t / 0.09)
    ) * att
    click = butter_bp(rng.standard_normal(len(t)), 1800.0, 5000.0, order=2) * np.exp(-t / 0.003) * 0.14
    st = pan_mono(tone + click, -0.08)
    # Two clean sonar echoes
    e1 = int(0.24 * SR)
    e2 = int(0.48 * SR)
    if e1 < len(st):
        st[e1:, 1] += tone[: len(st) - e1] * 0.28
    if e2 < len(st):
        st[e2:, 0] += tone[: len(st) - e2] * 0.13
    return normalize_peak(fade_edges(remove_dc(st), 0.001, 0.09), -2.0), ["radar", "ping", "map", "lock", "sonar"], "Forensic map/coordinate lock sonar ping with subtle stereo echo decay."


def sfx_film_gate(rng: np.random.Generator) -> tuple[np.ndarray, list[str], str]:
    d = 0.29
    t = t_axis(d)
    n = len(t)
    # 16mm/35mm projector gate claw advance double-clack + leader hiss
    out = np.zeros(n, dtype=np.float64)
    for hit_t, gain, f0 in [(0.012, 0.95, 620.0), (0.068, 0.72, 480.0), (0.145, 0.38, 540.0)]:
        env = np.exp(-((t - hit_t) / 0.0065) ** 2)
        out += (
            np.sin(2.0 * math.pi * f0 * t) * env * 0.55
            + butter_bp(rng.standard_normal(n), 1100.0, 5800.0, order=2) * env * 0.85
            + np.sin(2.0 * math.pi * 195.0 * t) * np.exp(-((t - hit_t) / 0.016) ** 2) * 0.40
        ) * gain
    hiss = butter_bp(pink_noise(n, rng), 450.0, 4600.0, order=2) * np.sin(math.pi * t / d) ** 1.1 * 0.16
    st = pan_mono(out + hiss, 0.0)
    return normalize_peak(fade_edges(remove_dc(st), 0.002, 0.02), -1.5), ["film", "gate", "projector", "archival"], "Archival 16mm/35mm film gate advance clack with subtle leader hiss."


SFX_BUILDERS = {
    "whoosh_fast": sfx_whoosh_fast,
    "whoosh_soft": sfx_whoosh_soft,
    "whip_pan": sfx_whip_pan,
    "paper_flip": sfx_paper_flip,
    "paper_slide": sfx_paper_slide,
    "marker_wipe": sfx_marker_wipe,
    "camera_shutter": sfx_camera_shutter,
    "stamp_slam": sfx_stamp_slam,
    "sub_drop": sfx_sub_drop,
    "impact_boom": sfx_impact_boom,
    "riser_2s": sfx_riser_2s,
    "riser_4s": sfx_riser_4s,
    "glitch_short": sfx_glitch_short,
    "typewriter_tick": sfx_typewriter_tick,
    "data_tick": sfx_data_tick,
    "ui_pop": sfx_ui_pop,
    "radar_ping": sfx_radar_ping,
    "film_gate": sfx_film_gate,
}


# ---------------------------------------------------------------------------
# Verification & Metadata Helpers
# ---------------------------------------------------------------------------

def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def probe_wav(path: Path) -> dict[str, Any]:
    cmd = [
        FFPROBE, "-v", "error",
        "-select_streams", "a:0",
        "-show_entries", "stream=codec_name,sample_rate,channels,bits_per_raw_sample,duration,nb_samples",
        "-show_entries", "format=size,duration",
        "-of", "json",
        str(path),
    ]
    res = subprocess.run(cmd, capture_output=True, text=True, check=True)
    data = json.loads(res.stdout)
    stream = (data.get("streams") or [{}])[0]
    fmt = data.get("format") or {}

    # Measure exact digital peak & RMS + ebur128 integrated loudness
    audio, sr = sf.read(str(path), always_2d=True, dtype="float64")
    peak_lin = float(np.max(np.abs(audio)))
    rms_lin = float(np.sqrt(np.mean(audio ** 2)))
    non_silent = bool(peak_lin > 0.01 and rms_lin > 0.0008)

    # Edge continuity check (for BGM loops)
    edge_diff = float(np.max(np.abs(audio[0] - audio[-1]))) if len(audio) > 1 else 0.0

    # Quick integrated LUFS for files >= 0.4s
    lufs = None
    dur_val = float(stream.get("duration") or fmt.get("duration") or (len(audio) / sr))
    if dur_val >= 0.4:
        eb = subprocess.run(
            [FFMPEG, "-hide_banner", "-nostats", "-i", str(path), "-af", "ebur128=peak=true", "-f", "null", "-"],
            capture_output=True,
            text=True,
        )
        m = re.search(r"Integrated loudness:\s*\n\s*I:\s*([-\d.]+)\s*LUFS", eb.stderr)
        if m:
            lufs = float(m.group(1))

    return {
        "codec": stream.get("codec_name"),
        "sample_rate": int(stream.get("sample_rate", sr)),
        "channels": int(stream.get("channels", audio.shape[1])),
        "bit_depth": int(stream.get("bits_per_raw_sample") or 24),
        "duration_s": round(dur_val, 4),
        "size_bytes": int(fmt.get("size", path.stat().st_size)),
        "peak_dbfs": round(lin_to_db(peak_lin), 2),
        "rms_dbfs": round(lin_to_db(rms_lin), 2),
        "lufs": lufs,
        "loop_edge_diff": round(edge_diff, 5),
        "non_silent": non_silent,
        "sha256": sha256_file(path),
    }


def write_pcm24(path: Path, data: np.ndarray) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    clipped = np.clip(data, -0.99999, 0.99999)
    sf.write(str(path), clipped, SR, subtype="PCM_24")


def fetch_cc0_assets(out_dir: Path) -> list[dict[str, Any]]:
    """Download & convert verified PD/CC0 Wikimedia Commons audio clips to 48 kHz stereo PCM-24."""
    sfx_dir = out_dir / "sfx"
    sfx_dir.mkdir(parents=True, exist_ok=True)
    results = []
    headers = {"User-Agent": "SignalMonographAudioBuilder/2.0 (open-source video tooling)"}

    for item in CC0_SOURCES:
        dst = sfx_dir / item["filename"]
        try:
            req = urllib.request.Request(item["url"], headers=headers)
            with tempfile.NamedTemporaryFile(suffix=".ogg", delete=False) as tf:
                tmp_ogg = Path(tf.name)
            try:
                with urllib.request.urlopen(req, timeout=20) as resp:
                    if resp.status != 200:
                        raise RuntimeError(f"HTTP {resp.status}")
                    raw_bytes = resp.read()
                tmp_ogg.write_bytes(raw_bytes)
                raw_sha256 = hashlib.sha256(raw_bytes).hexdigest()

                # Convert to 48 kHz stereo PCM-24 with optional trim + tiny fade
                cmd = [FFMPEG, "-y", "-hide_banner", "-loglevel", "error", "-i", str(tmp_ogg)]
                af_parts = ["aresample=48000", "aformat=channel_layouts=stereo"]
                if item.get("trim_start"):
                    cmd += ["-ss", str(item["trim_start"])]
                if item.get("trim_duration"):
                    cmd += ["-t", str(item["trim_duration"])]
                    af_parts.append(f"afade=t=out:st={max(0.0, item['trim_duration'] - 0.06):.3f}:d=0.06")
                af_parts.append("afade=t=in:st=0:d=0.004")
                cmd += ["-af", ",".join(af_parts), "-c:a", "pcm_s24le", str(dst)]
                subprocess.run(cmd, check=True)

                # Normalize peak cleanly without altering natural recording tone
                audio, sr = sf.read(str(dst), always_2d=True, dtype="float64")
                assert sr == SR
                # Trim leading/trailing near-silence (< -48 dBFS) softly so placement stays tight
                mono_env = np.max(np.abs(audio), axis=1)
                active = np.where(mono_env > db_to_lin(-46.0))[0]
                if len(active) > 0:
                    s0 = max(0, int(active[0]) - int(0.004 * SR))
                    s1 = min(len(audio), int(active[-1]) + int(0.04 * SR))
                    audio = audio[s0:s1]
                audio = normalize_peak(fade_edges(remove_dc(audio), 0.002, 0.025), item["target_peak_db"])
                write_pcm24(dst, audio)

                results.append({
                    "id": dst.stem,
                    "path": f"sfx/{dst.name}",
                    "provenance": "cc0_wikimedia_real_recording",
                    "source_title": item["title"],
                    "source_url": item["url"],
                    "page_url": item["page_url"],
                    "source_sha256": raw_sha256,
                    "author": item["author"],
                    "license": item["license"],
                    "description": item["description"],
                    "tags": item["tags"],
                })
                print(f"[cc0] Fetched & mastered {dst.name}")
            finally:
                if tmp_ogg.exists():
                    tmp_ogg.unlink()
        except Exception as exc:
            print(f"[cc0] WARN: Could not fetch {item['title']} ({exc}); skipping.", file=sys.stderr)
    return results


# ---------------------------------------------------------------------------
# Build Pack & Write manifest.json
# ---------------------------------------------------------------------------

def build_pack(out_dir: Path, seed: int, fetch_cc0: bool, verify: bool) -> dict[str, Any]:
    bgm_dir = out_dir / "bgm"
    sfx_dir = out_dir / "sfx"
    bgm_dir.mkdir(parents=True, exist_ok=True)
    sfx_dir.mkdir(parents=True, exist_ok=True)

    bgm_entries = []
    bgm_jobs = [
        ("parchment_pulse_117bpm", build_bgm_parchment, seed + 101),
        ("dispatch_tension_124bpm", build_bgm_dispatch, seed + 202),
        ("dossier_noir_92bpm", build_bgm_dossier, seed + 303),
    ]
    for name, fn, job_seed in bgm_jobs:
        audio, meta = fn(np.random.default_rng(job_seed))
        dst = bgm_dir / f"{name}.wav"
        write_pcm24(dst, audio)
        entry = {
            "id": name,
            "path": f"bgm/{dst.name}",
            "provenance": "synthesized_procedural",
            "license": "CC0-1.0 / Self-generated via build_audio_assets.py",
            "seed": job_seed,
            **meta,
        }
        bgm_entries.append(entry)
        print(f"[bgm] Built {dst.name} ({len(audio)/SR:.2f}s, {meta['bpm']} BPM)")

    sfx_entries = []
    for idx, (name, fn) in enumerate(SFX_BUILDERS.items()):
        job_seed = seed + 1000 + idx * 37
        audio, tags, desc = fn(np.random.default_rng(job_seed))
        dst = sfx_dir / f"{name}.wav"
        write_pcm24(dst, audio)
        sfx_entries.append({
            "id": name,
            "path": f"sfx/{dst.name}",
            "provenance": "synthesized_procedural",
            "license": "CC0-1.0 / Self-generated via build_audio_assets.py",
            "seed": job_seed,
            "tags": tags,
            "description": desc,
        })
        print(f"[sfx] Built {dst.name} ({len(audio)/SR:.3f}s)")

    if fetch_cc0:
        sfx_entries.extend(fetch_cc0_assets(out_dir))
    else:
        existing_manifest_path = out_dir / "manifest.json"
        existing_cc0_by_path: dict[str, dict[str, Any]] = {}
        if existing_manifest_path.exists():
            try:
                old_manifest = json.loads(existing_manifest_path.read_text(encoding="utf-8"))
                for old_entry in old_manifest.get("sfx", []):
                    if old_entry.get("provenance") != "synthesized_procedural":
                        rel = old_entry.get("path", "")
                        if rel and (out_dir / rel).exists():
                            preserved = dict(old_entry)
                            preserved.pop("stats", None)
                            existing_cc0_by_path[rel] = preserved
            except Exception as exc:
                print(f"[manifest] WARN: Could not read prior manifest.json ({exc})", file=sys.stderr)

        # Preserve any already-downloaded known CC0/PD files on disk even if prior manifest dropped them
        for item in CC0_SOURCES:
            rel = f"sfx/{item['filename']}"
            fp = out_dir / rel
            if rel in existing_cc0_by_path:
                sfx_entries.append(existing_cc0_by_path.pop(rel))
                print(f"[cc0] Preserved existing {item['filename']}")
            elif fp.exists():
                sfx_entries.append({
                    "id": fp.stem,
                    "path": rel,
                    "provenance": "cc0_wikimedia_real_recording",
                    "source_title": item["title"],
                    "source_url": item["url"],
                    "page_url": item["page_url"],
                    "source_sha256": None,
                    "author": item["author"],
                    "license": item["license"],
                    "description": item["description"],
                    "tags": item["tags"],
                })
                print(f"[cc0] Retained on-disk {item['filename']} (metadata restored; source_sha256 unknown offline)")

        for rel, preserved in existing_cc0_by_path.items():
            sfx_entries.append(preserved)
            print(f"[cc0] Preserved existing {rel}")

    # Verify with ffprobe + soundfile + ebur128
    all_ok = True
    if verify:
        for group_name, entries in [("bgm", bgm_entries), ("sfx", sfx_entries)]:
            for entry in entries:
                fp = out_dir / entry["path"]
                stats = probe_wav(fp)
                entry["stats"] = stats
                ok = (
                    stats["sample_rate"] == SR
                    and stats["channels"] == 2
                    and stats["codec"] == "pcm_s24le"
                    and stats["non_silent"]
                )
                if not ok:
                    all_ok = False
                    print(f"[verify] FAIL {entry['path']}: {stats}", file=sys.stderr)
                else:
                    extra = f" lufs={stats['lufs']}" if stats["lufs"] is not None else ""
                    print(f"[verify] OK {entry['path']} ({stats['duration_s']:.3f}s peak={stats['peak_dbfs']}dBFS rms={stats['rms_dbfs']}dBFS{extra})")

    manifest = {
        "schema_version": "2.0.0",
        "generated_at": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "generator_script": str(Path(__file__).resolve()),
        "deterministic_seed": seed,
        "format": {
            "sample_rate": SR,
            "channels": 2,
            "codec": "pcm_s24le",
            "container": "wav",
        },
        "mastering_targets": {
            "integrated_lufs": -14.0,
            "true_peak_ceiling_post_aac_dbtp": -1.0,
            "loudnorm_pass2_tp_dbtp": -1.5,
            "lra_target_lu": 7.0,
            "bgm_under_vo_db": [-22.0, -18.0],
        },
        "counts": {
            "bgm": len(bgm_entries),
            "sfx_synthesized": sum(1 for e in sfx_entries if e["provenance"] == "synthesized_procedural"),
            "sfx_real_cc0_pd": sum(1 for e in sfx_entries if e["provenance"] != "synthesized_procedural"),
            "total": len(bgm_entries) + len(sfx_entries),
        },
        "verified": all_ok if verify else None,
        "bgm": bgm_entries,
        "sfx": sfx_entries,
    }
    manifest_path = out_dir / "manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(f"[manifest] Wrote {manifest_path} ({manifest['counts']['total']} assets, verified={manifest['verified']})")
    if verify and not all_ok:
        sys.exit(1)
    return manifest


# ---------------------------------------------------------------------------
# 2-Pass FFmpeg loudnorm + Editorial Timeline Mixer (`--mix`)
# ---------------------------------------------------------------------------

def load_audio_48k_stereo(path: Path) -> np.ndarray:
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tf:
        tmp = Path(tf.name)
    try:
        subprocess.run(
            [FFMPEG, "-y", "-hide_banner", "-loglevel", "error", "-i", str(path), "-ar", str(SR), "-ac", "2", "-c:a", "pcm_s24le", str(tmp)],
            check=True,
        )
        data, sr = sf.read(str(tmp), always_2d=True, dtype="float64")
        assert sr == SR
        return data
    finally:
        if tmp.exists():
            tmp.unlink()


def compute_duck_envelope(voice: np.ndarray, total_n: int, duck_db: float = -6.0) -> np.ndarray:
    """Smooth sidechain ducking envelope driven by narrator voice activity."""
    env = np.ones(total_n, dtype=np.float64)
    if voice is None or len(voice) == 0:
        return env
    vlen = min(len(voice), total_n)
    mono = np.max(np.abs(voice[:vlen]), axis=1)
    win = max(1, int(0.09 * SR))
    level = np.convolve(mono, np.ones(win) / win, mode="same")
    active = (level > 0.012).astype(np.float64)
    # Faster attack (40ms) than release (260ms) via simple one-pole follower
    att = math.exp(-1.0 / (0.04 * SR))
    rel = math.exp(-1.0 / (0.26 * SR))
    sm = np.zeros(vlen, dtype=np.float64)
    val = 0.0
    for i in range(vlen):
        c = active[i]
        val = (att * val + (1.0 - att) * c) if c > val else (rel * val + (1.0 - rel) * c)
        sm[i] = val
    duck_lin = db_to_lin(duck_db)
    env[:vlen] = 1.0 - sm * (1.0 - duck_lin)
    return env


def run_loudnorm_2pass(in_wav: Path, out_wav: Path, target_i: float = -14.0, target_tp: float = -1.5, target_lra: float = 7.0) -> dict[str, Any]:
    """Run strict 2-pass linear FFmpeg loudnorm (zero pumping, post-AAC-safe TP)."""
    p1 = subprocess.run(
        [
            FFMPEG, "-hide_banner", "-i", str(in_wav),
            "-af", f"loudnorm=I={target_i}:TP={target_tp}:LRA={target_lra}:print_format=json",
            "-f", "null", "-",
        ],
        capture_output=True,
        text=True,
        check=True,
    )
    json_match = re.search(r"\{\s*\"input_i\".*?\}", p1.stderr, re.DOTALL)
    if not json_match:
        raise RuntimeError(f"Could not parse loudnorm Pass 1 JSON:\n{p1.stderr[-600:]}")
    m = json.loads(json_match.group(0))

    af = (
        f"loudnorm=I={target_i}:TP={target_tp}:LRA={target_lra}"
        f":measured_I={m['input_i']}:measured_TP={m['input_tp']}"
        f":measured_LRA={m['input_lra']}:measured_thresh={m['input_thresh']}"
        f":offset={m['target_offset']}:linear=true:print_format=summary,"
        f"aresample={SR}"
    )
    out_wav.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(
        [FFMPEG, "-y", "-hide_banner", "-i", str(in_wav), "-af", af, "-ar", str(SR), "-ac", "2", "-c:a", "pcm_s24le", str(out_wav)],
        capture_output=True,
        text=True,
        check=True,
    )
    stats = probe_wav(out_wav)
    return {"pass1": m, "output_stats": stats}


def resolve_asset_path(spec: str, subdir: str, asset_dir: Path) -> Path:
    p = Path(spec)
    if p.exists():
        return p
    cand = asset_dir / subdir / (spec if spec.endswith(".wav") else f"{spec}.wav")
    if cand.exists():
        return cand
    raise FileNotFoundError(f"Could not find {subdir} asset {spec!r} (checked {p} and {cand})")


def run_mix(args: argparse.Namespace) -> None:
    asset_dir = Path(args.out_dir)
    duration = float(args.duration or 0.0)
    voice_arr = None
    if args.voice:
        voice_arr = load_audio_48k_stereo(Path(args.voice))
        voice_end = float(args.voice_offset) + (len(voice_arr) / SR) + 0.6
        duration = max(duration, voice_end)
    if duration <= 0.0:
        raise ValueError("Provide --duration > 0 or --voice.")

    total_n = int(round(duration * SR))
    master = np.zeros((total_n, 2), dtype=np.float64)

    shifted_voice = None
    if voice_arr is not None:
        shifted_voice = np.zeros((total_n, 2), dtype=np.float64)
        vs = max(0, int(round(args.voice_offset * SR)))
        vn = min(len(voice_arr), total_n - vs)
        if vn > 0:
            shifted_voice[vs : vs + vn] = voice_arr[:vn]
        master += shifted_voice

    # Seamless BGM loop + optional dramatic silence windows + VO sidechain ducking
    if args.bgm and args.bgm.lower() != "none":
        bgm_path = resolve_asset_path(args.bgm, "bgm", asset_dir)
        bgm_loop = load_audio_48k_stereo(bgm_path)
        reps = math.ceil(total_n / len(bgm_loop))
        bgm = np.tile(bgm_loop, (reps, 1))[:total_n] * db_to_lin(args.bgm_gain_db)
        # Gentle head/tail fade (0.15s in, 0.8s out)
        bgm = fade_edges(bgm, 0.12, min(0.8, duration * 0.12))
        if shifted_voice is not None:
            bgm *= compute_duck_envelope(shifted_voice, total_n, duck_db=args.duck_db)[:, None]
        if args.silence_windows:
            windows = json.loads(args.silence_windows)
            for start_s, end_s in windows:
                s0 = max(0, int(round(float(start_s) * SR)))
                s1 = min(total_n, int(round(float(end_s) * SR)))
                if s1 > s0:
                    f = min(int(0.03 * SR), (s1 - s0) // 2)
                    gate = np.zeros(s1 - s0, dtype=np.float64)
                    if f > 0:
                        bgm[max(0, s0 - f) : s0] *= np.linspace(1.0, 0.0, s0 - max(0, s0 - f))[:, None]
                        bgm[s1 : min(total_n, s1 + f)] *= np.linspace(0.0, 1.0, min(total_n, s1 + f) - s1)[:, None]
                    bgm[s0:s1] *= gate[:, None]
        master += bgm

    # Frame-accurate stereo SFX/Foley placement
    placed_sfx = 0
    if args.events:
        ev_src = Path(args.events)
        raw_ev = json.loads(ev_src.read_text(encoding="utf-8")) if ev_src.exists() else json.loads(args.events)
        events = raw_ev.get("events", raw_ev) if isinstance(raw_ev, dict) else raw_ev
        sfx_cache: dict[str, np.ndarray] = {}
        for ev in events:
            t_s = float(ev.get("t", 0.0))
            sfx_spec = ev.get("sfx") or ev.get("name") or ev.get("type")
            if not sfx_spec:
                continue
            if sfx_spec not in sfx_cache:
                sfx_cache[sfx_spec] = load_audio_48k_stereo(resolve_asset_path(sfx_spec, "sfx", asset_dir))
            clip = sfx_cache[sfx_spec].copy()
            gain_lin = db_to_lin(float(ev["gain_db"])) if "gain_db" in ev else float(ev.get("gain", 0.5))
            pan = float(ev.get("pan", 0.0))
            if abs(pan) > 1e-4:
                mono = 0.5 * (clip[:, 0] + clip[:, 1])
                clip = pan_mono(mono, pan)
            clip *= gain_lin
            st = max(0, int(round(t_s * SR)))
            cn = min(len(clip), total_n - st)
            if cn > 0:
                master[st : st + cn] += clip[:cn]
                placed_sfx += 1

    # Soft headroom guard before loudnorm
    peak = float(np.max(np.abs(master)))
    if peak > 0.96:
        master *= 0.92 / peak

    out_wav = Path(args.out)
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tf:
        raw_wav = Path(tf.name)
    try:
        write_pcm24(raw_wav, master)
        ln = run_loudnorm_2pass(raw_wav, out_wav, target_i=args.target_lufs, target_tp=args.target_tp, target_lra=7.0)
    finally:
        if raw_wav.exists():
            raw_wav.unlink()

    report = {
        "ok": True,
        "out": str(out_wav),
        "duration_s": round(duration, 3),
        "bgm": args.bgm,
        "has_voice": voice_arr is not None,
        "sfx_placed": placed_sfx,
        "target_lufs": args.target_lufs,
        "target_tp": args.target_tp,
        "output_stats": ln["output_stats"],
    }
    print(json.dumps(report, indent=2))


def verify_manifest_readonly(out_dir: Path) -> dict[str, Any]:
    """Read-only verification of manifest.json and all referenced WAVs on disk."""
    manifest_path = out_dir / "manifest.json"
    if not manifest_path.exists():
        raise FileNotFoundError(f"manifest.json not found at {manifest_path}")
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    all_ok = True
    checked = 0
    seen_paths: set[str] = set()
    for group_name in ("bgm", "sfx"):
        for entry in manifest.get(group_name, []):
            rel = entry["path"]
            seen_paths.add(rel)
            fp = out_dir / rel
            if not fp.exists():
                print(f"[verify-only] MISSING {rel}", file=sys.stderr)
                all_ok = False
                continue
            stats = probe_wav(fp)
            expected_sha = (entry.get("stats") or {}).get("sha256")
            sha_ok = (expected_sha is None) or (stats["sha256"] == expected_sha)
            ok = (
                stats["sample_rate"] == SR
                and stats["channels"] == 2
                and stats["codec"] == "pcm_s24le"
                and stats["non_silent"]
                and sha_ok
            )
            checked += 1
            if not ok:
                all_ok = False
                print(f"[verify-only] FAIL {rel}: sha_ok={sha_ok} {stats}", file=sys.stderr)
            else:
                extra = f" lufs={stats['lufs']}" if stats["lufs"] is not None else ""
                print(f"[verify-only] OK {rel} ({stats['duration_s']:.3f}s peak={stats['peak_dbfs']}dBFS rms={stats['rms_dbfs']}dBFS{extra})")
    unindexed = []
    for sub in ("bgm", "sfx"):
        sub_dir = out_dir / sub
        if sub_dir.exists():
            for wav in sorted(sub_dir.glob("*.wav")):
                rel = f"{sub}/{wav.name}"
                if rel not in seen_paths:
                    unindexed.append(rel)
    if unindexed:
        all_ok = False
        print(f"[verify-only] UNINDEXED WAVs on disk: {unindexed}", file=sys.stderr)
    summary = {
        "ok": all_ok,
        "checked": checked,
        "counts": manifest.get("counts"),
        "unindexed": unindexed,
    }
    print(json.dumps(summary))
    if not all_ok:
        sys.exit(1)
    return summary


def parse_args() -> argparse.Namespace:
    p = argparse.ArgumentParser(description="Signal Monograph reproducible audio asset builder & 2-pass loudnorm mixer.")
    p.add_argument("--out-dir", default=str(DEFAULT_OUT_DIR), help="Audio library directory (default: ~/.local/share/signal-monograph/audio)")
    p.add_argument("--seed", type=int, default=DEFAULT_SEED, help="Deterministic RNG seed")
    p.add_argument("--fetch-cc0", action="store_true", help="Also fetch verified PD/CC0 Wikimedia Commons shutter recordings")
    p.add_argument("--verify", action="store_true", help="Verify all WAVs via ffprobe + ebur128 + silence check and record stats in manifest.json")
    p.add_argument("--verify-only", action="store_true", help="Read-only verification of manifest.json and on-disk WAVs (never rebuilds or modifies files)")
    p.add_argument("--mix", action="store_true", help="Run editorial mix & 2-pass loudnorm mastering mode")
    # Mix mode args
    p.add_argument("--bgm", default="parchment_pulse_117bpm", help="BGM bed name or path (or 'none')")
    p.add_argument("--bgm-gain-db", type=float, default=-19.0, help="Base BGM gain in dB (default: -19.0)")
    p.add_argument("--duck-db", type=float, default=-6.0, help="Extra sidechain duck during speech in dB (default: -6.0)")
    p.add_argument("--voice", default=None, help="Optional narrator VO WAV/MP3 path")
    p.add_argument("--voice-offset", type=float, default=0.0, help="VO start offset in seconds")
    p.add_argument("--events", default=None, help="JSON file or inline array of [{t, sfx, gain_db|gain, pan}]")
    p.add_argument("--silence-windows", default=None, help="JSON array of [[start_s, end_s], ...] BGM drop-out windows")
    p.add_argument("--duration", type=float, default=None, help="Target mix duration in seconds")
    p.add_argument("--target-lufs", type=float, default=-14.0, help="Target integrated loudness (LUFS)")
    p.add_argument("--target-tp", type=float, default=-1.5, help="Pass 2 true-peak ceiling (dBTP; -1.5 leaves AAC headroom <= -1.0)")
    p.add_argument("--out", default=None, help="Output mastered WAV path for --mix")
    return p.parse_args()


def main() -> None:
    args = parse_args()
    if args.mix:
        if not args.out:
            sys.exit("--mix requires --out <output.wav>")
        run_mix(args)
    elif args.verify_only:
        verify_manifest_readonly(Path(args.out_dir))
    else:
        build_pack(Path(args.out_dir), seed=args.seed, fetch_cc0=args.fetch_cc0, verify=args.verify)


if __name__ == "__main__":
    main()
__SM_EOF_11_8E4D33C1D4__

write_if_changed "$USER_HOME/lemo-my-styles/README.md" "0644" <<'__SM_EOF_12_C2BFB66B41__'
# My Lemo-Opuscar Styles

Custom styles saved outside `~/lemo-opuscar/` so library updates never overwrite them.

| English | 中文 | Slug | Based on | Description | Folder |
|---|---|---|---|---|---|
| Signal Monograph | 信号专论 | [`signal-monograph`](signal-monograph/STYLE.md) | `halftone-dossier` | Warm editorial parchment & matte obsidian dual-polarity style with `#DF702A` signal-amber accent, vector typography, tactile print depth, and `-14 LUFS` hook-led pacing. | `~/lemo-my-styles/signal-monograph` |
__SM_EOF_12_C2BFB66B41__

write_if_changed "$USER_HOME/lemo-my-styles/signal-monograph/style.json" "0644" <<'__SM_EOF_13_E036C877E4__'
{
  "slug": "signal-monograph",
  "version": "2.0.0",
  "en": "Signal Monograph",
  "cn": "信号专论",
  "based_on": "halftone-dossier",
  "borrows": [
    "swiss-motion",
    "visual-investigation"
  ],
  "library_version": "439b98a",
  "created": "2026-12-30",
  "updated": "2026-12-30",
  "pillars": [
    "real-stock-media-first",
    "nano-banana-zero-text-plates",
    "mandatory-bgm-and-layered-sfx",
    "high-energy-motion-graphics"
  ],
  "media_script": "/home/antigravity/.agents/skills/signal-monograph/scripts/fetch_stock.py",
  "audio_script": "/home/antigravity/.agents/skills/signal-monograph/scripts/build_audio_assets.py",
  "audio_assets": "/home/antigravity/.local/share/signal-monograph/audio",
  "line": "Hybrid real-stock + zero-text Nano Banana plates + layered BGM/SFX + high-energy motion graphics on warm parchment and matte obsidian with one signal-amber accent, vector typography, and -14 LUFS hook-led pacing.",
  "line_cn": "真实免费素材与无文字 Nano Banana 画面混合、强制分层 BGM/SFX、高能动态图形，搭配暖调羊皮纸与哑光黑曜石双极画面、单一信号琥珀强调色、矢量排版与 -14 LUFS 钩子节奏。"
}
__SM_EOF_13_E036C877E4__

write_if_changed "$USER_HOME/lemo-my-styles/signal-monograph/STYLE.md" "0644" <<'__SM_EOF_14_0BEB186810__'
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
__SM_EOF_14_0BEB186810__

write_if_changed "$USER_HOME/lemo-my-styles/signal-monograph/CHANGES.md" "0644" <<'__SM_EOF_15_265EFD0E6C__'
# Signal Monograph — Version History & Changes vs Technique Base (`halftone-dossier`)

## v2.0.0 (2026-12-30) — Hybrid Real Stock + Nano Banana + BGM/SFX + High-Energy Motion Graphics

| Area | v1.0.0 | v2.0.0 | Why |
|---|---|---|---|
| **Media Sourcing** | Pure-code vector visuals only | **Real free-internet stock video/images first** via `scripts/fetch_stock.py` (Wikimedia Commons, Internet Archive, NASA, CC0; optional Pexels/Pixabay/Unsplash) + `CREDITS.json` provenance + editorial grading (`prep-video`) | Ground explainers and documentaries in real tactile photography & archival B-roll instead of sterile synthetic shapes |
| **Bespoke Visuals** | None / discouraged raster generation | **Nano Banana (`generate_image`) on demand** for missing beats or custom art direction, strictly **ZERO-BAKED-TEXT**, animated via `fetch_stock.py animate-still` / 2.5D parallax / blur racks / strobe plates | Fills impossible shots cleanly while preserving 100% vector text fidelity and cinematic B-roll motion |
| **BGM & Foley/SFX** | Minimal single demo pulse | **Mandatory sub-mode-matched BGM bed** (`~/.local/share/signal-monograph/audio/bgm/`, sidechain-ducked `-18` to `-22 dB`) + **synced Foley/SFX pack** (`~/.local/share/signal-monograph/audio/sfx/`) built reproducibly via `scripts/build_audio_assets.py` | Eliminates flat VO-only output; gives every cut, wipe, slam, strobe, whoosh, riser, and reveal tactile studio punch |
| **Motion Graphics Bar** | `1.5–3.0 s` beats; basic pans & wipes | **High-energy layered choreography:** continuous camera pushes/whip-pans, Z-depth blur racks, kinetic word slams, center-lock match cuts, `0.25–0.45 s` strobe bursts, stamp slams w/ shake, halftone dot wipes, CRT/glitch slices, motion-tracked callout boxes & 3D/2.5D parallax (`1.2–2.5 s` beats, zero static slides `>3.0 s`) | Raises craft bar to broadcast-grade editorial motion graphics while preserving `parchment` breathing room |
| **WCAG Contrast Rounding** | `#B85200`/`#1B1A1D` cited against `#E8E0D2` (`3.77:1` / `13.22:1`); no dark muted ban | Corrected `#E7DECF` figures: `#B85200` = **`3.71:1`** AA Large, `#1B1A1D` = **`12.99:1`** AAA; dark-surface muted footers/captions locked to **`#8E8C93`** (`4.95:1` AA) instead of `#6B6A72` (`3.08:1` fail) | Eliminates subtle contrast audit discrepancies across cream & dark surfaces |
| **QA Checklist** | Technical stream/loudness/typography gates | Added mandatory `CREDITS` provenance check, zero-baked-AI-text plate check, active BGM + synced SFX check, and no-static-slide (`>3 s`) motion cadence gate | Ensures every v2 delivery genuinely meets all 4 pillars |

## v1.0.0 — Changes vs Technique Base (`halftone-dossier`)

| Section | Base (`halftone-dossier`) | `signal-monograph` (carried forward into v2) | Why |
|---|---|---|---|
| §1 Essence | Always retro cream comic/case-file paper covered in Ben-Day halftones and thick-outlined characters | Dual-polarity editorial parchment (`#E7DECF`) ↔ matte obsidian (`#1E1F24`/`#08080C`) with clean minimalist negative space, halftone used sparingly as an archival accent | Reflects all 30 unique reference clips across 12 creators without forcing comic-book cartooning onto tech/cinema stories |
| §2 Materials | Mandatory full-frame rotated halftone dots + line-boil characters + bureaucratic height charts | Subtle drafting grid (`4–8%`), gobo window-blind shadows, soft-shadowed floating cards w/ Z-depth blur, B&W cutouts on `#DF702A` disc, dashed orthogonal connectors | Matches `saasflash`, `metromedia.house`, `earn.edits`, `mosycreate`, and `speedy_devv` empirical surface grammar |
| §3 Colour | Cream paper + dark ink + 4–5 flat spot inks | Strict **single-accent discipline** (`#DF702A` flagship, mode overrides `#EEE22A`, `#D80808`, `#077CD0`, `#288122`) + explicit WCAG `#1B1A1D`-on-`#DF702A` rule (`5.35:1` vs `2.43:1` direct) | Corpus enforces 1-accent restraint (`sat 0.04–0.20` editorial) and prevents unreadable small orange text on cream |
| §4 Type | Black serif + rounded display + telop pill bar | 10-family open-source Google Font stack (`Inter`, `Plus Jakarta Sans`, `Barlow Condensed`, `Oswald`, `Instrument Serif`, `Playfair Display`, `JetBrains Mono`, `Caveat`, `UnifrakturMaguntia`, `Silkscreen`) + 3 mode-matched caption styles | Verified installed in `~/.local/share/fonts/signal-monograph/`; eliminates karaoke boxes & matches corpus lettering |
| §5 Motion | Overshoot back-ease (`0.3–0.45 s`), 10 fps line boil, dot wipes | Snappy ease-out `cubic-bezier(0.22, 1, 0.36, 1)` + Swiss snap `cubic-bezier(0.7, 0, 0.2, 1)`; 4 sub-mode pacing regimes (`parchment` continuous canvas, `dispatch` wave bursts, `dossier` cuts, `diorama` 3D world) | Matches measured `cuts_per_min` vs `motion_spikes_per_min` dual-engine pacing discovery |
| §6 Camera | Flat 2D frontal poster group | Adds continuous canvas connector pans, blur-to-focus headline racks, center-lock match cuts, and nested-frame pull-outs | Directly distilled from `saasflash`, `metromedia.house`, and `vadimvisuals` camera choreography |
| §7 Sound | Synth pop-print toolkit, optional voice | Mandatory **`-14.0 LUFS` / `≤ -1.0 dBTP` / `48 kHz`** 2-pass FFmpeg `loudnorm`, `93–99%` speech density (`dispatch` silence option), `110–125 BPM` pulse, tactile paper/marker/stamp/tick Foley | Corpus clusters at `-14.25 LUFS` median while fixing source clipping (up to `+2.3 dBTP`) |
| §8 Native Moves | Accusation frame, mugshot, height chart, redaction | Highlighter receipt, `#DF702A` signal disc anchor, ghost watermark stage, center-lock wave montage, stair-step lockup, Figma selection-box caption, 4-point sparkle closer | Captures unmistakable motifs observed across all 30 unique reference clips |
| §9 Pitfalls | Font preload, clip-path IDs, dot size, boil on text | Adds `#DF702A`-on-cream WCAG `2.43:1` ban, post-AAC true-peak check, zero AI-baked text, and explicit exclusion of laptop bezels / AE promo outros / baked letterbox bars | Prevents defects caught directly during M2 visual inspection and M1 audio probing |
| §10 Engine | `halftone-dossier/demo/index.html` | Pairs `~/lemo-my-styles/signal-monograph/demo/` with `halftone-dossier`, `swiss-motion`, `visual-investigation`, `~/.cache/doorlessai/explainer-video/`, `fetch_stock.py`, and `build_audio_assets.py` | Supports Lemo-Opuscar, Explainer-Video, and FFmpeg hybrid pipelines |
| §11 Variation | Case-file exhibit space | Adds 4 named sub-modes (`parchment`, `dispatch`, `dossier`, `diorama`) + native `16:9` / `9:16` / `4:3` / `2:1` aspect selection | Covers full range of user requests (Shorts, Reels, YouTube documentaries, product launches) |
__SM_EOF_15_265EFD0E6C__

write_if_changed "$USER_HOME/lemo-my-styles/signal-monograph/DEMO.md" "0644" <<'__SM_EOF_16_FDCB91B5AA__'
# Signal Monograph — Demo Film Notes

One example among many. Don't reuse its story, arc, shots, props or timings.

## Overview

- **Output artifacts:** `test.mp4` (`1920×1080`, `30 fps`, H.264 `yuv420p`, `8.60 s`, `258` frames, 48 kHz stereo AAC `256 kbps`) and `test.jpg` (poster frame captured at `t = 3.15 s`).
- **Lemo-Opuscar compatibility:** Built with `demo/build.sh` following `~/lemo-opuscar/MY-STYLES.md` §5 (`LIB=${LIB:-$HOME/lemo-opuscar}`, `OUT=${OUT:-$STYLE_DIR/test.mp4}`, clean `demo/` source directory with no temporary build residue).
- **Audio mastering:** 2-pass FFmpeg `loudnorm` targeting `-14.0 LUFS` / `-1.5 dBTP` pre-AAC (`-14.1 LUFS` integrated / `-1.5 dBFS` true peak verified post-AAC via `ebur128=peak=true`).

## Story & Voiceover Script

Two-beat editorial proof demonstrating dual-polarity contrast (`parchment` ↔ `obsidian`), single-accent discipline (`#DF702A`), WCAG-safe dark-ink-on-accent highlighting, vector-only Google Fonts, and mastered audio:

1. **Beat 1 (`0.00 s – 4.20 s`, Parchment `#E7DECF`):**
   *"Every great explainer starts on paper — tactile grid, vector type."* (`edge-tts` `en-US-AndrewNeural`, `rate=+6%`)
2. **Beat 2 (`4.20 s – 8.60 s`, Obsidian `#1E1F24`):**
   *"One signal accent, obsidian contrast, locked to minus fourteen."* (`edge-tts` `en-US-AndrewNeural`, `rate=+12%`)

## Shot & Choreography Breakdown

| Time | Surface | Visual Elements | Motion & Audio Cues |
|---|---|---|---|
| `0.00 – 4.20 s` | Parchment (`#E7DECF`) | Drafting grid (`48/192 px`), drifting diagonal gobo window-blind shadow shafts, giant ghosted `01` serif watermark, mixed-weight `Inter` headline (`every great explainer`), animated `#DF702A` highlighter bar behind `#1B1A1D` `Inter` + `Instrument Serif` italic (`starts on paper.`), dashed orthogonal SVG connector line (masked reveal), floating `#FCFCFB` specimen card with halftone dot field (`16 px` step), `#DF702A` Signal Disc Anchor, swatch row, matte-black caption pill (`y ≈ 85%`) | `cubic-bezier(0.22, 1, 0.36, 1)` arrivals, `cubic-bezier(0.7, 0, 0.2, 1)` highlighter wipe (`1.38–1.98 s`) + felt-tip marker swoosh, paper slide, UI ticks |
| `4.06 – 4.48 s` | Polarity Flip | Snappy left-to-right obsidian curtain wipe with glowing `4 px` `#DF702A` leading beam (no harsh white flash) | Brief `0.22 s` music dip + filtered whoosh + low sub-drop hit (`92 → 42 Hz`) at `4.20 s` |
| `4.20 – 6.72 s` | Obsidian (`#1E1F24`) | Drafting grid, deep vignette, `Barlow Condensed` 800 slam (`ONE` / `SIGNAL.`), `JetBrains Mono` `tabular-nums` telemetry cards (`-14.0 LUFS`, `30 CLIPS`, `2.4s → 0.6s`), right telemetry panel with glowing node ring (`48 kHz` / `≤ -1.0 dBTP`) and animated `#DF702A` bar + sparkline chart, bare floating `dispatch` caption (`y ≈ 86%`) | Staggered card slides + UI ticks, live counter locks (`-14.0`, `30`), sweeping arc & sparkline draw |
| `6.72 – 8.60 s` | Obsidian (`#1E1F24`) | Telemetry exits; minimal center-locked 4-point `#DF702A` sparkle mark with rotating registration ring, lowercase `signal monograph.` wordmark, expanding `#DF702A` rule, `JetBrains Mono` tagline | Scale pop + warm D5/A5/F#6 editorial chime tail resolving on `117 BPM` pulse bed |

## Palette & Typography Exercised

- **Surfaces:** `#E7DECF` parchment, `#FCFCFB` elevated card, `#1E1F24` matte obsidian, `#25262C` dark telemetry cards.
- **Single Accent:** `#DF702A` Signal Amber (dark `#1B1A1D` ink on amber bar = `5.35:1` AA; `#DF702A` on dark obsidian = `4.95–5.35:1` AA). Zero small orange text on cream.
- **Installed Fonts Verified via `document.fonts`:** `Inter` (variable), `Instrument Serif` (Regular + Italic), `Barlow Condensed` (800), `JetBrains Mono` (variable), served locally from `/home/antigravity/.local/share/fonts/signal-monograph/`.

## File Map & Rebuild Command

| File | Responsibility |
|---|---|
| `demo/build.sh` | One-command build orchestrator (`LIB`, `OUT`, `POSTER`, isolated scratch workdir) |
| `demo/audio.py` | `edge-tts` narration, original `117 BPM` muted pulse bed, tactile Foley, speech ducking, 2-pass FFmpeg `loudnorm` |
| `demo/index.html` | Pure deterministic HTML/CSS/SVG/Canvas `window.renderFrame(t)` renderer (zero `Math.random()` / `Date.now()`) |
| `demo/render.mjs` | Local static server mapping `/fonts/*`, Playwright Chromium frame capture, font verification gate, FFmpeg H.264/AAC pipe |
| `demo/CREDITS` | Font licenses (SIL OFL 1.1), TTS attribution, original audio synthesis note, Playwright/Lemo-Opuscar MIT notice |

Rebuild from the saved folder:

```bash
/home/antigravity/lemo-my-styles/signal-monograph/demo/build.sh
# Or render to an alternate path:
OUT=/path/to/custom_test.mp4 /home/antigravity/lemo-my-styles/signal-monograph/demo/build.sh
```
__SM_EOF_16_FDCB91B5AA__

write_if_changed "$USER_HOME/lemo-my-styles/signal-monograph/demo/CREDITS" "0644" <<'__SM_EOF_17_9A87894CD7__'
Signal Monograph — Smoke-Test Demo Credits
==========================================

Style & Original Choreography
- Signal Monograph (signal-monograph): original editorial motion-graphics system
  distilled from structural design grammar (dual polarity, single accent, vector type,
  -14 LUFS mastering). Zero reference footage, images, audio samples, or logos copied.

Typography (SIL Open Font License 1.1)
- Inter (variable) — Rasmus Andersson / Google Fonts
- Instrument Serif (Regular, Italic) — Instrument / Google Fonts
- Barlow Condensed (SemiBold, Bold, ExtraBold) — Jeremy Tribby / Google Fonts
- JetBrains Mono (variable) — JetBrains / Google Fonts
Installed from https://github.com/google/fonts (ofl/) into:
  /home/antigravity/.local/share/fonts/signal-monograph/

Voiceover
- Synthesized via Microsoft Edge neural TTS (`edge-tts`, voice: `en-US-AndrewNeural`).

Music Bed & Foley Sound Effects
- 100% originally synthesized in Python (`demo/audio.py`, numpy + scipy):
  117 BPM muted felt-pluck editorial pulse bed + procedural paper slide, UI ticks,
  highlighter swoosh, sub-drop transition hit, and sign-off chime.
- Mastered to -14.0 LUFS / <= -1.0 dBTP / 48 kHz stereo AAC via 2-pass FFmpeg loudnorm.

Rendering Engine
- Headless Chromium via Playwright Core (`$LIB/node_modules/playwright-core`,
  Lemo-Opuscar MIT License — Copyright (c) Lemo-Opuscar contributors).
- Encoded with static FFmpeg (GPL v3, libx264 + AAC).
__SM_EOF_17_9A87894CD7__

write_if_changed "$USER_HOME/lemo-my-styles/signal-monograph/demo/build.sh" "0755" <<'__SM_EOF_18_FD55A3A484__'
#!/usr/bin/env bash
# One-command build for Signal Monograph smoke-test demo (conforms to MY-STYLES.md §5).
# Usage:
#   ./build.sh
#   OUT=/tmp/sm_test.mp4 ./build.sh
set -euo pipefail

DEMO_DIR="$(cd "$(dirname "$0")" && pwd)"
STYLE_DIR="$(cd "$DEMO_DIR/.." && pwd)"
LIB="${LIB:-$HOME/lemo-opuscar}"
OUT="${OUT:-$STYLE_DIR/test.mp4}"
POSTER="${POSTER:-${OUT%.*}.jpg}"
PY="${SM_PYTHON:-$HOME/.local/share/video-tools-venv/bin/python}"
FFMPEG="${FFMPEG:-/usr/local/bin/ffmpeg}"
FFPROBE="${FFPROBE:-/usr/local/bin/ffprobe}"

if [[ ! -d "$LIB/node_modules/playwright-core" ]]; then
  echo "✗ Missing playwright-core at $LIB/node_modules/playwright-core" >&2
  exit 1
fi
if [[ ! -x "$PY" ]]; then
  PY="$(command -v python3)"
fi

SCRATCH_BASE="${HOME}/.gemini/jetski/scratch/teamwork_tmp"
mkdir -p "$SCRATCH_BASE"
WORK="$(mktemp -d "$SCRATCH_BASE/sm_build_XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

echo "[1/2] Synthesizing VO + 117 BPM pulse bed + tactile Foley + 2-pass loudnorm..."
FFMPEG="$FFMPEG" FFPROBE="$FFPROBE" "$PY" "$DEMO_DIR/audio.py" "$WORK"

echo "[2/2] Rendering 1920x1080 @ 30fps frames via headless Chromium -> $OUT ..."
NODE_PATH="$LIB/node_modules" FFMPEG="$FFMPEG" \
  node "$DEMO_DIR/render.mjs" "$WORK/mastered_48k.wav" "$WORK/timings.json" "$OUT" "$POSTER"

echo "✓ Built: $OUT"
echo "✓ Poster: $POSTER"
__SM_EOF_18_FD55A3A484__

write_if_changed "$USER_HOME/lemo-my-styles/signal-monograph/demo/audio.py" "0755" <<'__SM_EOF_19_3C8EC04535__'
#!/usr/bin/env python3
"""Generate mastered 48 kHz stereo audio + exact caption/VO timings for Signal Monograph demo.

Pipeline:
1. Synthesize two-beat voiceover with edge-tts (fallback: clear synthesized tone cue only if offline).
2. Measure exact VO clip durations and place them tightly across Beat 1 (Parchment) & Beat 2 (Obsidian).
3. Synthesize original 117 BPM muted editorial pulse bed + tactile procedural Foley (numpy/scipy).
4. Duck music bed under VO (-18 to -22 dB relative to speech), mix Foley cleanly.
5. Run 2-pass FFmpeg loudnorm targeting I=-14.0 LUFS / TP=-1.5 dBTP (post-AAC safe <= -1.0 dBTP) / 48 kHz.
"""
from __future__ import annotations

import asyncio
import json
import os
import re
import subprocess
import sys
from pathlib import Path

import numpy as np
import soundfile as sf
from scipy import signal

SR = 48000
DURATION_S = 8.60
CUT_S = 4.20
TOTAL_SAMPLES = int(round(DURATION_S * SR))
FFMPEG = os.environ.get("FFMPEG", "/usr/local/bin/ffmpeg")
FFPROBE = os.environ.get("FFPROBE", "/usr/local/bin/ffprobe")

VOICE = os.environ.get("SM_VOICE", "en-US-AndrewNeural")
LINE_1 = "Every great explainer starts on paper — tactile grid, vector type."
LINE_2 = "One signal accent, obsidian contrast, locked to minus fourteen."


def run(cmd: list[str], capture: bool = True) -> subprocess.CompletedProcess:
    return subprocess.run(cmd, check=True, text=True, capture_output=capture)


def probe_duration(path: Path) -> float:
    out = run([
        FFPROBE, "-v", "error", "-show_entries", "format=duration",
        "-of", "default=noprint_wrappers=1:nokey=1", str(path),
    ]).stdout.strip()
    return float(out)


def load_mono_48k(path: Path) -> np.ndarray:
    tmp_wav = path.with_suffix(".48k.wav")
    run([
        FFMPEG, "-y", "-i", str(path),
        "-ac", "1", "-ar", str(SR), "-c:a", "pcm_f32le", str(tmp_wav),
    ])
    data, sr = sf.read(str(tmp_wav), dtype="float32")
    assert sr == SR
    return data


async def synth_edge_tts(text: str, out_mp3: Path, rate: str = "+5%") -> None:
    import edge_tts

    comm = edge_tts.Communicate(text, VOICE, rate=rate)
    await comm.save(str(out_mp3))


def trim_silence(x: np.ndarray, thresh: float = 0.012, pad_s: float = 0.03) -> np.ndarray:
    idx = np.where(np.abs(x) > thresh)[0]
    if idx.size == 0:
        return x
    pad = int(pad_s * SR)
    lo = max(0, int(idx[0]) - pad)
    hi = min(len(x), int(idx[-1]) + pad)
    return x[lo:hi]


def band_noise(rng: np.random.Generator, n: int, lo_hz: float, hi_hz: float, order: int = 3) -> np.ndarray:
    raw = rng.standard_normal(n).astype(np.float32)
    sos = signal.butter(order, [lo_hz / (SR / 2), hi_hz / (SR / 2)], btype="bandpass", output="sos")
    return signal.sosfilt(sos, raw).astype(np.float32)


def add_stereo(buf: np.ndarray, mono: np.ndarray, start_s: float, gain: float = 1.0, pan: float = 0.0) -> None:
    i0 = int(round(start_s * SR))
    if i0 >= buf.shape[0] or i0 + len(mono) <= 0:
        return
    src_lo = max(0, -i0)
    dst_lo = max(0, i0)
    count = min(len(mono) - src_lo, buf.shape[0] - dst_lo)
    if count <= 0:
        return
    angle = (pan + 1.0) * 0.25 * np.pi
    gl = np.cos(angle) * gain
    gr = np.sin(angle) * gain
    seg = mono[src_lo : src_lo + count]
    buf[dst_lo : dst_lo + count, 0] += seg * gl
    buf[dst_lo : dst_lo + count, 1] += seg * gr


def synth_music_bed(rng: np.random.Generator) -> np.ndarray:
    """Original 117 BPM editorial muted felt-pluck + soft sub pulse + brushed tick."""
    bpm = 117.0
    beat_s = 60.0 / bpm  # ~0.5128 s
    bed = np.zeros((TOTAL_SAMPLES, 2), dtype=np.float32)

    # D minor editorial chord voicings (warm, minimal, restrained)
    prog = [
        [146.83, 220.00, 261.63, 329.63],  # Dm9-ish
        [116.54, 174.61, 220.00, 261.63],  # Bbmaj7
        [130.81, 196.00, 246.94, 293.66],  # Cadd9-ish
        [110.00, 164.81, 220.00, 261.63],  # Am7
    ]

    # Soft bass pulse on quarter notes
    total_beats = int(DURATION_S / beat_s) + 1
    for b in range(total_beats):
        t0 = b * beat_s
        if t0 >= DURATION_S - 0.15:
            break
        bar = (b // 4) % len(prog)
        root = prog[bar][0] * 0.5  # deep bass octave
        dur = 0.34
        n = int(dur * SR)
        t = np.arange(n, dtype=np.float32) / SR
        env = (1.0 - np.exp(-t / 0.008)) * np.exp(-t / 0.15)
        tone = (np.sin(2 * np.pi * root * t) + 0.22 * np.sin(2 * np.pi * root * 2 * t)) * env
        amp = 0.17 if b % 2 == 0 else 0.09
        if t0 > 6.70:  # pull back slightly for clean sign-off resolve
            amp *= 0.65
        add_stereo(bed, tone.astype(np.float32), t0, gain=amp, pan=0.0)

        # Minimal brushed eighth-note tick (editorial forward drive)
        for sub in (0, 0.5):
            ts = t0 + sub * beat_s
            if ts >= DURATION_S - 0.35 or (4.00 <= ts <= 4.22):
                continue  # brief dramatic silence right before the obsidian cut
            nt = int(0.032 * SR)
            tt = np.arange(nt, dtype=np.float32) / SR
            tick = band_noise(rng, nt, 3600, 8800, order=2) * np.exp(-tt / 0.007)
            t_gain = 0.045 if sub == 0.5 else 0.025
            add_stereo(bed, tick, ts, gain=t_gain, pan=0.18 if sub == 0.5 else -0.14)

    # Warm muted felt-pluck arpeggio (eighth notes)
    step_s = beat_s * 0.5
    n_steps = int(DURATION_S / step_s)
    pattern = [0, 2, 1, 3, 2, 1, 3, 2]
    for s in range(n_steps):
        t0 = s * step_s
        if t0 > 7.80 or (4.00 <= t0 <= 4.22):
            continue
        bar = (s // 8) % len(prog)
        chord = prog[bar]
        freq = chord[pattern[s % len(pattern)]]
        dur = 0.48
        n = int(dur * SR)
        t = np.arange(n, dtype=np.float32) / SR
        env = (1.0 - np.exp(-t / 0.005)) * np.exp(-t / 0.17)
        pluck = (
            np.sin(2 * np.pi * freq * t)
            + 0.25 * np.sin(2 * np.pi * freq * 2 * t) * np.exp(-t / 0.08)
            + 0.08 * np.sin(2 * np.pi * freq * 3 * t) * np.exp(-t / 0.04)
        ) * env
        pan = -0.35 if s % 2 == 0 else 0.35
        gain = 0.068 if t0 >= CUT_S else 0.055
        add_stereo(bed, pluck.astype(np.float32), t0, gain=gain, pan=pan)

    # Subtle warm pad chord underneath (opens nicely on Obsidian Beat 2)
    t_all = np.arange(TOTAL_SAMPLES, dtype=np.float32) / SR
    pad_env = np.clip(t_all / 0.45, 0, 1) * np.clip((DURATION_S - t_all) / 0.70, 0, 1)
    pad = (
        0.5 * np.sin(2 * np.pi * 146.83 * t_all)
        + 0.32 * np.sin(2 * np.pi * 220.00 * t_all)
        + 0.20 * np.sin(2 * np.pi * 261.63 * t_all)
    ) * pad_env * 0.035
    add_stereo(bed, pad.astype(np.float32), 0.0, gain=1.0, pan=0.0)

    # Gentle warm master low-pass so music never fights VO consonants (1.5–4 kHz)
    sos_lp = signal.butter(2, 2400 / (SR / 2), btype="lowpass", output="sos")
    bed[:, 0] = signal.sosfilt(sos_lp, bed[:, 0]).astype(np.float32)
    bed[:, 1] = signal.sosfilt(sos_lp, bed[:, 1]).astype(np.float32)
    # Smooth master fade out at end
    fade_n = int(0.45 * SR)
    bed[-fade_n:, :] *= np.linspace(1.0, 0.0, fade_n, dtype=np.float32)[:, None]
    return bed


def foley_paper_slide(rng: np.random.Generator, dur: float = 0.32) -> np.ndarray:
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float32) / SR
    noise = band_noise(rng, n, 700, 3200, order=2)
    env = np.sin(np.pi * (t / dur)) ** 1.4
    return (noise * env * 0.22).astype(np.float32)


def foley_marker_swoosh(rng: np.random.Generator, dur: float = 0.44) -> np.ndarray:
    """Crisp felt-tip highlighter wipe across warm editorial paper."""
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float32) / SR
    # Slightly gritty felt friction band + subtle high air
    body = band_noise(rng, n, 1400, 4800, order=3)
    grit = band_noise(rng, n, 4200, 9000, order=2) * 0.45
    env = (1.0 - np.exp(-t / 0.025)) * np.exp(-((t - dur * 0.46) ** 2) / (2 * (dur * 0.26) ** 2))
    return ((body + grit) * env * 0.26).astype(np.float32)


def foley_ui_tick(rng: np.random.Generator, pitch: float = 2100.0) -> np.ndarray:
    n = int(0.038 * SR)
    t = np.arange(n, dtype=np.float32) / SR
    click = np.sin(2 * np.pi * pitch * t) * np.exp(-t / 0.006)
    snap = band_noise(rng, n, 2400, 7500, order=2) * np.exp(-t / 0.004)
    return ((click * 0.6 + snap * 0.5) * 0.19).astype(np.float32)


def foley_sub_hit(dur: float = 0.55) -> np.ndarray:
    """Tight low sub-drop (92 Hz -> 42 Hz) anchoring the Obsidian polarity flip."""
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float32) / SR
    freq = 42.0 + 56.0 * np.exp(-t / 0.065)
    phase = 2 * np.pi * np.cumsum(freq) / SR
    env = (1.0 - np.exp(-t / 0.004)) * np.exp(-t / 0.19)
    sub = np.sin(phase) * env
    return (sub * 0.52).astype(np.float32)


def foley_chime(dur: float = 0.95) -> np.ndarray:
    """Clean editorial harmonic chime on final 4-point sparkle sign-off."""
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float32) / SR
    env = (1.0 - np.exp(-t / 0.006)) * np.exp(-t / 0.34)
    # D5 + A5 + F#6 hint (crisp warm resolution)
    sig = (
        0.55 * np.sin(2 * np.pi * 587.33 * t)
        + 0.32 * np.sin(2 * np.pi * 880.00 * t) * np.exp(-t / 0.25)
        + 0.16 * np.sin(2 * np.pi * 1174.66 * t) * np.exp(-t / 0.18)
    ) * env
    return (sig * 0.20).astype(np.float32)


def foley_whoosh(rng: np.random.Generator, dur: float = 0.28) -> np.ndarray:
    n = int(dur * SR)
    t = np.arange(n, dtype=np.float32) / SR
    noise = band_noise(rng, n, 260, 1900, order=2)
    env = np.sin(np.pi * (t / dur)) ** 2.2
    return (noise * env * 0.28).astype(np.float32)


def run_loudnorm_2pass(raw_wav: Path, out_wav: Path, target_i: float = -14.0, target_tp: float = -1.5, target_lra: float = 7.0) -> dict:
    p1 = run([
        FFMPEG, "-hide_banner", "-i", str(raw_wav),
        "-af", f"loudnorm=I={target_i}:TP={target_tp}:LRA={target_lra}:print_format=json",
        "-f", "null", "-",
    ])
    m = re.search(r"\{[^{}]*\"input_i\"[^{}]*\}", p1.stderr, re.S)
    if not m:
        raise RuntimeError(f"Could not parse loudnorm pass 1 JSON:\n{p1.stderr[-800:]}")
    stats = json.loads(m.group(0))
    filt = (
        f"loudnorm=I={target_i}:TP={target_tp}:LRA={target_lra}"
        f":measured_I={stats['input_i']}"
        f":measured_TP={stats['input_tp']}"
        f":measured_LRA={stats['input_lra']}"
        f":measured_thresh={stats['input_thresh']}"
        f":offset={stats['target_offset']}"
        f":linear=true:print_format=json,aresample={SR}"
    )
    run([
        FFMPEG, "-y", "-hide_banner", "-i", str(raw_wav),
        "-af", filt, "-ar", str(SR), "-ac", "2", "-c:a", "pcm_s24le", str(out_wav),
    ])
    return stats


def main() -> None:
    if len(sys.argv) < 2:
        raise SystemExit("Usage: audio.py <work_dir>")
    work = Path(sys.argv[1])
    work.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(4207)

    # 1. Generate narration with edge-tts
    vo1_mp3 = work / "vo1.mp3"
    vo2_mp3 = work / "vo2.mp3"
    tts_mode = "edge-tts"
    try:
        asyncio.run(synth_edge_tts(LINE_1, vo1_mp3, rate="+6%"))
        asyncio.run(synth_edge_tts(LINE_2, vo2_mp3, rate="+12%"))
        vo1 = trim_silence(load_mono_48k(vo1_mp3))
        vo2 = trim_silence(load_mono_48k(vo2_mp3))
    except Exception as exc:
        tts_mode = f"synth_fallback ({exc})"
        print(f"[warn] edge-tts unavailable, using synthesized cadence cue: {exc}", file=sys.stderr)
        t1 = np.arange(int(2.9 * SR), dtype=np.float32) / SR
        vo1 = (np.sin(2 * np.pi * 220 * t1) * np.exp(-t1 / 1.2) * 0.2).astype(np.float32)
        t2 = np.arange(int(2.7 * SR), dtype=np.float32) / SR
        vo2 = (np.sin(2 * np.pi * 260 * t2) * np.exp(-t2 / 1.2) * 0.2).astype(np.float32)

    # Slight soft normalization on each VO line so balance is rock-solid
    vo1 = vo1 / max(float(np.max(np.abs(vo1))), 1e-6) * 0.85
    vo2 = vo2 / max(float(np.max(np.abs(vo2))), 1e-6) * 0.85

    vo1_start = 0.28
    # Clamp vo1 cleanly inside Beat 1 if slightly long
    max_vo1 = 3.72
    if len(vo1) / SR > max_vo1:
        print(f"[info] vo1={len(vo1)/SR:.3f}s exceeds {max_vo1}s, trimming gentle tail", file=sys.stderr)
        vo1 = vo1[: int(max_vo1 * SR)]
    vo1_end = vo1_start + len(vo1) / SR

    vo2_start = 4.26
    max_vo2 = 3.65
    if len(vo2) / SR > max_vo2:
        print(f"[info] vo2={len(vo2)/SR:.3f}s exceeds {max_vo2}s, trimming gentle tail", file=sys.stderr)
        vo2 = vo2[: int(max_vo2 * SR)]
    vo2_end = vo2_start + len(vo2) / SR

    # Mild speech presence EQ (gentle 90 Hz HPF + tiny 3 kHz warmth lift)
    sos_hp = signal.butter(2, 95 / (SR / 2), btype="highpass", output="sos")
    vo_buf = np.zeros(TOTAL_SAMPLES, dtype=np.float32)
    i1 = int(round(vo1_start * SR))
    vo_buf[i1 : i1 + len(vo1)] += vo1
    i2 = int(round(vo2_start * SR))
    vo_buf[i2 : i2 + len(vo2)] += vo2
    vo_buf = signal.sosfilt(sos_hp, vo_buf).astype(np.float32)

    # 2. Build speech-envelope ducker for BGM (-18 dB to -22 dB underneath narration)
    abs_vo = np.abs(vo_buf)
    win = int(0.08 * SR)
    smooth_env = np.convolve(abs_vo, np.ones(win, dtype=np.float32) / win, mode="same")
    speaking = np.clip(smooth_env / 0.04, 0.0, 1.0)
    # BGM sits quietly during speech (~0.24x linear ≈ -12 dB from bed level, net -19 dB vs VO RMS)
    duck_gain = 0.56 * (1.0 - 0.58 * speaking)

    bed = synth_music_bed(rng) * duck_gain[:, None]

    # 3. Build tactile Foley track synced strictly to visual beats
    fx = np.zeros((TOTAL_SAMPLES, 2), dtype=np.float32)
    add_stereo(fx, foley_paper_slide(rng, 0.34), 0.14, gain=0.95, pan=-0.12)
    add_stereo(fx, foley_ui_tick(rng, 1950.0), 0.68, gain=0.65, pan=0.22)
    add_stereo(fx, foley_marker_swoosh(rng, 0.48), 1.38, gain=1.05, pan=-0.10)  # highlighter sweep
    add_stereo(fx, foley_ui_tick(rng, 2280.0), 2.15, gain=0.72, pan=0.30)     # connector arrives at card
    add_stereo(fx, foley_paper_slide(rng, 0.24), 2.55, gain=0.55, pan=0.24)   # swatch strip pop
    add_stereo(fx, foley_whoosh(rng, 0.26), 3.98, gain=0.80, pan=0.0)         # curtain sweep into obsidian
    add_stereo(fx, foley_sub_hit(0.56), CUT_S, gain=0.95, pan=0.0)            # Obsidian drop hit
    add_stereo(fx, foley_ui_tick(rng, 2400.0), 4.62, gain=0.65, pan=-0.25)    # telemetry card 1
    add_stereo(fx, foley_ui_tick(rng, 2580.0), 4.92, gain=0.65, pan=-0.18)    # telemetry card 2
    add_stereo(fx, foley_ui_tick(rng, 2760.0), 5.22, gain=0.65, pan=-0.12)    # telemetry card 3
    add_stereo(fx, foley_paper_slide(rng, 0.24), 6.74, gain=0.50, pan=0.0)    # clean exit to sign-off
    add_stereo(fx, foley_chime(1.10), 6.94, gain=0.92, pan=0.0)               # 4-point sparkle sign-off

    # 4. Combine VO (centered stereo) + ducked BGM + Foley
    mix = np.zeros((TOTAL_SAMPLES, 2), dtype=np.float32)
    mix[:, 0] = vo_buf * 0.92 + bed[:, 0] + fx[:, 0]
    mix[:, 1] = vo_buf * 0.92 + bed[:, 1] + fx[:, 1]

    # Pre-limiter soft ceiling so raw WAV doesn't clip before loudnorm
    peak = float(np.max(np.abs(mix)))
    if peak > 0.96:
        mix *= 0.96 / peak

    raw_wav = work / "raw_mix.wav"
    master_wav = work / "mastered_48k.wav"
    sf.write(str(raw_wav), mix, SR, subtype="PCM_24")

    # 5. Mandatory 2-pass FFmpeg loudnorm (-14.0 LUFS / -1.5 dBTP safe for post-AAC <= -1.0 dBTP)
    stats = run_loudnorm_2pass(raw_wav, master_wav, target_i=-14.0, target_tp=-1.5, target_lra=7.0)

    timings = {
        "duration_s": DURATION_S,
        "cut_s": CUT_S,
        "tts_mode": tts_mode,
        "voice": VOICE,
        "line_1": {"text": LINE_1, "start_s": round(vo1_start, 3), "end_s": round(vo1_end, 3)},
        "line_2": {"text": LINE_2, "start_s": round(vo2_start, 3), "end_s": round(vo2_end, 3)},
        "loudnorm_pass1": stats,
    }
    (work / "timings.json").write_text(json.dumps(timings, indent=2) + "\n")
    print(json.dumps({
        "tts_mode": tts_mode,
        "vo1": f"{vo1_start:.2f}s -> {vo1_end:.2f}s ({len(vo1)/SR:.2f}s)",
        "vo2": f"{vo2_start:.2f}s -> {vo2_end:.2f}s ({len(vo2)/SR:.2f}s)",
        "pass1_i": stats.get("input_i"),
        "pass1_tp": stats.get("input_tp"),
        "master_wav": str(master_wav),
    }))


if __name__ == "__main__":
    main()
__SM_EOF_19_3C8EC04535__

write_if_changed "$USER_HOME/lemo-my-styles/signal-monograph/demo/render.mjs" "0755" <<'__SM_EOF_20_656C3EC083__'
#!/usr/bin/env node
/**
 * Deterministic headless Chromium renderer for Signal Monograph smoke-test demo.
 * Serves demo/index.html + local system Google Fonts (/fonts/*) over 127.0.0.1:0,
 * verifies all 4 required font families load cleanly, pipes 1920x1080 PNG frames
 * straight into FFmpeg (H.264 yuv420p @ 30 fps) muxed with mastered 48 kHz WAV.
 *
 * Usage: NODE_PATH="$LIB/node_modules" node render.mjs <audio_wav> <timings_json> <out_mp4> <out_poster_jpg>
 */
import http from "node:http";
import fs from "node:fs";
import path from "node:path";
import { spawn } from "node:child_process";
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";

const require = createRequire(import.meta.url);
const { chromium } = require("playwright-core");

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const [audioWav, timingsPath, outMp4, outPoster] = process.argv.slice(2);
if (!audioWav || !timingsPath || !outMp4 || !outPoster) {
  console.error("Usage: node render.mjs <audio_wav> <timings_json> <out_mp4> <out_poster_jpg>");
  process.exit(1);
}

const FONT_DIR = process.env.SM_FONT_DIR || "/home/antigravity/.local/share/fonts/signal-monograph";
const FFMPEG = process.env.FFMPEG || "/usr/local/bin/ffmpeg";
const FPS = 30;
const WIDTH = 1920;
const HEIGHT = 1080;
const POSTER_T = 3.15; // Crisp Parchment + Amber highlighter wipe + floating Signal Disc card

const timings = JSON.parse(fs.readFileSync(timingsPath, "utf8"));
const DURATION = Number(timings.duration_s || 8.6);
const TOTAL_FRAMES = Math.round(DURATION * FPS);

const MIME = {
  ".html": "text/html; charset=utf-8",
  ".ttf": "font/ttf",
  ".js": "application/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".svg": "image/svg+xml",
};

function startServer() {
  return new Promise((resolve) => {
    const server = http.createServer((req, res) => {
      const urlPath = (req.url || "/").split("?")[0];
      if (urlPath === "/" || urlPath === "/index.html") {
        const html = fs.readFileSync(path.join(__dirname, "index.html"));
        res.writeHead(200, { "Content-Type": MIME[".html"] });
        res.end(html);
        return;
      }
      if (urlPath.startsWith("/fonts/")) {
        const fname = path.basename(urlPath);
        const fp = path.join(FONT_DIR, fname);
        if (fs.existsSync(fp)) {
          res.writeHead(200, { "Content-Type": MIME[".ttf"], "Cache-Control": "no-store" });
          fs.createReadStream(fp).pipe(res);
          return;
        }
      }
      res.writeHead(404);
      res.end("Not found");
    });
    server.listen(0, "127.0.0.1", () => {
      const addr = server.address();
      resolve({ server, port: addr.port });
    });
  });
}

async function main() {
  const { server, port } = await startServer();
  let browser;
  try {
    browser = await chromium.launch({
      headless: true,
      args: [
        "--no-sandbox",
        "--disable-setuid-sandbox",
        "--disable-dev-shm-usage",
        "--font-render-hinting=none",
        "--force-color-profile=srgb",
      ],
    });
    const page = await browser.newPage({
      viewport: { width: WIDTH, height: HEIGHT },
      deviceScaleFactor: 1,
    });
    await page.addInitScript((tObj) => {
      window.__TIMINGS__ = tObj;
    }, timings);

    await page.goto(`http://127.0.0.1:${port}/`, { waitUntil: "load" });
    const loadedFonts = await page.evaluate(() => window.__verifyFonts());
    console.log("Loaded fonts:", loadedFonts.join(", "));
    for (const fam of ["Inter", "Instrument Serif", "Barlow Condensed", "JetBrains Mono"]) {
      if (!loadedFonts.some((f) => f.includes(fam))) {
        throw new Error(`Required font family not loaded in Chromium: ${fam}`);
      }
    }

    fs.mkdirSync(path.dirname(outMp4), { recursive: true });
    fs.mkdirSync(path.dirname(outPoster), { recursive: true });

    // Pipe raw PNG frames into static FFmpeg -> H.264 yuv420p + 48 kHz stereo AAC
    const ffArgs = [
      "-y", "-hide_banner", "-loglevel", "error",
      "-f", "image2pipe", "-vcodec", "png", "-r", String(FPS), "-i", "-",
      "-i", audioWav,
      "-c:v", "libx264", "-preset", "medium", "-crf", "17", "-pix_fmt", "yuv420p",
      "-r", String(FPS), "-fps_mode", "cfr",
      "-c:a", "aac", "-b:a", "256k", "-ar", "48000", "-ac", "2",
      "-shortest", "-movflags", "+faststart",
      outMp4,
    ];
    const ff = spawn(FFMPEG, ffArgs, { stdio: ["pipe", "inherit", "inherit"] });
    const ffDone = new Promise((resolve, reject) => {
      ff.on("error", reject);
      ff.on("close", (code) => {
        if (code === 0) resolve();
        else reject(new Error(`ffmpeg exited with code ${code}`));
      });
    });

    const t0 = Date.now();
    const posterFrame = Math.round(POSTER_T * FPS);
    let posterPng = null;

    for (let i = 0; i < TOTAL_FRAMES; i++) {
      const t = i / FPS;
      await page.evaluate((ts) => window.renderFrame(ts), t);
      const buf = await page.screenshot({ type: "png", animations: "allow" });
      if (i === posterFrame) posterPng = buf;
      if (!ff.stdin.write(buf)) {
        await new Promise((r) => ff.stdin.once("drain", r));
      }
      if ((i + 1) % 60 === 0 || i === TOTAL_FRAMES - 1) {
        console.log(`Rendered ${i + 1}/${TOTAL_FRAMES} frames (${((Date.now() - t0) / 1000).toFixed(1)}s)`);
      }
    }
    ff.stdin.end();
    await ffDone;

    // Export high-quality JPEG poster directly from the exact rendered hero PNG
    if (posterPng) {
      const tmpPng = `${outPoster}.tmp.png`;
      fs.writeFileSync(tmpPng, posterPng);
      const pConv = spawn(FFMPEG, [
        "-y", "-hide_banner", "-loglevel", "error",
        "-i", tmpPng, "-q:v", "2", outPoster,
      ], { stdio: "inherit" });
      await new Promise((resolve, reject) => {
        pConv.on("close", (code) => (code === 0 ? resolve() : reject(new Error(`poster ffmpeg exited ${code}`))));
      });
      fs.unlinkSync(tmpPng);
    }

    console.log(`Done: ${outMp4} (${TOTAL_FRAMES} frames, ${DURATION.toFixed(2)}s @ ${FPS}fps) + ${outPoster}`);
  } finally {
    if (browser) await browser.close();
    server.close();
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
__SM_EOF_20_656C3EC083__

write_if_changed "$USER_HOME/lemo-my-styles/signal-monograph/demo/index.html" "0644" <<'__SM_EOF_21_4D691F5075__'
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=1920, height=1080, initial-scale=1.0" />
<title>Signal Monograph — Smoke-Test Demo</title>
<style>
  @font-face {
    font-family: "Inter";
    src: url("/fonts/Inter-Variable.ttf") format("truetype");
    font-weight: 100 900;
    font-style: normal;
    font-display: block;
  }
  @font-face {
    font-family: "Inter";
    src: url("/fonts/Inter-Italic-Variable.ttf") format("truetype");
    font-weight: 100 900;
    font-style: italic;
    font-display: block;
  }
  @font-face {
    font-family: "Instrument Serif";
    src: url("/fonts/InstrumentSerif-Regular.ttf") format("truetype");
    font-weight: 400;
    font-style: normal;
    font-display: block;
  }
  @font-face {
    font-family: "Instrument Serif";
    src: url("/fonts/InstrumentSerif-Italic.ttf") format("truetype");
    font-weight: 400;
    font-style: italic;
    font-display: block;
  }
  @font-face {
    font-family: "Barlow Condensed";
    src: url("/fonts/BarlowCondensed-SemiBold.ttf") format("truetype");
    font-weight: 600;
    font-style: normal;
    font-display: block;
  }
  @font-face {
    font-family: "Barlow Condensed";
    src: url("/fonts/BarlowCondensed-Bold.ttf") format("truetype");
    font-weight: 700;
    font-style: normal;
    font-display: block;
  }
  @font-face {
    font-family: "Barlow Condensed";
    src: url("/fonts/BarlowCondensed-ExtraBold.ttf") format("truetype");
    font-weight: 800;
    font-style: normal;
    font-display: block;
  }
  @font-face {
    font-family: "JetBrains Mono";
    src: url("/fonts/JetBrainsMono-Variable.ttf") format("truetype");
    font-weight: 100 800;
    font-style: normal;
    font-display: block;
  }

  * {
    box-sizing: border-box;
    margin: 0;
    padding: 0;
  }

  html, body {
    width: 1920px;
    height: 1080px;
    overflow: hidden;
    background: #1E1F24;
    -webkit-font-smoothing: antialiased;
    text-rendering: geometricPrecision;
  }

  .stage {
    position: relative;
    width: 1920px;
    height: 1080px;
    overflow: hidden;
  }

  .scene {
    position: absolute;
    inset: 0;
    width: 1920px;
    height: 1080px;
    overflow: hidden;
  }

  /* ── Beat 1: Parchment Light Mode ─────────────────────────────── */
  #scene-parchment {
    background:
      radial-gradient(ellipse 1300px 900px at 18% 12%, #F1E9DB 0%, rgba(231,222,207,0) 68%),
      radial-gradient(ellipse 1000px 800px at 88% 92%, #D8CCB7 0%, rgba(231,222,207,0) 72%),
      #E7DECF;
    z-index: 1;
  }

  .drafting-grid-light {
    position: absolute;
    inset: 0;
    background-image:
      linear-gradient(to right, rgba(27, 26, 29, 0.052) 1px, transparent 1px),
      linear-gradient(to bottom, rgba(27, 26, 29, 0.052) 1px, transparent 1px),
      linear-gradient(to right, rgba(27, 26, 29, 0.088) 1px, transparent 1px),
      linear-gradient(to bottom, rgba(27, 26, 29, 0.088) 1px, transparent 1px);
    background-size: 48px 48px, 48px 48px, 192px 192px, 192px 192px;
    background-position: -1px -1px;
  }

  /* Soft diagonal window-blind gobo shadow shafts */
  .gobo-layer {
    position: absolute;
    inset: -240px;
    pointer-events: none;
    transform: rotate(-23deg);
    filter: blur(22px);
    opacity: 0.44;
  }
  .gobo-band {
    position: absolute;
    left: 0;
    right: 0;
    background: linear-gradient(90deg,
      rgba(66, 52, 38, 0.02) 0%,
      rgba(66, 52, 38, 0.16) 28%,
      rgba(66, 52, 38, 0.14) 72%,
      rgba(66, 52, 38, 0.02) 100%);
  }

  .vignette-light {
    position: absolute;
    inset: 0;
    pointer-events: none;
    background: radial-gradient(ellipse 108% 108% at 50% 48%,
      rgba(27,26,29,0) 56%,
      rgba(44,36,28,0.14) 100%);
  }

  .watermark-01 {
    position: absolute;
    left: 58px;
    bottom: -78px;
    font-family: "Instrument Serif", serif;
    font-size: 560px;
    line-height: 0.85;
    color: rgba(27, 26, 29, 0.072);
    letter-spacing: -0.04em;
    pointer-events: none;
    user-select: none;
  }

  .running-header {
    position: absolute;
    top: 52px;
    left: 108px;
    right: 108px;
    display: flex;
    justify-content: space-between;
    align-items: center;
    font-family: "JetBrains Mono", monospace;
    font-size: 14px;
    font-weight: 500;
    letter-spacing: 0.13em;
    text-transform: uppercase;
  }
  .running-left {
    display: flex;
    align-items: center;
    gap: 12px;
  }
  .header-sq {
    width: 9px;
    height: 9px;
    background: #1B1A1D;
    display: inline-block;
  }
  .header-dot-amber {
    width: 9px;
    height: 9px;
    border-radius: 50%;
    background: #DF702A;
    display: inline-block;
    box-shadow: 0 0 10px rgba(223, 112, 42, 0.55);
  }
  .header-rule-light {
    position: absolute;
    top: 88px;
    left: 108px;
    right: 108px;
    height: 1px;
    background: rgba(27, 26, 29, 0.16);
  }
  .header-rule-dark {
    position: absolute;
    top: 88px;
    left: 108px;
    right: 108px;
    height: 1px;
    background: rgba(240, 235, 227, 0.12);
  }

  .parchment-hero {
    position: absolute;
    left: 108px;
    top: 252px;
    width: 890px;
  }
  .mode-chip-amber {
    display: inline-flex;
    align-items: center;
    gap: 9px;
    padding: 7px 14px;
    background: #DF702A;
    color: #1B1A1D;
    font-family: "JetBrains Mono", monospace;
    font-size: 13px;
    font-weight: 700;
    letter-spacing: 0.11em;
    border-radius: 3px;
    margin-bottom: 34px;
  }
  .mode-chip-amber .chip-dot {
    width: 6px;
    height: 6px;
    border-radius: 50%;
    background: #1B1A1D;
  }

  .headline-l1 {
    font-family: "Inter", sans-serif;
    font-size: 88px;
    line-height: 1.00;
    letter-spacing: -0.045em;
    color: #1B1A1D;
    font-weight: 450;
    margin-bottom: 16px;
  }
  .headline-l1 strong {
    font-weight: 720;
  }

  .headline-l2-wrap {
    position: relative;
    display: inline-block;
    padding: 6px 18px 10px 14px;
    margin-left: -14px;
    margin-bottom: 38px;
  }
  .highlighter-bar {
    position: absolute;
    inset: 4px 0 -5px 0;
    background: #DF702A;
    border-radius: 3px;
    transform-origin: left center;
    transform: scaleX(0) rotate(-0.35deg);
    z-index: 0;
  }
  .headline-l2 {
    position: relative;
    z-index: 1;
    font-family: "Inter", sans-serif;
    font-size: 86px;
    line-height: 1.00;
    letter-spacing: -0.042em;
    font-weight: 640;
    color: #1B1A1D;
  }
  .headline-l2 .serif-it {
    font-family: "Instrument Serif", serif;
    font-style: italic;
    font-weight: 400;
    font-size: 108px;
    letter-spacing: -0.015em;
    padding-left: 4px;
  }

  .parchment-sub {
    font-family: "Inter", sans-serif;
    font-size: 27px;
    line-height: 1.38;
    letter-spacing: -0.015em;
    color: #53504F;
    font-weight: 440;
    max-width: 720px;
  }
  .parchment-sub strong {
    color: #1B1A1D;
    font-weight: 660;
  }

  .spec-bar-track {
    margin-top: 34px;
    width: 470px;
    height: 2px;
    background: rgba(27, 26, 29, 0.14);
    position: relative;
  }
  .spec-bar-fill {
    position: absolute;
    inset: 0 auto 0 0;
    width: 100%;
    background: #1B1A1D;
    transform-origin: left center;
  }
  .spec-meta-row {
    margin-top: 16px;
    display: flex;
    gap: 32px;
    font-family: "JetBrains Mono", monospace;
    font-size: 13px;
    color: #53504F;
    letter-spacing: 0.06em;
  }
  .spec-meta-row span b {
    color: #1B1A1D;
    font-weight: 700;
  }

  /* Orthogonal connector SVG overlay */
  #connector-svg {
    position: absolute;
    inset: 0;
    width: 1920px;
    height: 1080px;
    pointer-events: none;
    z-index: 4;
  }

  /* Floating editorial specimen card */
  .editorial-card {
    position: absolute;
    left: 1096px;
    top: 212px;
    width: 716px;
    height: 582px;
    background: #FCFCFB;
    border: 1px solid rgba(27, 26, 29, 0.09);
    border-radius: 16px;
    padding: 28px 30px 26px;
    box-shadow:
      0 26px 64px rgba(27, 26, 29, 0.16),
      0 4px 14px rgba(27, 26, 29, 0.07);
    z-index: 3;
    transform-origin: center center;
  }
  .card-topbar {
    display: flex;
    justify-content: space-between;
    align-items: center;
    font-family: "JetBrains Mono", monospace;
    font-size: 12.5px;
    font-weight: 500;
    letter-spacing: 0.10em;
    color: #53504F;
    padding-bottom: 16px;
    border-bottom: 1px solid rgba(27, 26, 29, 0.09);
  }
  .card-plate {
    position: relative;
    margin-top: 20px;
    width: 100%;
    height: 368px;
    background: #EFE9DE;
    border: 1px solid rgba(27, 26, 29, 0.08);
    border-radius: 8px;
    overflow: hidden;
  }
  .card-swatches {
    margin-top: 20px;
    display: grid;
    grid-template-columns: 1fr 1fr 1.25fr;
    gap: 14px;
  }
  .swatch-pill {
    display: flex;
    align-items: center;
    gap: 12px;
    padding: 10px 12px;
    border-radius: 8px;
    border: 1px solid rgba(27, 26, 29, 0.10);
    background: #F6F3EE;
  }
  .swatch-chip {
    width: 30px;
    height: 30px;
    border-radius: 6px;
    border: 1px solid rgba(27, 26, 29, 0.12);
    flex-shrink: 0;
  }
  .swatch-info {
    font-family: "JetBrains Mono", monospace;
    line-height: 1.25;
  }
  .swatch-hex {
    font-size: 13px;
    font-weight: 700;
    color: #1B1A1D;
  }
  .swatch-name {
    font-size: 10.5px;
    color: #53504F;
    letter-spacing: 0.07em;
  }
  .swatch-pill.accent-swatch {
    background: #DF702A;
    border-color: rgba(27, 26, 29, 0.12);
  }
  .swatch-pill.accent-swatch .swatch-chip {
    background: #1B1A1D;
    border-color: #1B1A1D;
  }
  .swatch-pill.accent-swatch .swatch-hex,
  .swatch-pill.accent-swatch .swatch-name {
    color: #1B1A1D;
  }

  /* Matte-black caption pill (Parchment / lower safe zone) */
  .caption-pill-wrap {
    position: absolute;
    left: 0;
    right: 0;
    top: 916px;
    display: flex;
    justify-content: center;
    z-index: 6;
    pointer-events: none;
  }
  .caption-pill {
    background: #1B1A1D;
    color: #FCFCFB;
    font-family: "Inter", sans-serif;
    font-size: 27px;
    font-weight: 540;
    letter-spacing: -0.02em;
    padding: 9px 22px;
    border-radius: 4px;
    box-shadow: 0 10px 28px rgba(27, 26, 29, 0.22);
    white-space: nowrap;
  }

  /* ── Beat 2: Obsidian Dark Mode ───────────────────────────────── */
  #scene-obsidian {
    background:
      radial-gradient(ellipse 980px 760px at 74% 46%, rgba(223, 112, 42, 0.115) 0%, rgba(30, 31, 36, 0) 68%),
      radial-gradient(ellipse 1300px 920px at 30% 24%, #252730 0%, rgba(30, 31, 36, 0) 65%),
      #1E1F24;
    z-index: 10;
    clip-path: inset(0 0 0 100%);
  }

  .drafting-grid-dark {
    position: absolute;
    inset: 0;
    background-image:
      linear-gradient(to right, rgba(240, 235, 227, 0.036) 1px, transparent 1px),
      linear-gradient(to bottom, rgba(240, 235, 227, 0.036) 1px, transparent 1px),
      linear-gradient(to right, rgba(240, 235, 227, 0.064) 1px, transparent 1px),
      linear-gradient(to bottom, rgba(240, 235, 227, 0.064) 1px, transparent 1px);
    background-size: 48px 48px, 48px 48px, 192px 192px, 192px 192px;
  }

  .vignette-dark {
    position: absolute;
    inset: 0;
    pointer-events: none;
    background: radial-gradient(ellipse 104% 104% at 50% 48%,
      rgba(12,13,18,0) 50%,
      rgba(8,8,12,0.52) 100%);
  }

  .obsidian-edge-line {
    position: absolute;
    top: 0;
    bottom: 0;
    width: 4px;
    background: #DF702A;
    box-shadow: 0 0 28px rgba(223, 112, 42, 0.72);
    z-index: 15;
    pointer-events: none;
    opacity: 0;
  }

  .watermark-02 {
    position: absolute;
    right: 76px;
    bottom: -95px;
    font-family: "Barlow Condensed", sans-serif;
    font-weight: 800;
    font-size: 560px;
    line-height: 0.82;
    color: rgba(240, 235, 227, 0.038);
    letter-spacing: -0.02em;
    pointer-events: none;
  }

  #obs-telemetry-group {
    position: absolute;
    inset: 0;
  }

  .obs-left {
    position: absolute;
    left: 108px;
    top: 170px;
    width: 840px;
  }
  .mode-chip-dark {
    display: inline-flex;
    align-items: center;
    gap: 9px;
    padding: 6px 14px;
    background: rgba(223, 112, 42, 0.12);
    border: 1px solid rgba(223, 112, 42, 0.58);
    color: #DF702A;
    font-family: "JetBrains Mono", monospace;
    font-size: 13px;
    font-weight: 600;
    letter-spacing: 0.12em;
    border-radius: 3px;
    margin-bottom: 28px;
  }

  .slam-wrap {
    overflow: hidden;
    margin-bottom: 26px;
  }
  .slam-title {
    font-family: "Barlow Condensed", sans-serif;
    font-weight: 800;
    font-size: 168px;
    line-height: 0.85;
    letter-spacing: -0.015em;
    text-transform: uppercase;
    color: #F0EBE3;
    transform-origin: left center;
  }
  .slam-title .amber {
    color: #DF702A;
  }

  .obs-rule {
    width: 680px;
    height: 2px;
    background: rgba(240, 235, 227, 0.13);
    position: relative;
    margin-bottom: 30px;
  }
  .obs-rule-fill {
    position: absolute;
    inset: 0 auto 0 0;
    background: #DF702A;
    width: 100%;
    transform-origin: left center;
  }

  .telemetry-stack {
    display: flex;
    flex-direction: column;
    gap: 16px;
    width: 740px;
  }
  .telem-card {
    background: #25262C;
    border: 1px solid #3D3F47;
    border-left: 4px solid #DF702A;
    border-radius: 10px;
    padding: 18px 26px;
    display: flex;
    justify-content: space-between;
    align-items: baseline;
    box-shadow: 0 12px 30px rgba(0, 0, 0, 0.24);
  }
  .telem-val {
    font-family: "JetBrains Mono", monospace;
    font-variant-numeric: tabular-nums;
    font-size: 38px;
    font-weight: 700;
    color: #F0EBE3;
    letter-spacing: -0.02em;
  }
  .telem-val .unit-amber {
    color: #DF702A;
  }
  .telem-meta {
    text-align: right;
    font-family: "JetBrains Mono", monospace;
    font-size: 13px;
    letter-spacing: 0.10em;
    color: #9A989E;
    line-height: 1.45;
  }
  .telem-meta b {
    color: #F0EBE3;
    font-weight: 600;
    display: block;
    font-size: 13.5px;
  }

  /* Right telemetry visualization panel */
  .telem-panel {
    position: absolute;
    left: 1036px;
    top: 170px;
    width: 776px;
    height: 676px;
    background: rgba(34, 35, 41, 0.94);
    border: 1px solid #3A3C44;
    border-radius: 16px;
    padding: 28px 34px 30px;
    box-shadow: 0 24px 60px rgba(0, 0, 0, 0.36);
  }
  .panel-top {
    display: flex;
    justify-content: space-between;
    align-items: center;
    font-family: "JetBrains Mono", monospace;
    font-size: 13px;
    letter-spacing: 0.12em;
    color: #949298;
    padding-bottom: 16px;
    border-bottom: 1px solid rgba(240, 235, 227, 0.09);
  }
  .live-badge {
    display: inline-flex;
    align-items: center;
    gap: 8px;
    color: #DF702A;
    font-weight: 600;
  }

  /* Dispatch bare floating caption */
  .caption-bare-wrap {
    position: absolute;
    left: 0;
    right: 0;
    top: 924px;
    display: flex;
    justify-content: center;
    pointer-events: none;
    z-index: 12;
  }
  .caption-bare {
    font-family: "Inter", sans-serif;
    font-size: 30px;
    font-weight: 560;
    letter-spacing: -0.03em;
    color: #ECEEF3;
    text-shadow: 0 2px 16px rgba(0, 0, 0, 0.6);
  }

  /* ── Phase 2B: Minimal Sign-Off ───────────────────────────────── */
  #obs-signoff {
    position: absolute;
    inset: 0;
    display: flex;
    flex-direction: column;
    align-items: center;
    justify-content: center;
    opacity: 0;
    pointer-events: none;
  }
  .signoff-sparkle-box {
    position: relative;
    width: 148px;
    height: 148px;
    display: flex;
    align-items: center;
    justify-content: center;
    margin-bottom: 30px;
  }
  .signoff-wordmark {
    font-family: "Inter", sans-serif;
    font-size: 82px;
    font-weight: 640;
    letter-spacing: -0.045em;
    line-height: 1.0;
    color: #F0EBE3;
    margin-bottom: 26px;
  }
  .signoff-wordmark .dot {
    color: #DF702A;
  }
  .signoff-rule {
    width: 164px;
    height: 2px;
    background: #DF702A;
    margin-bottom: 26px;
    transform-origin: center;
  }
  .signoff-tagline {
    font-family: "JetBrains Mono", monospace;
    font-size: 16px;
    font-weight: 500;
    letter-spacing: 0.18em;
    color: #9A989E;
    text-transform: uppercase;
  }
  .signoff-foot {
    position: absolute;
    bottom: 66px;
    font-family: "JetBrains Mono", monospace;
    font-size: 13px;
    letter-spacing: 0.14em;
    color: #6B6A72;
  }

  /* Film grain overlay canvas (deterministic) */
  #grain-canvas {
    position: absolute;
    inset: 0;
    width: 1920px;
    height: 1080px;
    pointer-events: none;
    z-index: 30;
    mix-blend-mode: overlay;
    opacity: 0.24;
  }
</style>
</head>
<body>
<div class="stage" id="stage">
  <!-- ══════════ BEAT 1: PARCHMENT LIGHT MODE ══════════ -->
  <section class="scene" id="scene-parchment">
    <div class="drafting-grid-light"></div>

    <div class="gobo-layer" id="gobo-layer">
      <div class="gobo-band" style="top: 160px; height: 118px;"></div>
      <div class="gobo-band" style="top: 410px; height: 136px;"></div>
      <div class="gobo-band" style="top: 690px; height: 110px;"></div>
      <div class="gobo-band" style="top: 960px; height: 130px;"></div>
      <div class="gobo-band" style="top: 1220px; height: 116px;"></div>
    </div>

    <div class="vignette-light"></div>
    <div class="watermark-01" id="wm-01">01</div>

    <div class="running-header" style="color: #53504F;">
      <div class="running-left">
        <span class="header-sq"></span>
        <span style="color:#1B1A1D;font-weight:700;font-family:'Inter',sans-serif;letter-spacing:0.10em;">SIGNAL MONOGRAPH</span>
        <span>· SPEC 01</span>
      </div>
      <div>16:9 / 30 FPS / PAR-01</div>
    </div>
    <div class="header-rule-light"></div>

    <div class="parchment-hero" id="parchment-hero">
      <div class="mode-chip-amber" id="mode-chip-1">
        <span class="chip-dot"></span>
        PARCHMENT MODE · 5.35:1 AA
      </div>
      <h1 class="headline-l1" id="hl-1">
        every great <strong>explainer</strong>
      </h1>
      <div class="headline-l2-wrap" id="hl-2-wrap">
        <div class="highlighter-bar" id="highlighter-bar"></div>
        <div class="headline-l2" id="hl-2">
          starts on <span class="serif-it">paper.</span>
        </div>
      </div>
      <p class="parchment-sub" id="parchment-sub">
        tactile drafting grid · one signal accent · <strong>vector-only type.</strong>
      </p>
      <div class="spec-bar-track">
        <div class="spec-bar-fill" id="spec-bar-fill"></div>
      </div>
      <div class="spec-meta-row" id="spec-meta-row">
        <span>CANVAS <b>#E7DECF</b></span>
        <span>INK <b>#1B1A1D</b></span>
        <span>ACCENT <b>#DF702A</b></span>
      </div>
    </div>

    <!-- Animated dashed orthogonal connector line -->
    <svg id="connector-svg" viewBox="0 0 1920 1080" fill="none">
      <defs>
        <mask id="conn-draw-mask">
          <path
            id="conn-mask-path"
            d="M 696 479 L 896 479 L 896 446 L 1094 446"
            stroke="#FFFFFF"
            stroke-width="12"
            stroke-linecap="square"
            fill="none"
          />
        </mask>
      </defs>
      <path
        id="conn-path"
        d="M 696 479 L 896 479 L 896 446 L 1094 446"
        stroke="#1B1A1D"
        stroke-width="2.4"
        stroke-dasharray="10 7"
        stroke-linecap="square"
        fill="none"
        mask="url(#conn-draw-mask)"
        opacity="0.88"
      />
      <circle id="conn-start" cx="696" cy="479" r="6.5" fill="#1B1A1D" stroke="#DF702A" stroke-width="2.5" />
      <circle id="conn-end-ring" cx="1094" cy="446" r="10.5" fill="#FCFCFB" stroke="#1B1A1D" stroke-width="2.2" />
      <circle id="conn-end-dot" cx="1094" cy="446" r="4.5" fill="#DF702A" />
    </svg>

    <!-- Floating soft-shadowed editorial specimen card -->
    <div class="editorial-card" id="editorial-card">
      <div class="card-topbar">
        <span>FIG. 01 — SIGNAL DISC ANCHOR</span>
        <span>SHEET 01 / 02</span>
      </div>
      <div class="card-plate">
        <svg viewBox="0 0 656 368" width="100%" height="100%" xmlns="http://www.w3.org/2000/svg">
          <defs>
            <!-- Ben-Day halftone dot field (step=16px, moire-free) -->
            <pattern id="halftone-dots" x="0" y="0" width="16" height="16" patternUnits="userSpaceOnUse">
              <circle cx="8" cy="8" r="2.1" fill="#C4B6A4" opacity="0.58" />
            </pattern>
            <linearGradient id="ht-fade" x1="0" y1="0" x2="1" y2="1">
              <stop offset="0%" stop-color="#fff" stop-opacity="0.85" />
              <stop offset="62%" stop-color="#fff" stop-opacity="0.18" />
              <stop offset="100%" stop-color="#fff" stop-opacity="0.0" />
            </linearGradient>
            <mask id="ht-mask">
              <rect x="0" y="0" width="656" height="368" fill="url(#ht-fade)" />
            </mask>
          </defs>

          <!-- Halftone accent corner field -->
          <rect x="0" y="0" width="656" height="368" fill="url(#halftone-dots)" mask="url(#ht-mask)" />

          <!-- Drafting crosshairs inside plate -->
          <line x1="328" y1="22" x2="328" y2="346" stroke="#1B1A1D" stroke-opacity="0.12" stroke-width="1" stroke-dasharray="4 6" />
          <line x1="36" y1="184" x2="620" y2="184" stroke="#1B1A1D" stroke-opacity="0.12" stroke-width="1" stroke-dasharray="4 6" />

          <!-- Viewfinder corner L-brackets -->
          <g stroke="#1B1A1D" stroke-width="2.2" fill="none" opacity="0.72">
            <path d="M 28 52 L 28 28 L 52 28" />
            <path d="M 604 28 L 628 28 L 628 52" />
            <path d="M 28 316 L 28 340 L 52 340" />
            <path d="M 604 340 L 628 340 L 628 316" />
          </g>

          <!-- Small editorial index stamps -->
          <text x="48" y="64" font-family="JetBrains Mono, monospace" font-size="12" fill="#53504F" letter-spacing="1.4">GRID · 48PX</text>
          <text x="514" y="64" font-family="JetBrains Mono, monospace" font-size="12" fill="#53504F" letter-spacing="1.4">RATIO 16:9</text>
          <text x="48" y="328" font-family="JetBrains Mono, monospace" font-size="12" fill="#53504F" letter-spacing="1.4">DOC.VECTOR.ONLY</text>

          <!-- Signature Signal Disc Anchor -->
          <g id="card-disc-group" transform="translate(328 184)">
            <circle cx="0" cy="0" r="108" fill="#DF702A" />
            <circle cx="0" cy="0" r="126" fill="none" stroke="#1B1A1D" stroke-width="1.4" stroke-dasharray="5 7" opacity="0.45" />
            <!-- Crisp monochrome aperture / editorial reticle emblem -->
            <g id="disc-emblem">
              <circle cx="0" cy="0" r="64" fill="#FCFCFB" fill-opacity="0.96" stroke="#1B1A1D" stroke-width="2.6" />
              <circle cx="0" cy="0" r="38" fill="#1B1A1D" />
              <circle cx="0" cy="0" r="15" fill="#DF702A" />
              <line x1="-82" y1="0" x2="-46" y2="0" stroke="#1B1A1D" stroke-width="2.2" />
              <line x1="46" y1="0" x2="82" y2="0" stroke="#1B1A1D" stroke-width="2.2" />
              <line x1="0" y1="-82" x2="0" y2="-46" stroke="#1B1A1D" stroke-width="2.2" />
              <line x1="0" y1="46" x2="0" y2="82" stroke="#1B1A1D" stroke-width="2.2" />
              <!-- 4 tiny fiducial squares -->
              <rect x="-46" y="-46" width="6" height="6" fill="#1B1A1D" />
              <rect x="40" y="-46" width="6" height="6" fill="#1B1A1D" />
              <rect x="-46" y="40" width="6" height="6" fill="#1B1A1D" />
              <rect x="40" y="40" width="6" height="6" fill="#1B1A1D" />
            </g>
          </g>

          <!-- Floating mini metric badge inside plate -->
          <g id="card-badge" transform="translate(470 250)">
            <rect x="0" y="0" width="142" height="52" rx="6" fill="#1B1A1D" />
            <text x="16" y="22" font-family="JetBrains Mono, monospace" font-size="10.5" fill="#B6B2AB" letter-spacing="1.0">CONTRAST</text>
            <text x="16" y="41" font-family="JetBrains Mono, monospace" font-size="15.5" font-weight="700" fill="#FCFCFB">5.35:1 AA</text>
          </g>
        </svg>
      </div>
      <div class="card-swatches" id="card-swatches">
        <div class="swatch-pill">
          <div class="swatch-chip" style="background:#E7DECF;"></div>
          <div class="swatch-info">
            <div class="swatch-hex">#E7DECF</div>
            <div class="swatch-name">PARCHMENT</div>
          </div>
        </div>
        <div class="swatch-pill">
          <div class="swatch-chip" style="background:#1E1F24;"></div>
          <div class="swatch-info">
            <div class="swatch-hex">#1E1F24</div>
            <div class="swatch-name">OBSIDIAN</div>
          </div>
        </div>
        <div class="swatch-pill accent-swatch">
          <div class="swatch-chip"></div>
          <div class="swatch-info">
            <div class="swatch-hex">#DF702A</div>
            <div class="swatch-name">SIGNAL AMBER</div>
          </div>
        </div>
      </div>
    </div>

    <!-- Matte-black caption pill (safe zone y=85%) -->
    <div class="caption-pill-wrap">
      <div class="caption-pill" id="caption-pill">every great</div>
    </div>
  </section>

  <!-- ══════════ BEAT 2: OBSIDIAN DARK MODE ══════════ -->
  <section class="scene" id="scene-obsidian">
    <div class="drafting-grid-dark"></div>
    <div class="vignette-dark"></div>
    <div class="watermark-02">02</div>

    <div class="running-header" style="color: #8E8C93;">
      <div class="running-left">
        <span class="header-dot-amber"></span>
        <span style="color:#F0EBE3;font-weight:700;font-family:'Inter',sans-serif;letter-spacing:0.10em;">SIGNAL MONOGRAPH</span>
        <span>· SPEC 02</span>
      </div>
      <div>OBSIDIAN DESK / 48 KHZ</div>
    </div>
    <div class="header-rule-dark"></div>

    <!-- Phase 2A: Impact Slam + Telemetry Grid -->
    <div id="obs-telemetry-group">
      <div class="obs-left">
        <div class="mode-chip-dark" id="mode-chip-2">OBSIDIAN MODE · DISPATCH SPEC</div>
        <div class="slam-wrap">
          <h2 class="slam-title" id="slam-title">
            ONE<br /><span class="amber">SIGNAL.</span>
          </h2>
        </div>
        <div class="obs-rule">
          <div class="obs-rule-fill" id="obs-rule-fill"></div>
        </div>
        <div class="telemetry-stack">
          <div class="telem-card" id="tc-1">
            <div class="telem-val"><span id="val-lufs">-24.0</span> <span class="unit-amber">LUFS</span></div>
            <div class="telem-meta"><b>MASTER CEILING</b>TP ≤ -1.0 dBTP · 48 kHz</div>
          </div>
          <div class="telem-card" id="tc-2">
            <div class="telem-val"><span id="val-clips">00</span> <span class="unit-amber">CLIPS</span></div>
            <div class="telem-meta"><b>CORPUS DNA</b>12 CREATORS · 28.1 MIN</div>
          </div>
          <div class="telem-card" id="tc-3">
            <div class="telem-val">2.4s <span class="unit-amber">→</span> 0.6s</div>
            <div class="telem-meta"><b>HOOK PACE</b>BEAT CADENCE CURVE</div>
          </div>
        </div>
      </div>

      <div class="telem-panel" id="telem-panel">
        <div class="panel-top">
          <span>TELEMETRY · AUDIO + PACING</span>
          <span class="live-badge"><span class="header-dot-amber" style="width:7px;height:7px;"></span>LOCKED SYNC</span>
        </div>

        <svg id="telemetry-svg" viewBox="0 0 708 586" width="100%" height="586" xmlns="http://www.w3.org/2000/svg">
          <defs>
            <filter id="amber-glow" x="-30%" y="-30%" width="160%" height="160%">
              <feGaussianBlur stdDeviation="5" result="blur" />
              <feMerge>
                <feMergeNode in="blur" />
                <feMergeNode in="SourceGraphic" />
              </feMerge>
            </filter>
            <linearGradient id="area-grad" x1="0" y1="0" x2="0" y2="1">
              <stop offset="0%" stop-color="#DF702A" stop-opacity="0.34" />
              <stop offset="100%" stop-color="#DF702A" stop-opacity="0.00" />
            </linearGradient>
          </defs>

          <!-- Top minimal glowing node ring -->
          <g transform="translate(354 156)">
            <circle cx="0" cy="0" r="118" fill="none" stroke="#F0EBE3" stroke-opacity="0.08" stroke-width="1" stroke-dasharray="3 8" />
            <circle cx="0" cy="0" r="96" fill="none" stroke="#363841" stroke-width="11" />
            <circle id="ring-arc" cx="0" cy="0" r="96" fill="none" stroke="#DF702A" stroke-width="11" stroke-linecap="butt"
              transform="rotate(-90)" filter="url(#amber-glow)" />
            <!-- Fine radial ticks -->
            <g id="ring-ticks" stroke="#8E8C93" stroke-width="1.5" opacity="0.55"></g>
            <!-- Orbiting beacon node -->
            <circle id="ring-node" cx="0" cy="-96" r="8" fill="#FCFCFB" stroke="#DF702A" stroke-width="3.5" filter="url(#amber-glow)" />
            <!-- Center readout -->
            <text x="0" y="-12" text-anchor="middle" font-family="JetBrains Mono, monospace" font-size="11.5" fill="#8E8C93" letter-spacing="1.6">AUDIO BUS</text>
            <text id="ring-val" x="0" y="24" text-anchor="middle" font-family="JetBrains Mono, monospace" font-size="34" font-weight="700" fill="#F0EBE3">48 kHz</text>
            <text x="0" y="48" text-anchor="middle" font-family="JetBrains Mono, monospace" font-size="12" fill="#DF702A" letter-spacing="1.2">≤ -1.0 dBTP</text>
          </g>

          <!-- Subtle left/right telemetry side notes flanking the ring -->
          <g font-family="JetBrains Mono, monospace" font-size="11.5" fill="#8E8C93">
            <text x="16" y="138" letter-spacing="1.2">EASING</text>
            <text x="16" y="159" fill="#F0EBE3" font-size="13.5" font-weight="600">0.22, 1, 0.36, 1</text>
            <text x="16" y="182" fill="#8E8C93" font-size="11">SNAP CURVE</text>

            <text x="692" y="138" text-anchor="end" letter-spacing="1.2">BEAT BPM</text>
            <text x="692" y="159" text-anchor="end" fill="#F0EBE3" font-size="13.5" font-weight="600">117.0 BPM</text>
            <text x="692" y="182" text-anchor="end" fill="#8E8C93" font-size="11">PULSE BED</text>
          </g>

          <!-- Divider -->
          <line x1="16" y1="306" x2="692" y2="306" stroke="#F0EBE3" stroke-opacity="0.09" stroke-width="1" />
          <text x="16" y="334" font-family="JetBrains Mono, monospace" font-size="12" fill="#8E8C93" letter-spacing="1.3">LOUDNESS &amp; BEAT ENVELOPE</text>
          <text x="692" y="334" text-anchor="end" font-family="JetBrains Mono, monospace" font-size="12" fill="#DF702A" letter-spacing="1.2">TARGET -14.0 LUFS</text>

          <!-- Target threshold dashed line -->
          <line x1="16" y1="408" x2="692" y2="408" stroke="#DF702A" stroke-opacity="0.52" stroke-width="1.3" stroke-dasharray="6 6" />

          <!-- Bar chart container -->
          <g id="chart-bars"></g>

          <!-- Sparkline area & line -->
          <path id="spark-area" fill="url(#area-grad)" d="" />
          <path id="spark-line" fill="none" stroke="#DF702A" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" filter="url(#amber-glow)" d="" />
          <circle id="spark-dot" cx="0" cy="0" r="6" fill="#FCFCFB" stroke="#DF702A" stroke-width="3" opacity="0" />

          <!-- Baseline & x-axis ticks -->
          <line x1="16" y1="538" x2="692" y2="538" stroke="#F0EBE3" stroke-opacity="0.22" stroke-width="1.2" />
          <g font-family="JetBrains Mono, monospace" font-size="11.5" fill="#8E8C93">
            <text x="16" y="564">00.0s</text>
            <text x="184" y="564" text-anchor="middle">02.1s</text>
            <text x="354" y="564" text-anchor="middle">04.2s</text>
            <text x="524" y="564" text-anchor="middle">06.4s</text>
            <text x="692" y="564" text-anchor="end">08.6s</text>
          </g>
        </svg>
      </div>

      <!-- Dispatch bare floating caption -->
      <div class="caption-bare-wrap">
        <div class="caption-bare" id="caption-bare">one signal accent</div>
      </div>
    </div>

    <!-- Phase 2B: Minimal Brand Sign-Off -->
    <div id="obs-signoff">
      <div class="signoff-sparkle-box" id="sparkle-box">
        <svg viewBox="0 0 148 148" width="148" height="148">
          <defs>
            <filter id="sp-glow" x="-40%" y="-40%" width="180%" height="180%">
              <feGaussianBlur stdDeviation="8" result="b" />
              <feMerge>
                <feMergeNode in="b" />
                <feMergeNode in="SourceGraphic" />
              </feMerge>
            </filter>
          </defs>
          <g id="signoff-ring" stroke="#F0EBE3" stroke-opacity="0.22" stroke-width="1.2" fill="none">
            <circle cx="74" cy="74" r="56" stroke-dasharray="3 8" />
            <line x1="74" y1="6" x2="74" y2="20" />
            <line x1="74" y1="128" x2="74" y2="142" />
            <line x1="6" y1="74" x2="20" y2="74" />
            <line x1="128" y1="74" x2="142" y2="74" />
          </g>
          <!-- 4-point Signal Amber sparkle mark -->
          <path
            id="sparkle-star"
            d="M 74 16 C 77 52, 96 71, 132 74 C 96 77, 77 96, 74 132 C 71 96, 52 77, 16 74 C 52 71, 71 52, 74 16 Z"
            fill="#DF702A"
            filter="url(#sp-glow)"
          />
        </svg>
      </div>
      <div class="signoff-wordmark" id="signoff-wordmark">
        signal monograph<span class="dot">.</span>
      </div>
      <div class="signoff-rule" id="signoff-rule"></div>
      <div class="signoff-tagline" id="signoff-tagline">
        PARCHMENT &nbsp;↔&nbsp; OBSIDIAN &nbsp;·&nbsp; #DF702A &nbsp;·&nbsp; -14.0 LUFS
      </div>
      <div class="signoff-foot">DUAL-POLARITY EDITORIAL SYSTEM &nbsp;·&nbsp; VECTOR RENDERED</div>
    </div>
  </section>

  <!-- Leading edge accent beam for polarity wipe -->
  <div class="obsidian-edge-line" id="obsidian-edge-line"></div>

  <!-- Deterministic subtle film grain canvas -->
  <canvas id="grain-canvas" width="480" height="270"></canvas>
</div>

<script>
(() => {
  // ── Timing defaults (overridden by window.__TIMINGS__ if injected) ──
  const T = window.__TIMINGS__ || { duration_s: 8.6, cut_s: 4.2 };
  const CUT = T.cut_s || 4.2;

  // ── Deterministic cubic-bezier solver (zero Math.random!) ───────────
  function cubicBezier(x1, y1, x2, y2) {
    const cx = 3 * x1;
    const bx = 3 * (x2 - x1) - cx;
    const ax = 1 - cx - bx;
    const cy = 3 * y1;
    const by = 3 * (y2 - y1) - cy;
    const ay = 1 - cy - by;
    function sampleX(t) { return ((ax * t + bx) * t + cx) * t; }
    function sampleY(t) { return ((ay * t + by) * t + cy) * t; }
    function derivX(t) { return (3 * ax * t + 2 * bx) * t + cx; }
    return (x) => {
      if (x <= 0) return 0;
      if (x >= 1) return 1;
      let t = x;
      for (let i = 0; i < 6; i++) {
        const dx = sampleX(t) - x;
        const d = derivX(t);
        if (Math.abs(d) < 1e-6) break;
        t -= dx / d;
      }
      t = Math.max(0, Math.min(1, t));
      return sampleY(t);
    };
  }

  const easeOut = cubicBezier(0.22, 1, 0.36, 1);  // Signal Monograph primary arrival
  const easeSnap = cubicBezier(0.7, 0, 0.2, 1);   // Signal Monograph UI / highlighter snap

  function clamp01(v) { return v < 0 ? 0 : (v > 1 ? 1 : v); }
  function seg(t, a, b) { return clamp01((t - a) / (b - a)); }
  function lerp(a, b, p) { return a + (b - a) * p; }

  // ── Seeded film grain generator (low-res upscaled crisp tactile texture) ──
  const grainCanvas = document.getElementById("grain-canvas");
  const gctx = grainCanvas.getContext("2d");
  const gImg = gctx.createImageData(grainCanvas.width, grainCanvas.height);

  function renderGrain(seedIdx) {
    let s = (seedIdx * 1103515245 + 12345) >>> 0;
    const data = gImg.data;
    for (let i = 0; i < data.length; i += 4) {
      s = (Math.imul(s, 1664525) + 1013904223) >>> 0;
      const v = (s >>> 24) & 255;
      data[i] = v;
      data[i + 1] = v;
      data[i + 2] = v;
      data[i + 3] = 28;
    }
    gctx.putImageData(gImg, 0, 0);
  }

  // ── Build static SVG tick marks & telemetry bars/sparkline once ─────
  const ringTicks = document.getElementById("ring-ticks");
  for (let i = 0; i < 24; i++) {
    const ang = (i / 24) * Math.PI * 2;
    const r0 = i % 6 === 0 ? 111 : 114;
    const r1 = 123;
    const ln = document.createElementNS("http://www.w3.org/2000/svg", "line");
    ln.setAttribute("x1", (Math.cos(ang) * r0).toFixed(2));
    ln.setAttribute("y1", (Math.sin(ang) * r0).toFixed(2));
    ln.setAttribute("x2", (Math.cos(ang) * r1).toFixed(2));
    ln.setAttribute("y2", (Math.sin(ang) * r1).toFixed(2));
    ringTicks.appendChild(ln);
  }

  const BAR_COUNT = 22;
  const BAR_VALS = [
    0.26, 0.42, 0.36, 0.58, 0.48, 0.72, 0.61, 0.79,
    0.55, 0.68, 0.86, 0.64, 0.44, 0.92, 0.74, 0.83,
    0.69, 0.77, 0.61, 0.52, 0.46, 0.38
  ];
  const chartBarsG = document.getElementById("chart-bars");
  const barEls = [];
  const barBaseY = 538;
  const barMaxH = 166;
  const xStart = 24;
  const xEnd = 684;
  const stepX = (xEnd - xStart) / (BAR_COUNT - 1);

  const pts = [];
  for (let i = 0; i < BAR_COUNT; i++) {
    const cx = xStart + i * stepX;
    const rect = document.createElementNS("http://www.w3.org/2000/svg", "rect");
    rect.setAttribute("x", (cx - 8).toFixed(1));
    rect.setAttribute("width", "16");
    rect.setAttribute("rx", "3");
    rect.setAttribute("fill", i === 13 || i === 10 ? "#DF702A" : "#3A3C46");
    chartBarsG.appendChild(rect);
    barEls.push({ el: rect, x: cx, target: BAR_VALS[i] });
    pts.push({ x: cx, y: barBaseY - BAR_VALS[i] * barMaxH * 0.92 });
  }

  // Smooth monotone-ish polyline path for sparkline
  function buildSparkPath(points, limitFrac) {
    if (limitFrac <= 0.01) return { line: "", area: "", head: points[0] };
    const maxIdx = limitFrac * (points.length - 1);
    const full = Math.floor(maxIdx);
    const frac = maxIdx - full;
    const list = points.slice(0, full + 1);
    if (full < points.length - 1 && frac > 0) {
      const p0 = points[full];
      const p1 = points[full + 1];
      list.push({ x: lerp(p0.x, p1.x, frac), y: lerp(p0.y, p1.y, frac) });
    }
    let d = `M ${list[0].x.toFixed(1)} ${list[0].y.toFixed(1)}`;
    for (let i = 1; i < list.length; i++) {
      const prev = list[i - 1];
      const curr = list[i];
      const mx = (prev.x + curr.x) * 0.5;
      d += ` C ${mx.toFixed(1)} ${prev.y.toFixed(1)}, ${mx.toFixed(1)} ${curr.y.toFixed(1)}, ${curr.x.toFixed(1)} ${curr.y.toFixed(1)}`;
    }
    const head = list[list.length - 1];
    const area = `${d} L ${head.x.toFixed(1)} ${barBaseY} L ${list[0].x.toFixed(1)} ${barBaseY} Z`;
    return { line: d, area, head };
  }

  const connMaskPath = document.getElementById("conn-mask-path");
  const connLen = connMaskPath.getTotalLength();
  connMaskPath.style.strokeDasharray = `${connLen}`;

  const ringArc = document.getElementById("ring-arc");
  const ringCirc = 2 * Math.PI * 96;
  ringArc.style.strokeDasharray = `${ringCirc}`;

  // ── Cached DOM refs ─────────────────────────────────────────────────
  const goboLayer = document.getElementById("gobo-layer");
  const wm01 = document.getElementById("wm-01");
  const modeChip1 = document.getElementById("mode-chip-1");
  const hl1 = document.getElementById("hl-1");
  const hl2 = document.getElementById("hl-2");
  const highlighterBar = document.getElementById("highlighter-bar");
  const parchmentSub = document.getElementById("parchment-sub");
  const specBarFill = document.getElementById("spec-bar-fill");
  const specMetaRow = document.getElementById("spec-meta-row");
  const connPath = document.getElementById("conn-path");
  const connStart = document.getElementById("conn-start");
  const connEndRing = document.getElementById("conn-end-ring");
  const connEndDot = document.getElementById("conn-end-dot");
  const editorialCard = document.getElementById("editorial-card");
  const discEmblem = document.getElementById("disc-emblem");
  const cardBadge = document.getElementById("card-badge");
  const cardSwatches = document.getElementById("card-swatches");
  const captionPill = document.getElementById("caption-pill");
  const sceneParchment = document.getElementById("scene-parchment");

  const sceneObsidian = document.getElementById("scene-obsidian");
  const obsEdge = document.getElementById("obsidian-edge-line");
  const obsTelemGroup = document.getElementById("obs-telemetry-group");
  const modeChip2 = document.getElementById("mode-chip-2");
  const slamTitle = document.getElementById("slam-title");
  const obsRuleFill = document.getElementById("obs-rule-fill");
  const tc1 = document.getElementById("tc-1");
  const tc2 = document.getElementById("tc-2");
  const tc3 = document.getElementById("tc-3");
  const valLufs = document.getElementById("val-lufs");
  const valClips = document.getElementById("val-clips");
  const telemPanel = document.getElementById("telem-panel");
  const ringNode = document.getElementById("ring-node");
  const sparkArea = document.getElementById("spark-area");
  const sparkLine = document.getElementById("spark-line");
  const sparkDot = document.getElementById("spark-dot");
  const captionBare = document.getElementById("caption-bare");

  const obsSignoff = document.getElementById("obs-signoff");
  const sparkleStar = document.getElementById("sparkle-star");
  const signoffRing = document.getElementById("signoff-ring");
  const signoffWordmark = document.getElementById("signoff-wordmark");
  const signoffRule = document.getElementById("signoff-rule");
  const signoffTagline = document.getElementById("signoff-tagline");

  // ── Pure deterministic renderFrame(t) ───────────────────────────────
  window.renderFrame = function renderFrame(rawT) {
    const t = Math.max(0, Math.min(T.duration_s || 8.6, rawT));

    // Subtle film grain refreshed deterministically at 12 Hz
    renderGrain(Math.floor(t * 12));

    // ── BEAT 1: PARCHMENT (0.0s -> ~4.45s) ──────────────────────────
    const goboDrift = lerp(0, 48, t / 4.5);
    goboLayer.style.transform = `translate3d(${goboDrift.toFixed(1)}px, ${(goboDrift * 0.35).toFixed(1)}px, 0) rotate(-23deg)`;
    wm01.style.transform = `translate3d(${lerp(-18, 12, easeOut(seg(t, 0, 4.2))).toFixed(1)}px, 0, 0)`;

    const pChip = easeOut(seg(t, 0.08, 0.56));
    modeChip1.style.opacity = pChip.toFixed(3);
    modeChip1.style.transform = `translateY(${lerp(18, 0, pChip).toFixed(1)}px)`;

    const pHl1 = easeOut(seg(t, 0.22, 0.80));
    hl1.style.opacity = pHl1.toFixed(3);
    hl1.style.transform = `translateY(${lerp(32, 0, pHl1).toFixed(1)}px)`;

    const pHl2 = easeOut(seg(t, 0.58, 1.15));
    hl2.style.opacity = pHl2.toFixed(3);
    hl2.style.transform = `translateY(${lerp(28, 0, pHl2).toFixed(1)}px)`;

    // Signature #DF702A highlighter marker wipe L->R behind dark ink
    const pWipe = easeSnap(seg(t, 1.38, 1.98));
    highlighterBar.style.transform = `scaleX(${pWipe.toFixed(4)}) rotate(-0.35deg)`;

    const pSub = easeOut(seg(t, 1.05, 1.65));
    parchmentSub.style.opacity = pSub.toFixed(3);
    parchmentSub.style.transform = `translateY(${lerp(18, 0, pSub).toFixed(1)}px)`;

    specBarFill.style.transform = `scaleX(${easeOut(seg(t, 1.25, 2.35)).toFixed(4)})`;
    const pMeta = easeOut(seg(t, 1.55, 2.25));
    specMetaRow.style.opacity = pMeta.toFixed(3);

    // Floating editorial card arrival + gentle tilt settle + continuous micro-drift
    const pCard = easeOut(seg(t, 0.42, 1.24));
    const cardTilt = lerp(-4.2, -1.0, pCard) + Math.sin(t * 1.1) * 0.28;
    const cardY = lerp(56, 0, pCard) + Math.cos(t * 0.95) * 4.5;
    editorialCard.style.opacity = pCard.toFixed(3);
    editorialCard.style.transform = `translate3d(0, ${cardY.toFixed(1)}px, 0) rotate(${cardTilt.toFixed(2)}deg) scale(${lerp(0.95, 1.0, pCard).toFixed(4)})`;

    // Rotate subtle reticle emblem inside Signal Disc
    discEmblem.setAttribute("transform", `rotate(${(t * 11).toFixed(2)})`);
    const pBadge = easeOut(seg(t, 2.15, 2.65));
    cardBadge.setAttribute("opacity", pBadge.toFixed(3));
    cardBadge.setAttribute("transform", `translate(470 ${(250 + lerp(16, 0, pBadge)).toFixed(1)})`);

    const pSw = easeOut(seg(t, 2.40, 2.95));
    cardSwatches.style.opacity = pSw.toFixed(3);
    cardSwatches.style.transform = `translateY(${lerp(14, 0, pSw).toFixed(1)}px)`;

    // Dashed orthogonal connector path draw (1.66s -> 2.22s)
    const pConn = easeSnap(seg(t, 1.66, 2.22));
    connMaskPath.style.strokeDashoffset = `${(connLen * (1 - pConn)).toFixed(1)}`;
    connPath.setAttribute("opacity", pConn > 0.01 ? "0.90" : "0");
    connStart.setAttribute("opacity", easeOut(seg(t, 1.56, 1.78)).toFixed(3));
    const pEnd = easeOut(seg(t, 2.10, 2.40));
    connEndRing.setAttribute("opacity", pEnd.toFixed(3));
    connEndDot.setAttribute("opacity", pEnd.toFixed(3));

    // Parchment subtle exit pull as Obsidian wipes in
    const pTrans = easeOut(seg(t, CUT - 0.14, CUT + 0.28));
    sceneParchment.style.transform = `scale(${lerp(1.0, 0.968, pTrans).toFixed(4)}) translateX(${lerp(0, -48, pTrans).toFixed(1)}px)`;

    // Beat 1 matte-black caption pill (strictly 1-3 words per beat)
    let capText = "every great";
    let capStart = 0.24;
    if (t >= 2.92) { capText = "vector type"; capStart = 2.92; }
    else if (t >= 2.16) { capText = "tactile grid"; capStart = 2.16; }
    else if (t >= 1.24) { capText = "starts on paper"; capStart = 1.24; }
    else if (t >= 0.72) { capText = "explainer"; capStart = 0.72; }
    captionPill.textContent = capText;
    const pCapIn = easeOut(seg(t, capStart, capStart + 0.18));
    const pCapOut = 1 - seg(t, CUT - 0.16, CUT);
    captionPill.style.opacity = (pCapIn * pCapOut).toFixed(3);
    captionPill.style.transform = `translateY(${lerp(8, 0, pCapIn).toFixed(1)}px)`;

    // ── POLARITY TRANSITION CURTAIN (4.06s -> 4.48s) ───────────────
    const wipeLeftPct = (1 - pTrans) * 100;
    sceneObsidian.style.clipPath = `inset(0 0 0 ${wipeLeftPct.toFixed(3)}%)`;
    const edgeX = (wipeLeftPct / 100) * 1920;
    obsEdge.style.left = `${edgeX.toFixed(1)}px`;
    obsEdge.style.opacity = (pTrans > 0.01 && pTrans < 0.985) ? "1" : "0";

    // ── BEAT 2: OBSIDIAN TELEMETRY (4.20s -> 6.85s) ─────────────────
    const pExit2A = easeOut(seg(t, 6.58, 6.96));
    obsTelemGroup.style.opacity = (1 - pExit2A).toFixed(3);
    obsTelemGroup.style.transform = `translateY(${lerp(0, -24, pExit2A).toFixed(1)}px) scale(${lerp(1.0, 0.972, pExit2A).toFixed(4)})`;

    const pChip2 = easeOut(seg(t, CUT + 0.08, CUT + 0.42));
    modeChip2.style.opacity = pChip2.toFixed(3);

    const pSlam = easeOut(seg(t, CUT + 0.06, CUT + 0.46));
    slamTitle.style.opacity = pSlam.toFixed(3);
    slamTitle.style.transform = `translateY(${lerp(42, 0, pSlam).toFixed(1)}px) scale(${lerp(1.08, 1.0, pSlam).toFixed(4)})`;
    obsRuleFill.style.transform = `scaleX(${easeSnap(seg(t, CUT + 0.25, CUT + 0.85)).toFixed(4)})`;

    // Staggered telemetry cards + live counters
    [
      [tc1, 0.34],
      [tc2, 0.62],
      [tc3, 0.90],
    ].forEach(([el, off]) => {
      const p = easeOut(seg(t, CUT + off, CUT + off + 0.42));
      el.style.opacity = p.toFixed(3);
      el.style.transform = `translateX(${lerp(-28, 0, p).toFixed(1)}px)`;
    });

    const pLufs = easeOut(seg(t, CUT + 0.28, CUT + 1.02));
    valLufs.textContent = lerp(-24.0, -14.0, pLufs).toFixed(1);
    const pClips = easeOut(seg(t, CUT + 0.48, CUT + 1.08));
    valClips.textContent = String(Math.round(lerp(0, 30, pClips))).padStart(2, "0");

    // Right panel arrival
    const pPanel = easeOut(seg(t, CUT + 0.14, CUT + 0.64));
    telemPanel.style.opacity = pPanel.toFixed(3);
    telemPanel.style.transform = `translateY(${lerp(36, 0, pPanel).toFixed(1)}px) scale(${lerp(0.96, 1.0, pPanel).toFixed(4)})`;

    // Glowing node ring progress sweep
    const pRing = easeOut(seg(t, CUT + 0.26, CUT + 1.85));
    const arcFrac = lerp(0.0, 0.84, pRing);
    ringArc.style.strokeDashoffset = `${(ringCirc * (1 - arcFrac)).toFixed(2)}`;
    const nodeAng = -Math.PI / 2 + arcFrac * Math.PI * 2;
    ringNode.setAttribute("cx", (Math.cos(nodeAng) * 96).toFixed(2));
    ringNode.setAttribute("cy", (Math.sin(nodeAng) * 96).toFixed(2));
    ringNode.setAttribute("opacity", pRing > 0.02 ? "1" : "0");

    // Animated bar chart + #DF702A sparkline
    for (let i = 0; i < barEls.length; i++) {
      const b = barEls[i];
      const delay = 0.28 + (i / barEls.length) * 0.92;
      const pb = easeOut(seg(t, CUT + delay, CUT + delay + 0.45));
      const pulse = 1.0 + Math.sin(t * 4.5 + i * 0.65) * 0.045;
      const h = Math.max(2, b.target * barMaxH * pb * pulse);
      b.el.setAttribute("y", (barBaseY - h).toFixed(1));
      b.el.setAttribute("height", h.toFixed(1));
    }

    const pSpark = easeOut(seg(t, CUT + 0.42, CUT + 2.02));
    const sp = buildSparkPath(pts, pSpark);
    sparkLine.setAttribute("d", sp.line);
    sparkArea.setAttribute("d", sp.area);
    if (pSpark > 0.03) {
      sparkDot.setAttribute("cx", sp.head.x.toFixed(1));
      sparkDot.setAttribute("cy", sp.head.y.toFixed(1));
      sparkDot.setAttribute("opacity", "1");
    } else {
      sparkDot.setAttribute("opacity", "0");
    }

    // Dispatch bare floating caption (no box)
    let bareTxt = "one signal accent";
    let bareStart = CUT + 0.06;
    if (t >= 5.75) { bareTxt = "locked to −14"; bareStart = 5.75; }
    else if (t >= 5.02) { bareTxt = "obsidian contrast"; bareStart = 5.02; }
    captionBare.textContent = bareTxt;
    const pBare = easeOut(seg(t, bareStart, bareStart + 0.16));
    captionBare.style.opacity = (pBare * (1 - pExit2A)).toFixed(3);
    captionBare.style.transform = `translateY(${lerp(8, 0, pBare).toFixed(1)}px)`;

    // ── PHASE 2B: MINIMAL BRAND SIGN-OFF (6.72s -> 8.60s) ───────────
    const pSign = easeOut(seg(t, 6.72, 7.18));
    obsSignoff.style.opacity = pSign.toFixed(3);
    const spPop = easeOut(seg(t, 6.80, 7.28));
    sparkleStar.setAttribute("transform",
      `translate(74 74) rotate(${lerp(-24, 0, spPop).toFixed(2)}) scale(${lerp(0.32, 1.0 + Math.sin(seg(t, 7.28, 8.60) * Math.PI) * 0.04, spPop).toFixed(4)}) translate(-74 -74)`
    );
    signoffRing.setAttribute("transform", `rotate(${((t - 6.72) * 18).toFixed(2)} 74 74)`);
    signoffWordmark.style.transform = `translateY(${lerp(24, 0, easeOut(seg(t, 6.88, 7.36))).toFixed(1)}px)`;
    signoffRule.style.transform = `scaleX(${easeSnap(seg(t, 7.08, 7.56)).toFixed(4)})`;
    signoffTagline.style.opacity = easeOut(seg(t, 7.20, 7.62)).toFixed(3);
  };

  // Expose synchronous ready helper for Playwright
  window.__verifyFonts = async () => {
    await document.fonts.ready;
    const loaded = [];
    for (const f of document.fonts) {
      if (f.status === "loaded") loaded.push(`${f.family}:${f.weight}:${f.style}`);
    }
    return [...new Set(loaded)];
  };

  // Render initial frame at t=0 for interactive preview
  window.renderFrame(0);
})();
</script>
</body>
</html>
__SM_EOF_21_4D691F5075__

write_if_changed "$USER_HOME/.local/share/signal-monograph/media/README.md" "0644" <<'__SM_EOF_22_261C21EBD9__'
# Signal Monograph — Local Media Cache

Reusable cache and provenance ledger for stock photography, archival video clips, Nano Banana (`generate_image`) stills, and aspect-matched graded B-roll clips used by the **Signal Monograph v2** video pipeline.

## Directory Layout

| Path | Purpose |
|---|---|
| `raw/images/` | Downloaded free-license stock photos & archival scans (Wikimedia Commons, NASA, Internet Archive, or optional Pexels/Pixabay/Unsplash). |
| `raw/videos/` | Downloaded free-license stock & archival video clips (`.mp4`, `.webm`, `.ogv`). |
| `generated/` | Bespoke **zero-baked-text** stills produced via Nano Banana (`generate_image`) when free stock cannot fulfill a beat. |
| `prepped/` | Native full-bleed, letterbox-free, graded B-roll MP4 clips generated by `fetch_stock.py prep-video` or `fetch_stock.py animate-still`. |
| `manifests/` | Saved JSON search manifests (`fetch_stock.py search --save-results ...`). |
| `CREDITS.json` | Canonical SHA-256 deduplication and licensing ledger (source URL, author, license, dimensions, derivation links). |

## Quick Commands

```bash
# Search free open sources (no API keys required)
/home/antigravity/.agents/skills/signal-monograph/scripts/fetch_stock.py search \
  "apollo earthrise" --type image --source all --limit 5 \
  --save-results /home/antigravity/.local/share/signal-monograph/media/manifests/earth.json

# Download top match into raw/ and update CREDITS.json
/home/antigravity/.agents/skills/signal-monograph/scripts/fetch_stock.py download \
  --from-results /home/antigravity/.local/share/signal-monograph/media/manifests/earth.json \
  --index 0

# Grade & crop a stock video to native 16:9 (zero black letterbox bars)
/home/antigravity/.agents/skills/signal-monograph/scripts/fetch_stock.py prep-video \
  raw/videos/sample.mp4 -o prepped/sample_dispatch.mp4 \
  --aspect 16:9 --fps 30 --duration 4.0 --grade dispatch --vignette

# Turn any photo or Nano Banana PNG into smooth cinematic B-roll
/home/antigravity/.agents/skills/signal-monograph/scripts/fetch_stock.py animate-still \
  generated/hero_plate.png -o prepped/hero_plate_kb.mp4 \
  --aspect 16:9 --duration 3.5 --move dolly-in --grade parchment --vignette

# Verify cache integrity & provenance ledger
/home/antigravity/.agents/skills/signal-monograph/scripts/fetch_stock.py credits --verify
```

## Rules

- Every asset used in a published video must have an entry in `CREDITS.json` (either in this global cache or a project-local `media/CREDITS.json`).
- **Never** cache watermarked stock-preview images, screen-recorded chrome, or AI stills containing baked-in text/typos.
- Run `fetch_stock.py credits --verify` to confirm SHA-256 integrity before final renders.
- Large temporary raw downloads can be cleared safely once prepped project clips are verified; keep `CREDITS.json` up to date.

See `/home/antigravity/.agents/skills/signal-monograph/references/media-and-sourcing.md` for full sourcing waterfall, Nano Banana prompt guidelines, and compositing recipes.
__SM_EOF_22_261C21EBD9__

if [[ ! -f "$USER_HOME/.local/share/signal-monograph/audio/CREDITS.md" ]]; then
write_if_changed "$USER_HOME/.local/share/signal-monograph/audio/CREDITS.md" "0644" <<'__SM_EOF_23_EB5B720791__'
# Signal Monograph — Audio Asset Pack Credits & Provenance

**Location:** `/home/antigravity/.local/share/signal-monograph/audio/`  
**Format:** `48 kHz` · Stereo (`2 ch`) · `pcm_s24le` WAV  
**Generator:** [`build_audio_assets.py`](file:///home/antigravity/.agents/skills/signal-monograph/scripts/build_audio_assets.py) (deterministic seed: `20260417`)  
**Machine-Readable Index:** [`manifest.json`](file:///home/antigravity/.local/share/signal-monograph/audio/manifest.json) (includes exact `ffprobe`, `ebur128`, RMS, peak dBFS, loop-seam delta, and SHA-256 per file)

---

## 1. Provenance Summary (100% Transparent)

| Category | Count | Provenance | License |
|---|---|---|---|
| **BGM Loops (`bgm/`)** | `3` | **Synthesized / procedural** multi-layer studio compositions (built offline via NumPy/SciPy in `build_audio_assets.py`) | CC0-1.0 / Self-generated |
| **Core SFX / Foley (`sfx/`)** | `18` | **Synthesized / procedural** multi-layer editorial Foley cues (built offline via NumPy/SciPy in `build_audio_assets.py`) | CC0-1.0 / Self-generated |
| **Real Recordings (`sfx/cc0_*.wav`)** | `2` | **Downloaded real-world recordings** from Wikimedia Commons (no login/CAPTCHA, verified Public Domain / CC0) | Public Domain / CC0 1.0 |
| **Total** | **`23`** | All verified `48 kHz`, stereo, `pcm_s24le`, non-silent | Free for commercial & editorial use |

> **Honesty note:** No copyrighted music, scraped YouTube rips, watermarked stock previews, or unverified "royalty-free" packs are included. All 3 BGM beds and 18 core SFX cues are **procedural/synthesized** multi-layer audio created deterministically by `build_audio_assets.py` (so offline rebuilds always succeed identically). The 2 `cc0_*.wav` files are genuine real-world camera shutter recordings sourced from Wikimedia Commons under explicit Public Domain / CC0 1.0 dedications.

---

## 2. Real External Recordings (Wikimedia Commons — Public Domain / CC0)

### `sfx/cc0_holga_shutter.wav`
- **Source Title:** `File:Holga shuttersound.ogg`
- **Source Page:** https://commons.wikimedia.org/wiki/File:Holga_shuttersound.ogg
- **Direct File:** https://upload.wikimedia.org/wikipedia/commons/e/ec/Holga_shuttersound.ogg
- **Author:** `nl:User:Doitashimashite` (Wikimedia Commons)
- **License:** Public Domain (explicit creator dedication, recorded September 19, 2006)
- **Processing:** Converted from OGG to `48 kHz` stereo `pcm_s24le` WAV, silence-trimmed (`-46 dBFS`), gentle edge fades, peak-normalized to `-1.5 dBFS`. (Authentic double-click Holga 120S mechanical shutter, `1.740 s`.)

### `sfx/cc0_slr_burst.wav`
- **Source Title:** `File:Auslösegeräusch SLR Serienaufnahme mit AF Schärfepriorität.ogg`
- **Source Page:** https://commons.wikimedia.org/wiki/File:Ausl%C3%B6seger%C3%A4usch_SLR_Serienaufnahme_mit_AF_Sch%C3%A4rfepriorit%C3%A4t.ogg
- **Direct File:** https://upload.wikimedia.org/wikipedia/commons/b/b9/Ausl%C3%B6seger%C3%A4usch_SLR_Serienaufnahme_mit_AF_Sch%C3%A4rfepriorit%C3%A4t.ogg
- **Author:** `User:Smial` (Wikimedia Commons)
- **License:** CC0 1.0 Universal (Public Domain Dedication)
- **Processing:** Converted from OGG to `48 kHz` stereo `pcm_s24le` WAV, trimmed to first `1.85 s` with `-46 dBFS` edge trim & `60 ms` fade-out, peak-normalized to `-1.5 dBFS`. (Authentic DSLR continuous-burst strobe clicks, `1.755 s`, ideal for `dispatch` strobe montages.)

---

## 3. Procedural / Synthesized Assets (Deterministic Seed `20260417`)

### Loopable BGM Beds (`bgm/`)
All 3 BGM beds are rendered over exact integer musical bar counts with circular convolution reverb, circular ping-pong delay, circular master-bus filtering (`HPF` + `-3 dB` VO presence pocket around `2.7–2.9 kHz` + warm `LPF`), subtle tape saturation, and `-3.0 dBFS` peak normalization:

| File | Sub-mode | BPM | Bars / Duration | Key / Progression | Loop Seam Delta | Spectral Centroid |
|---|---|---|---|---|---|---|
| `parchment_pulse_117bpm.wav` | `parchment` | `117.0` | `16` bars (`32.821 s`) | `Dm9 → Bbmaj7 → Fmaj9 → C6/9` | `0.00319` | `1879.5 Hz` |
| `dispatch_tension_124bpm.wav` | `dispatch` | `124.0` | `16` bars (`30.968 s`) | `Cm → Abmaj7 → Fm9 → G7sus4` | `0.00080` | `1224.4 Hz` |
| `dossier_noir_92bpm.wav` | `dossier` | `92.0` | `12` bars (`31.304 s`) | `Em9 → Cmaj7 → Am9 → B7b9` | `0.00102` | `643.2 Hz` |

### Core SFX / Foley Cues (`sfx/`) — 18 Synthesized Files
Generated offline via deterministic NumPy/SciPy synthesis (`pcm_s24le`, `48 kHz`, stereo):
`whoosh_fast.wav`, `whoosh_soft.wav`, `whip_pan.wav`, `paper_flip.wav`, `paper_slide.wav`, `marker_wipe.wav`, `camera_shutter.wav`, `stamp_slam.wav`, `sub_drop.wav`, `impact_boom.wav`, `riser_2s.wav`, `riser_4s.wav`, `glitch_short.wav`, `typewriter_tick.wav`, `data_tick.wav`, `ui_pop.wav`, `radar_ping.wav`, `film_gate.wav`.

---

## 4. Rebuilding From Scratch

```bash
# Offline deterministic build (3 BGM + 18 SFX) + ffprobe/ebur128 manifest verification:
/home/antigravity/.local/share/video-tools-venv/bin/python \
  /home/antigravity/.agents/skills/signal-monograph/scripts/build_audio_assets.py \
  --verify

# Online build including the 2 verified Wikimedia Commons PD/CC0 shutter recordings:
/home/antigravity/.local/share/video-tools-venv/bin/python \
  /home/antigravity/.agents/skills/signal-monograph/scripts/build_audio_assets.py \
  --fetch-cc0 --verify
```
__SM_EOF_23_EB5B720791__
else
  UNCHANGED_COUNT=$((UNCHANGED_COUNT + 1))
fi

echo "[6/7] Persistent files OK (updated: $SYNCED_COUNT, unchanged: $UNCHANGED_COUNT)"

# ── 7. Verify/restore Signal Monograph v2 audio pack (never clobbers valid) ──
# Preserves existing media/CREDITS.json untouched; never overwrites a valid pack.
audio_ok=0
if [[ -f "$AUDIO_DIR/manifest.json" ]]; then
  if "$VENV_DIR/bin/python" "$SKILL_DIR/scripts/build_audio_assets.py" \
       --out-dir "$AUDIO_DIR" --verify-only >/dev/null 2>&1; then
    audio_ok=1
  fi
fi

if (( audio_ok == 0 )); then
  echo "[7/7] Restoring Signal Monograph v2 audio pack at $AUDIO_DIR ..."
  if ! "$VENV_DIR/bin/python" "$SKILL_DIR/scripts/build_audio_assets.py" \
       --out-dir "$AUDIO_DIR" --fetch-cc0 --verify; then
    echo "  ! CC0 fetch unavailable; falling back to offline audio pack build ..."
    "$VENV_DIR/bin/python" "$SKILL_DIR/scripts/build_audio_assets.py" \
      --out-dir "$AUDIO_DIR" --verify
  fi
else
  audio_count="$("$VENV_DIR/bin/python" -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d.get("counts",{}).get("total",0))' "$AUDIO_DIR/manifest.json" 2>/dev/null || echo 'ok')"
  echo "[7/7] Audio pack OK ($audio_count assets verified via --verify-only; untouched)"
fi

# Final crisp summary (does NOT re-render test.mp4 on boot; run demo/build.sh on demand).
demo_state="absent (run $STYLE_DIR/demo/build.sh to render)"
if [[ -s "$STYLE_DIR/test.mp4" && -s "$STYLE_DIR/test.jpg" ]]; then
  demo_state="present (test.mp4 + test.jpg intact)"
fi
audio_summary="$("$VENV_DIR/bin/python" -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d.get("counts",{}).get("total",0))' "$AUDIO_DIR/manifest.json" 2>/dev/null || echo '?')"
credits_state="absent"
if [[ -f "$MEDIA_DIR/CREDITS.json" ]]; then
  credits_state="present (preserved)"
fi
echo "✓ Signal Monograph v2 ready | ffmpeg=$("$FFMPEG_BIN" -version | head -n1 | awk '{print $3}') | venv=ok | fonts=17/17 | lemo-opuscar=ok | explainer-video=ok | skill=ok | scripts=ok | audio=${audio_summary} | media-credits=${credits_state} | AGENTS.md=ok | lemo-my-styles=ok | demo=$demo_state"
