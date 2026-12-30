# Workspace Rules — Default Video House Style

## Default Video Style: Signal Monograph v3 — Creator Edit Grammar (`saasflash` PRIMARY)

For **every** video creation, explainer, reel, Short, documentary, promo, or motion-graphics request in this workspace:

1. **Activate `signal-monograph` (v3.0.0) + Remotion skills first:**
   - `/home/antigravity/.agents/skills/signal-monograph/SKILL.md`
   - `/home/antigravity/.agents/skills/remotion-best-practices/SKILL.md`
   - `/home/antigravity/.agents/skills/cinematic-camera/SKILL.md`
   - `/home/antigravity/.agents/skills/motion-graphics/SKILL.md`
   - `/home/antigravity/.agents/skills/article-highlights/SKILL.md`
2. **EXACT 7-Creator Target Grammar (NEVER substitute other styles!):**
   - **PRIMARY (70% weight): `saasflash`** — Clean warm cream canvas (`#EFE9DB` / `#F6F0E6`, **75–90% open negative space**, gobo window shadows, solid `#DF702A` orange circle disc behind B&W cutouts, glossy circular icon/portrait badges + dashed orthogonal connectors, tilted macro article excerpts with imperfect hand-drawn orange marker swipes behind bold dark headlines, clean orange bar/coin stacks, pie wedges) **alternating seamlessly with** moody full-bleed 35mm-graded real video/photos carrying **bare spaced-out lowercase `Inter` words** (`takes   all   the   credits`), **pure black `#040406` intertitle cards** (`Let me explain.`), **glowing warm-amber hero words** (`Ecosystem.`), and a minimal **4-point `#DF702A` sparkle closer**.
   - **Secondary Accent Creators (30% weight, blended tastefully):**
     - **`metromedia.house`** — Fast `16:9` archival/footage cuts, bare centered white tight `Inter`, glowing centered numerals, 3-up/4-up splits, tight overlapping founder cutout mashups, pure white 1-word reset flashes.
     - **`itswylvo`** — Crisp broadsheet newspaper macro cuts, clean white waffle-dot grid comparisons (`184/100` vs `9/100`), bright flash wipes, punchy dark-void hero objects.
     - **`earn.edits`** — Restrained `#EEE22A` muted yellow marker swipe on tilted real press pages, crisp monochrome-to-white portrait pairs (*NO AE marketplace outros*).
     - **`usvchq`** — Museum monochrome archival film + pure warm-white vignette intertitles with **wide-spaced lowercase `Inter` + solid black square cursor `█`**.
     - **`dopemotionzone`** — Rapid real trading-floor / rocket / office hyper-montage bursts (`0.3–0.6 s`), glowing centered white numerals (`$1.5B`, `350`).
     - **`orgn.media`** — Centered bold white bloom keyword (`forever`, `answer`) over CRT/archival footage, clean pure-black breath cuts, crisp light dot-grid UI card with single `#DF702A` pill.
3. **HARD BANS (NEVER DO THESE BY DEFAULT!):**
   - **NO** `nik-decode-doc` / "Visual Investigation" / "Constructivist Montage" style.
   - **NO** `lemo-opuscar` `halftone-dossier` / corkboard red-string / investigative dashboard aesthetic.
   - **NO** persistent corner HUD chrome (NO `01:32.2 / 01:44.4` timestamps, NO top-left dot trackers, NO orange corner pill stickers, NO boxed tag rows in top corners, NO `WEAPON 01` corporate card decks).
   - **NO** heavy all-caps `Barlow Condensed` poster headers dominating every frame — primary voice is **clean lowercase / sentence-case `Inter` & `Plus Jakarta Sans`** (`-0.02em` to `-0.04em` tracking, crisp bold/regular weight contrast).
   - **NO** laptop bezels, AE promo outros, baked black letterbox bars, stock watermarks, AI-baked text, or audio clipping (`> -1.0 dBTP`).
4. **Core Hybrid Engine & Mandatory Media/Audio Pillars:**
   - **Primary Render Engine:** **Remotion `4.0.552`** (`/home/antigravity/remotion-studio/` — React + `useCurrentFrame()` + `spring()` + `interpolate()` + `@remotion/motion-blur` + `@remotion/transitions` + `@remotion/paths` + `gsap`). Never rely on flat CSS slide transitions!
   - **Free Real Stock First:** Wikimedia Commons, NASA, Internet Archive (`Prelinger` + **`FedFlix`** — upstream of `destockd.com`), optional Pixabay/Pexels/Unsplash keys via `scripts/fetch_stock.py`, logged in `CREDITS.json`.
   - **Nano Banana (`generate_image`) On Demand:** Pure 35mm photography/editorial zero-baked-text stills only (NO text/logos/numbers).
   - **Mandatory BGM + Layered Foley/SFX:** `/home/antigravity/.local/share/signal-monograph/audio/{bgm,sfx}/` (`-18` to `-22 dB` ducked under VO, crisp silence-window beat-drops, synced Foley on every cut/wipe/slam), mastered to **`-14.0 LUFS` / `≤ -1.0 dBTP` / `48 kHz` stereo AAC**.
   - **WCAG Contrast:** `#1B1A1D` ink ON `#DF702A` highlight bars (`5.35:1` AA); `#B85200` (`3.71:1` AA Large) or `#1B1A1D` (`12.99:1` AAA) on cream; `#8E8C93` (`4.95:1` AA) for muted dark text.
5. **Respect explicit overrides:** Only use `nik-decode-doc` or a `lemo-opuscar` style when the user **explicitly** asks for it by name.

## Installed Video Tooling Paths

- **Remotion Studio / Engine (`4.0.552`):** `/home/antigravity/remotion-studio/`
- **Browser for Remotion rendering:** `/usr/bin/google-chrome`
- **Installed Agent Skills (`.agents/skills/`):** `signal-monograph`, `remotion-best-practices`, `remotion-captions`, `remotion-create`, `remotion-markup`, `remotion-multimedia`, `remotion-render`, `cinematic-camera`, `motion-graphics`, `article-highlights`, `terminal-inserts`
- **FFmpeg / FFprobe (`n8.1.4` static):** `/usr/local/bin/ffmpeg`, `/usr/local/bin/ffprobe`
- **Python Audio/Video/TTS venv:** `/home/antigravity/.local/share/video-tools-venv/bin/python`
- **Installed Fonts (10 families, 17 TTFs):** `/home/antigravity/.local/share/fonts/signal-monograph/`
- **Free Stock & Still-Animation Pipeline:** `/home/antigravity/.agents/skills/signal-monograph/scripts/fetch_stock.py`
- **Audio Assets Builder / Mix Helper:** `/home/antigravity/.agents/skills/signal-monograph/scripts/build_audio_assets.py`
- **BGM & SFX Pack (`48 kHz` stereo WAV):** `/home/antigravity/.local/share/signal-monograph/audio/{bgm,sfx}/`
- **Environment Bootstrap:** `/home/antigravity/env-setup.sh`
