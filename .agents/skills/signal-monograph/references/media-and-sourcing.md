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
