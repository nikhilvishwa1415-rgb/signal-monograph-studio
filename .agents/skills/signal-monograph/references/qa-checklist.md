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
