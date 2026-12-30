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
