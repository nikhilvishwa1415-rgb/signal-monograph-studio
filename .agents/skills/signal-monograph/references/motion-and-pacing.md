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
