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
