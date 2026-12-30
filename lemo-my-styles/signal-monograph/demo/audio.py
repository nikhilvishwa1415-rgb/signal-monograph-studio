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
