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
