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
