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
