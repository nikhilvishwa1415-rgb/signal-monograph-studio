#!/home/antigravity/.local/share/video-tools-venv/bin/python
"""Signal Monograph v2 — Free Stock Media Sourcing & B-Roll Prep Pipeline.

Sources watermark-free, open-license stock photos and videos from no-key public
APIs (Wikimedia Commons, NASA Image & Video Library, Internet Archive), with
optional env-var hooks for Pexels, Pixabay, and Unsplash when API keys exist.

Subcommands:
  search         Search open stock sources and optionally save a JSON manifest.
  download       Download media from a search manifest, direct URL, or query;
                 enforces min resolution, SHA-256 dedup, and CREDITS.json ledger.
  prep-video     Crop/scale stock video to native 16:9 / 9:16 / 4:3 / 2:1 with
                 zero baked black letterbox bars and optional editorial grade.
  animate-still  Convert any photo or Nano Banana (generate_image) PNG into a
                 smooth, deterministic sub-pixel Ken Burns / pan / dolly /
                 whip-in / focus-rack / strobe-plate MP4 clip via OpenCV+FFmpeg.
  credits        Inspect or SHA-256 verify a CREDITS.json provenance ledger.

Respects API terms, robots policies, and rate limits. Never fabricates credits,
strips watermarks, or bypasses CAPTCHAs/bot checks.
"""

from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import html
import json
import math
import os
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.parse
from pathlib import Path
from typing import Any, Callable

import cv2
import numpy as np
import requests
from PIL import Image, ImageOps

# ---------------------------------------------------------------------------
# Constants & Defaults
# ---------------------------------------------------------------------------

SCHEMA_VERSION = "2.0.0"
DEFAULT_CACHE_DIR = Path("/home/antigravity/.local/share/signal-monograph/media")
FFMPEG = shutil.which("ffmpeg") or "/usr/local/bin/ffmpeg"
FFPROBE = shutil.which("ffprobe") or "/usr/local/bin/ffprobe"
USER_AGENT = (
    "SignalMonographMediaPipeline/2.0 "
    "(local editorial asset tool; respects rate limits)"
)

ASPECT_PRESETS: dict[str, tuple[int, int]] = {
    "16:9": (1920, 1080),
    "9:16": (1080, 1920),
    "4:3": (1440, 1080),
    "2:1": (1920, 960),
    "1:1": (1080, 1080),
}

GRADES = (
    "none",
    "desat",
    "bw",
    "bw-halftone",
    "obsidian",
    "parchment",
    "dispatch",
    "dossier",
)

ANIMATE_MOVES = (
    "ken-burns-in",
    "ken-burns-out",
    "pan-left",
    "pan-right",
    "pan-up",
    "pan-down",
    "dolly-in",
    "dolly-out",
    "whip-in",
    "focus-rack",
    "strobe-plate",
)

EASINGS = ("ease_out", "swiss", "ease_in_out", "linear")

ALLOWED_IMAGE_EXTS = {".jpg", ".jpeg", ".png", ".webp"}
ALLOWED_VIDEO_EXTS = {".mp4", ".webm", ".ogv", ".mov", ".m4v"}

ALLOWED_IMAGE_MIMES = {"image/jpeg", "image/jpg", "image/png", "image/webp"}
ALLOWED_VIDEO_MIMES = {
    "video/mp4",
    "video/webm",
    "video/ogg",
    "application/ogg",
    "video/quicktime",
    "video/x-m4v",
}

BLOCKED_LICENSE_SUBSTRINGS = (
    "non-free",
    "nonfree",
    "fair use",
    "copyrighted",
    "all rights reserved",
    "permission only",
    "restricted",
    "editorial only",
    "watermark",
)

FREE_LICENSE_SUBSTRINGS = (
    "public domain",
    "pd-",
    "pd ",
    "cc0",
    "cc-zero",
    "creative commons",
    "cc by",
    "cc-by",
    "cc sa",
    "cc-sa",
    "no known copyright",
    "usgov",
    "nasa",
    "pexels",
    "pixabay",
    "unsplash",
    "mit",
    "bsd",
    "gfdl",
    "fal",
    "open government",
)

# ---------------------------------------------------------------------------
# General Utilities
# ---------------------------------------------------------------------------


def utc_now_iso() -> str:
    return dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def strip_html(text: str | None) -> str:
    if not text:
        return ""
    cleaned = re.sub(r"<[^>]+>", " ", str(text))
    cleaned = html.unescape(cleaned)
    return re.sub(r"\s+", " ", cleaned).strip()


def slugify(text: str, max_len: int = 48) -> str:
    s = re.sub(r"[^a-zA-Z0-9]+", "_", text.strip().lower()).strip("_")
    return (s[:max_len].strip("_")) or "asset"


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        while chunk := f.read(1024 * 1024):
            h.update(chunk)
    return h.hexdigest()


def ensure_ffmpeg() -> None:
    if not Path(FFMPEG).exists():
        raise RuntimeError(f"FFmpeg not found at {FFMPEG}")
    if not Path(FFPROBE).exists():
        raise RuntimeError(f"FFprobe not found at {FFPROBE}")


def parse_aspect_dims(aspect: str, width: int | None, height: int | None) -> tuple[int, int]:
    if width and height:
        # Ensure even dimensions for yuv420p H.264
        w = width if width % 2 == 0 else width + 1
        h = height if height % 2 == 0 else height + 1
        return w, h
    if aspect not in ASPECT_PRESETS:
        raise ValueError(
            f"Unsupported aspect '{aspect}'. Choose from {sorted(ASPECT_PRESETS)} or pass --width/--height."
        )
    return ASPECT_PRESETS[aspect]


def matches_orientation(w: int | None, h: int | None, orientation: str) -> bool:
    if orientation == "any" or not w or not h:
        return True
    ratio = w / h
    if orientation == "landscape":
        return ratio >= 1.15
    if orientation == "portrait":
        return ratio <= 0.87
    if orientation == "square":
        return 0.87 < ratio < 1.15
    return True


def is_license_acceptable(license_text: str, strict: bool = True) -> bool:
    low = (license_text or "").lower().strip()
    if any(b in low for b in BLOCKED_LICENSE_SUBSTRINGS):
        return False
    if not strict:
        return True
    if not low or low == "unknown":
        return False
    return any(f in low for f in FREE_LICENSE_SUBSTRINGS)


def make_session() -> requests.Session:
    s = requests.Session()
    s.headers.update({"User-Agent": USER_AGENT, "Accept": "application/json, */*;q=0.8"})
    return s


def request_json(
    session: requests.Session,
    url: str,
    params: dict[str, Any] | None = None,
    headers: dict[str, str] | None = None,
    timeout: int = 20,
) -> Any:
    resp = session.get(url, params=params, headers=headers, timeout=timeout)
    if resp.status_code in (401, 403, 429):
        raise RuntimeError(
            f"HTTP {resp.status_code} from {url} — access denied or rate-limited; "
            "stopping cleanly (no bot/CAPTCHA bypass)."
        )
    resp.raise_for_status()
    ctype = (resp.headers.get("Content-Type") or "").lower()
    if "html" in ctype:
        raise RuntimeError(
            f"Expected JSON from {url} but received HTML ({ctype}); possible interstitial/CAPTCHA."
        )
    return resp.json()


def is_html_or_error_bytes(content_type: str, head: bytes) -> bool:
    ct = (content_type or "").lower()
    if any(t in ct for t in ("text/html", "application/xhtml", "application/json")):
        return True
    stripped = head.lstrip().lower()
    if stripped.startswith((b"<!doctype html", b"<html", b"<head", b"<?xml version=\"1.0\"?>\n<error")):
        return True
    return False


# ---------------------------------------------------------------------------
# Credits Ledger
# ---------------------------------------------------------------------------


def load_credits(credits_path: Path) -> dict[str, Any]:
    if not credits_path.exists():
        return {
            "schema_version": SCHEMA_VERSION,
            "updated_at": utc_now_iso(),
            "assets": [],
        }
    with credits_path.open("r", encoding="utf-8") as f:
        data = json.load(f)
    if "assets" not in data or not isinstance(data["assets"], list):
        data["assets"] = []
    return data


def save_credits(credits_path: Path, data: dict[str, Any]) -> None:
    credits_path.parent.mkdir(parents=True, exist_ok=True)
    data["schema_version"] = SCHEMA_VERSION
    data["updated_at"] = utc_now_iso()
    fd, tmp_name = tempfile.mkstemp(prefix=".credits_", suffix=".json", dir=str(credits_path.parent))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(data, f, indent=2, ensure_ascii=False)
            f.write("\n")
        os.replace(tmp_name, credits_path)
    except Exception:
        if os.path.exists(tmp_name):
            os.unlink(tmp_name)
        raise


def find_credit_by_sha256(credits_path: Path, digest: str) -> dict[str, Any] | None:
    data = load_credits(credits_path)
    for asset in data["assets"]:
        if asset.get("sha256") == digest:
            return asset
    return None


def find_credit_by_path(credits_path: Path, target_path: Path) -> dict[str, Any] | None:
    if not credits_path.exists() or not target_path.exists():
        return None
    digest = sha256_file(target_path)
    return find_credit_by_sha256(credits_path, digest)


def upsert_credit(credits_path: Path, entry: dict[str, Any]) -> None:
    data = load_credits(credits_path)
    digest = entry.get("sha256")
    for idx, existing in enumerate(data["assets"]):
        if digest and existing.get("sha256") == digest:
            merged = {**existing, **entry}
            data["assets"][idx] = merged
            save_credits(credits_path, data)
            return
    data["assets"].append(entry)
    save_credits(credits_path, data)


# ---------------------------------------------------------------------------
# Media Probing & Letterbox Detection
# ---------------------------------------------------------------------------


def probe_media(path: Path) -> dict[str, Any]:
    ext = path.suffix.lower()
    if ext in ALLOWED_IMAGE_EXTS:
        with Image.open(path) as img:
            img.load()
            w, h = img.size
            return {
                "media_type": "image",
                "width": int(w),
                "height": int(h),
                "duration_s": None,
                "fps": None,
                "codec": img.format,
                "has_audio": False,
            }

    ensure_ffmpeg()
    cmd = [
        FFPROBE,
        "-v",
        "error",
        "-print_format",
        "json",
        "-show_streams",
        "-show_format",
        str(path),
    ]
    res = subprocess.run(cmd, capture_output=True, text=True, check=False)
    if res.returncode != 0:
        raise RuntimeError(f"ffprobe failed on {path}: {res.stderr.strip()}")
    info = json.loads(res.stdout)
    streams = info.get("streams", [])
    vstream = next((s for s in streams if s.get("codec_type") == "video"), None)
    astream = next((s for s in streams if s.get("codec_type") == "audio"), None)
    if not vstream:
        raise RuntimeError(f"No video stream found in {path}")
    fps_val = None
    r_fps = vstream.get("r_frame_rate") or vstream.get("avg_frame_rate")
    if r_fps and "/" in r_fps:
        num, den = r_fps.split("/", 1)
        if float(den) > 0:
            fps_val = round(float(num) / float(den), 3)
    dur_val = None
    raw_dur = vstream.get("duration") or info.get("format", {}).get("duration")
    if raw_dur is not None:
        try:
            dur_val = round(float(raw_dur), 3)
        except ValueError:
            dur_val = None
    return {
        "media_type": "video",
        "width": int(vstream.get("width", 0)),
        "height": int(vstream.get("height", 0)),
        "duration_s": dur_val,
        "fps": fps_val,
        "codec": vstream.get("codec_name"),
        "sar": vstream.get("sample_aspect_ratio", "1:1"),
        "pix_fmt": vstream.get("pix_fmt"),
        "has_audio": astream is not None,
    }


def detect_letterbox_crop(video_path: Path, dark_thresh: int = 16, min_bar_px: int = 12) -> tuple[int, int, int, int] | None:
    """Sample up to 5 frames and return (x, y, w, h) active content box if baked
    black letterbox/pillarbox bars are consistently present, else None."""
    cap = cv2.VideoCapture(str(video_path))
    if not cap.isOpened():
        return None
    try:
        total = int(cap.get(cv2.CAP_PROP_FRAME_COUNT) or 0)
        fw = int(cap.get(cv2.CAP_PROP_FRAME_WIDTH) or 0)
        fh = int(cap.get(cv2.CAP_PROP_FRAME_HEIGHT) or 0)
        if fw < 32 or fh < 32:
            return None
        sample_indices = (
            [int(total * f) for f in (0.1, 0.3, 0.5, 0.7, 0.9)]
            if total >= 10
            else [0]
        )
        max_profile_y = np.zeros(fh, dtype=np.float32)
        max_profile_x = np.zeros(fw, dtype=np.float32)
        sampled = 0
        for idx in sample_indices:
            cap.set(cv2.CAP_PROP_POS_FRAMES, idx)
            ok, frame = cap.read()
            if not ok or frame is None:
                continue
            gray = cv2.cvtColor(frame, cv2.COLOR_BGR2GRAY)
            # Use 95th percentile per row/col so small subtitles don't fool edge scan,
            # while genuine bright content marks active region.
            max_profile_y = np.maximum(max_profile_y, np.percentile(gray, 95, axis=1))
            max_profile_x = np.maximum(max_profile_x, np.percentile(gray, 95, axis=0))
            sampled += 1
        if sampled == 0:
            return None
        active_y = np.where(max_profile_y > dark_thresh)[0]
        active_x = np.where(max_profile_x > dark_thresh)[0]
        if len(active_y) < fh * 0.45 or len(active_x) < fw * 0.45:
            # Frame is overwhelmingly dark/night scene — avoid destructive auto-crop
            return None
        top = int(active_y[0])
        bottom = int(active_y[-1]) + 1
        left = int(active_x[0])
        right = int(active_x[-1]) + 1
        has_bar = (
            top >= min_bar_px
            or (fh - bottom) >= min_bar_px
            or left >= min_bar_px
            or (fw - right) >= min_bar_px
        )
        if not has_bar:
            return None
        cw = right - left
        ch = bottom - top
        # Even dimensions for codec cleanliness
        cw -= cw % 2
        ch -= ch % 2
        left -= left % 2
        top -= top % 2
        return (left, top, cw, ch)
    finally:
        cap.release()


def check_frame_edges_black(video_path: Path, dark_thresh: float = 6.0, flat_std: float = 2.0) -> dict[str, Any]:
    """Quick QA check verifying exported video has no flat baked black letterbox bars."""
    cap = cv2.VideoCapture(str(video_path))
    if not cap.isOpened():
        return {"ok": False, "reason": "unreadable"}
    try:
        total = int(cap.get(cv2.CAP_PROP_FRAME_COUNT) or 0)
        cap.set(cv2.CAP_PROP_POS_FRAMES, max(0, total // 2))
        ok, frame = cap.read()
        if not ok or frame is None:
            return {"ok": False, "reason": "empty frame"}
        gray = cv2.cvtColor(frame, cv2.COLOR_BGR2GRAY)
        h, w = gray.shape
        band = max(4, min(h, w) // 80)
        strips = {
            "top": gray[:band, :],
            "bottom": gray[-band:, :],
            "left": gray[:, :band],
            "right": gray[:, -band:],
        }
        means = {k: float(s.mean()) for k, s in strips.items()}
        stds = {k: float(s.std()) for k, s in strips.items()}
        bars = [k for k in strips if means[k] < dark_thresh and stds[k] < flat_std]
        return {
            "ok": len(bars) == 0,
            "suspected_dark_edges": bars,
            "edge_luma": {k: round(v, 2) for k, v in means.items()},
            "edge_std": {k: round(v, 2) for k, v in stds.items()},
        }
    finally:
        cap.release()


# ---------------------------------------------------------------------------
# Search Providers
# ---------------------------------------------------------------------------


def _wikimedia_query_one(
    session: requests.Session,
    query: str,
    kind: str,
    limit: int,
    min_w: int,
    min_h: int,
    orientation: str,
    strict_license: bool,
) -> list[dict[str, Any]]:
    filetype_clause = "filetype:bitmap" if kind == "image" else "filetype:video"
    params = {
        "action": "query",
        "generator": "search",
        "gsrnamespace": 6,
        "gsrsearch": f"{filetype_clause} {query}",
        "gsrlimit": min(50, max(limit * 3, 10)),
        "prop": "imageinfo",
        "iiprop": "url|size|mime|extmetadata|mediatype",
        "format": "json",
    }
    data = request_json(session, "https://commons.wikimedia.org/w/api.php", params=params)
    pages = list(data.get("query", {}).get("pages", {}).values())
    pages.sort(key=lambda p: p.get("index", 9999))
    results: list[dict[str, Any]] = []
    for p in pages:
        ii_list = p.get("imageinfo") or []
        if not ii_list:
            continue
        ii = ii_list[0]
        mime = (ii.get("mime") or "").lower()
        if kind == "image" and mime not in ALLOWED_IMAGE_MIMES:
            continue
        if kind == "video" and mime not in ALLOWED_VIDEO_MIMES:
            continue
        w = ii.get("width")
        h = ii.get("height")
        if kind == "image" and ((w and w < min_w) or (h and h < min_h)):
            continue
        if kind == "video" and ((w and w < min(min_w, 480)) or (h and h < min(min_h, 270))):
            continue
        if not matches_orientation(w, h, orientation):
            continue
        em = ii.get("extmetadata") or {}
        lic_short = strip_html(em.get("LicenseShortName", {}).get("value"))
        lic_terms = strip_html(em.get("UsageTerms", {}).get("value"))
        license_label = lic_short or lic_terms or "unknown"
        if not is_license_acceptable(f"{lic_short} {lic_terms}", strict=strict_license):
            continue
        artist = (
            strip_html(em.get("Artist", {}).get("value"))
            or strip_html(em.get("Credit", {}).get("value"))
            or strip_html(em.get("Attribution", {}).get("value"))
            or "Unknown creator (see Wikimedia page)"
        )
        desc = strip_html(em.get("ImageDescription", {}).get("value"))[:280]
        dl_url = ii.get("url") or ""
        if not dl_url:
            continue
        page_title = p.get("title", "")
        page_url = ii.get("descriptionurl") or (
            "https://commons.wikimedia.org/wiki/" + urllib.parse.quote(page_title.replace(" ", "_"))
        )
        results.append(
            {
                "id": f"wikimedia:{page_title}",
                "provider": "wikimedia",
                "media_type": kind,
                "title": page_title.removeprefix("File:"),
                "author": artist,
                "license": license_label,
                "license_url": strip_html(em.get("LicenseUrl", {}).get("value")),
                "page_url": page_url,
                "download_url": dl_url,
                "width": w,
                "height": h,
                "duration_s": round(float(ii["duration"]), 2) if ii.get("duration") else None,
                "mime": mime,
                "description": desc,
                "query": query,
                "asset_manifest_url": None,
                "archive_identifier": None,
            }
        )
        if len(results) >= limit:
            break
    return results


def search_wikimedia(
    session: requests.Session,
    query: str,
    media_type: str,
    limit: int,
    min_w: int,
    min_h: int,
    orientation: str,
    strict_license: bool,
) -> list[dict[str, Any]]:
    kinds = ["image", "video"] if media_type == "all" else [media_type]
    out: list[dict[str, Any]] = []
    for k in kinds:
        out.extend(
            _wikimedia_query_one(session, query, k, limit, min_w, min_h, orientation, strict_license)
        )
    return out[:limit] if media_type != "all" else out


def search_nasa(
    session: requests.Session,
    query: str,
    media_type: str,
    limit: int,
    min_w: int,
    min_h: int,
    orientation: str,
    strict_license: bool,
) -> list[dict[str, Any]]:
    del min_w, min_h, orientation, strict_license  # resolved at download from collection manifest
    params: dict[str, Any] = {
        "q": query,
        "page_size": min(50, max(limit * 2, 10)),
    }
    if media_type in ("image", "video"):
        params["media_type"] = media_type
    else:
        params["media_type"] = "image,video"
    data = request_json(session, "https://images-api.nasa.gov/search", params=params)
    items = data.get("collection", {}).get("items", [])
    results: list[dict[str, Any]] = []
    for item in items:
        dlist = item.get("data") or []
        if not dlist:
            continue
        d = dlist[0]
        mtype = d.get("media_type", "")
        if mtype not in ("image", "video"):
            continue
        nasa_id = d.get("nasa_id", "")
        href = item.get("href", "")
        if not nasa_id or not href:
            continue
        author = d.get("photographer") or d.get("center") or "NASA"
        results.append(
            {
                "id": f"nasa:{nasa_id}",
                "provider": "nasa",
                "media_type": mtype,
                "title": strip_html(d.get("title") or nasa_id),
                "author": strip_html(author),
                "license": "Public Domain (NASA Media Usage Guidelines — verify third-party notices)",
                "license_url": "https://www.nasa.gov/nasa-brand-center/images-and-media/",
                "page_url": f"https://images.nasa.gov/details/{urllib.parse.quote(nasa_id)}",
                "download_url": "",  # resolved lazily from asset_manifest_url
                "width": None,
                "height": None,
                "duration_s": None,
                "mime": "image/jpeg" if mtype == "image" else "video/mp4",
                "description": strip_html(d.get("description"))[:280],
                "query": query,
                "asset_manifest_url": href,
                "archive_identifier": None,
            }
        )
        if len(results) >= limit:
            break
    return results


def resolve_nasa_asset(session: requests.Session, manifest_url: str, media_type: str) -> str:
    urls = request_json(session, manifest_url, timeout=20)
    if not isinstance(urls, list) or not urls:
        raise RuntimeError(f"Empty NASA asset manifest: {manifest_url}")
    clean = [u for u in urls if isinstance(u, str) and u.startswith("http")]
    if media_type == "image":
        prefs = ["~large.jpg", "~medium.jpg", "~orig.jpg", "~orig.png", ".jpg", ".png"]
    else:
        # Prefer high-quality derivative mp4 before huge multi-GB orig masters
        prefs = ["~large.mp4", "~medium.mp4", "~orig.mp4", "~mobile.mp4", ".mp4"]
    for p in prefs:
        for u in clean:
            if u.lower().endswith(p) and "thumb" not in u.lower() and "metadata" not in u.lower():
                return u.replace("http://", "https://", 1) if u.startswith("http://images-assets.nasa.gov") else u
    raise RuntimeError(f"No suitable {media_type} URL found in NASA manifest {manifest_url}")


def search_archive(
    session: requests.Session,
    query: str,
    media_type: str,
    limit: int,
    min_w: int,
    min_h: int,
    orientation: str,
    strict_license: bool,
    ia_collection: str | None = None,
) -> list[dict[str, Any]]:
    del min_w, min_h, orientation  # resolved at download from item metadata
    mt_clause = (
        "mediatype:image"
        if media_type == "image"
        else "mediatype:movies"
        if media_type == "video"
        else "(mediatype:movies OR mediatype:image)"
    )
    parts = [f"({query})", mt_clause]
    if ia_collection:
        parts.append(f"collection:{ia_collection}")
    if strict_license:
        parts.append(
            "(licenseurl:*publicdomain* OR licenseurl:*creativecommons* OR collection:prelinger OR collection:nasa OR collection:FedFlix)"
        )
    params = {
        "q": " AND ".join(parts),
        "fl[]": ["identifier", "title", "creator", "licenseurl", "mediatype", "description", "downloads"],
        "sort[]": "downloads desc",
        "rows": min(50, max(limit * 2, 10)),
        "output": "json",
    }
    data = request_json(session, "https://archive.org/advancedsearch.php", params=params)
    docs = data.get("response", {}).get("docs", [])
    results: list[dict[str, Any]] = []
    for doc in docs:
        ident = doc.get("identifier")
        if not ident:
            continue
        raw_mt = doc.get("mediatype", "")
        norm_mt = "video" if raw_mt == "movies" else "image" if raw_mt == "image" else ""
        if not norm_mt:
            continue
        lic_url = doc.get("licenseurl") or ""
        if isinstance(lic_url, list):
            lic_url = lic_url[0] if lic_url else ""
        if lic_url:
            if "publicdomain" in lic_url.lower():
                lic_label = "Public Domain (Internet Archive licenseurl)"
            elif "creativecommons" in lic_url.lower():
                lic_label = f"Creative Commons ({lic_url})"
            else:
                lic_label = lic_url
        else:
            # Never fabricate a license — mark explicitly for verification
            lic_label = "Verify on Internet Archive page (collection-scoped)"
        creator = doc.get("creator") or "Unknown creator (see Archive page)"
        if isinstance(creator, list):
            creator = ", ".join(str(c) for c in creator[:3])
        desc = doc.get("description") or ""
        if isinstance(desc, list):
            desc = " ".join(str(x) for x in desc)
        results.append(
            {
                "id": f"archive:{ident}",
                "provider": "archive",
                "media_type": norm_mt,
                "title": strip_html(str(doc.get("title") or ident)),
                "author": strip_html(str(creator)),
                "license": lic_label,
                "license_url": str(lic_url),
                "page_url": f"https://archive.org/details/{urllib.parse.quote(ident)}",
                "download_url": "",  # resolved lazily from archive_identifier
                "width": None,
                "height": None,
                "duration_s": None,
                "mime": "video/mp4" if norm_mt == "video" else "image/jpeg",
                "description": strip_html(str(desc))[:280],
                "query": query,
                "asset_manifest_url": None,
                "archive_identifier": ident,
            }
        )
        if len(results) >= limit:
            break
    return results


def resolve_archive_asset(
    session: requests.Session,
    identifier: str,
    media_type: str,
    max_mb: float,
) -> tuple[str, dict[str, Any]]:
    meta = request_json(session, f"https://archive.org/metadata/{urllib.parse.quote(identifier)}")
    if meta.get("is_dark") or meta.get("metadata", {}).get("access-restricted-item") == "true":
        raise RuntimeError(f"Internet Archive item '{identifier}' is restricted/dark; skipping cleanly.")
    files = meta.get("files") or []
    max_bytes = int(max_mb * 1024 * 1024)
    candidates: list[tuple[int, int, str]] = []
    for fobj in files:
        name = fobj.get("name") or ""
        low = name.lower()
        if any(skip in low for skip in ("__ia_thumb", "_thumb", "spectrogram", ".gif", ".asr.")):
            continue
        if fobj.get("private") in (True, "true", "True"):
            continue
        try:
            size = int(fobj.get("size") or 0)
        except ValueError:
            size = 0
        if max_bytes > 0 and size > max_bytes:
            continue
        ext = Path(low).suffix
        if media_type == "video" and ext in ALLOWED_VIDEO_EXTS:
            # Prefer clean h.264 mp4
            prio = 0 if ext == ".mp4" else 1 if ext == ".webm" else 2
            candidates.append((prio, -size, name))
        elif media_type == "image" and ext in ALLOWED_IMAGE_EXTS:
            prio = 0 if ext in (".jpg", ".jpeg") else 1 if ext == ".png" else 2
            candidates.append((prio, -size, name))
    if not candidates:
        raise RuntimeError(
            f"No public {media_type} file under {max_mb} MB found in Internet Archive item '{identifier}'."
        )
    candidates.sort()
    chosen = candidates[0][2]
    url = f"https://archive.org/download/{urllib.parse.quote(identifier)}/{urllib.parse.quote(chosen)}"
    md = meta.get("metadata") or {}
    extra = {
        "license_url": md.get("licenseurl") or "",
        "author": md.get("creator") if isinstance(md.get("creator"), str) else ", ".join(md.get("creator", [])[:3]) if isinstance(md.get("creator"), list) else "",
        "title": md.get("title") or identifier,
    }
    return url, extra


def search_pexels(
    session: requests.Session,
    query: str,
    media_type: str,
    limit: int,
    min_w: int,
    min_h: int,
    orientation: str,
    strict_license: bool,
) -> list[dict[str, Any]]:
    del strict_license
    key = os.environ.get("PEXELS_API_KEY", "").strip()
    if not key:
        return []
    headers = {"Authorization": key}
    results: list[dict[str, Any]] = []
    kinds = ["image", "video"] if media_type == "all" else [media_type]
    for kind in kinds:
        if kind == "image":
            params: dict[str, Any] = {"query": query, "per_page": min(40, limit)}
            if orientation in ("landscape", "portrait", "square"):
                params["orientation"] = orientation
            data = request_json(session, "https://api.pexels.com/v1/search", params=params, headers=headers)
            for ph in data.get("photos", []):
                w, h = ph.get("width"), ph.get("height")
                if (w and w < min_w) or (h and h < min_h):
                    continue
                src = ph.get("src") or {}
                dl = src.get("large2x") or src.get("original") or src.get("large")
                if not dl:
                    continue
                results.append(
                    {
                        "id": f"pexels:photo:{ph.get('id')}",
                        "provider": "pexels",
                        "media_type": "image",
                        "title": ph.get("alt") or f"Pexels photo {ph.get('id')}",
                        "author": ph.get("photographer") or "Pexels contributor",
                        "license": "Pexels License (free, no attribution required — verify restrictions)",
                        "license_url": "https://www.pexels.com/license/",
                        "page_url": ph.get("url") or "",
                        "download_url": dl,
                        "width": w,
                        "height": h,
                        "duration_s": None,
                        "mime": "image/jpeg",
                        "description": ph.get("alt") or "",
                        "query": query,
                        "asset_manifest_url": None,
                        "archive_identifier": None,
                    }
                )
        else:
            params = {"query": query, "per_page": min(40, limit)}
            if orientation in ("landscape", "portrait", "square"):
                params["orientation"] = orientation
            data = request_json(session, "https://api.pexels.com/videos/search", params=params, headers=headers)
            for vid in data.get("videos", []):
                files = [f for f in (vid.get("video_files") or []) if f.get("file_type") == "video/mp4"]
                if not files:
                    continue
                # Pick closest to 1080p
                files.sort(key=lambda f: abs((f.get("width") or 0) - 1920))
                best = files[0]
                results.append(
                    {
                        "id": f"pexels:video:{vid.get('id')}",
                        "provider": "pexels",
                        "media_type": "video",
                        "title": f"Pexels video {vid.get('id')}",
                        "author": (vid.get("user") or {}).get("name") or "Pexels contributor",
                        "license": "Pexels License (free, no attribution required — verify restrictions)",
                        "license_url": "https://www.pexels.com/license/",
                        "page_url": vid.get("url") or "",
                        "download_url": best.get("link") or "",
                        "width": best.get("width"),
                        "height": best.get("height"),
                        "duration_s": vid.get("duration"),
                        "mime": "video/mp4",
                        "description": "",
                        "query": query,
                        "asset_manifest_url": None,
                        "archive_identifier": None,
                    }
                )
    return results[:limit] if media_type != "all" else results


def search_pixabay(
    session: requests.Session,
    query: str,
    media_type: str,
    limit: int,
    min_w: int,
    min_h: int,
    orientation: str,
    strict_license: bool,
) -> list[dict[str, Any]]:
    del strict_license
    key = os.environ.get("PIXABAY_API_KEY", "").strip()
    if not key:
        return []
    results: list[dict[str, Any]] = []
    kinds = ["image", "video"] if media_type == "all" else [media_type]
    for kind in kinds:
        if kind == "image":
            params: dict[str, Any] = {
                "key": key,
                "q": query,
                "per_page": min(50, max(3, limit)),
                "safesearch": "true",
                "min_width": min_w,
                "min_height": min_h,
            }
            if orientation in ("landscape", "portrait"):
                params["orientation"] = "horizontal" if orientation == "landscape" else "vertical"
            data = request_json(session, "https://pixabay.com/api/", params=params)
            for hit in data.get("hits", []):
                dl = hit.get("largeImageURL") or hit.get("webformatURL")
                if not dl:
                    continue
                results.append(
                    {
                        "id": f"pixabay:image:{hit.get('id')}",
                        "provider": "pixabay",
                        "media_type": "image",
                        "title": hit.get("tags") or f"Pixabay image {hit.get('id')}",
                        "author": hit.get("user") or "Pixabay contributor",
                        "license": "Pixabay Content License (free — no resale/standalone redistribution)",
                        "license_url": "https://pixabay.com/service/license-summary/",
                        "page_url": hit.get("pageURL") or "",
                        "download_url": dl,
                        "width": hit.get("imageWidth"),
                        "height": hit.get("imageHeight"),
                        "duration_s": None,
                        "mime": "image/jpeg",
                        "description": hit.get("tags") or "",
                        "query": query,
                        "asset_manifest_url": None,
                        "archive_identifier": None,
                    }
                )
        else:
            params = {
                "key": key,
                "q": query,
                "per_page": min(50, max(3, limit)),
                "safesearch": "true",
            }
            data = request_json(session, "https://pixabay.com/api/videos/", params=params)
            for hit in data.get("hits", []):
                vids = hit.get("videos") or {}
                best = vids.get("large") or vids.get("medium") or vids.get("small")
                if not best or not best.get("url"):
                    continue
                results.append(
                    {
                        "id": f"pixabay:video:{hit.get('id')}",
                        "provider": "pixabay",
                        "media_type": "video",
                        "title": hit.get("tags") or f"Pixabay video {hit.get('id')}",
                        "author": hit.get("user") or "Pixabay contributor",
                        "license": "Pixabay Content License (free — no resale/standalone redistribution)",
                        "license_url": "https://pixabay.com/service/license-summary/",
                        "page_url": hit.get("pageURL") or "",
                        "download_url": best["url"],
                        "width": best.get("width"),
                        "height": best.get("height"),
                        "duration_s": hit.get("duration"),
                        "mime": "video/mp4",
                        "description": hit.get("tags") or "",
                        "query": query,
                        "asset_manifest_url": None,
                        "archive_identifier": None,
                    }
                )
    return results[:limit] if media_type != "all" else results


def search_unsplash(
    session: requests.Session,
    query: str,
    media_type: str,
    limit: int,
    min_w: int,
    min_h: int,
    orientation: str,
    strict_license: bool,
) -> list[dict[str, Any]]:
    del strict_license
    key = os.environ.get("UNSPLASH_ACCESS_KEY", "").strip()
    if not key or media_type == "video":
        return []
    headers = {"Authorization": f"Client-ID {key}"}
    params: dict[str, Any] = {"query": query, "per_page": min(30, limit)}
    if orientation in ("landscape", "portrait", "square"):
        params["orientation"] = "squarish" if orientation == "square" else orientation
    data = request_json(session, "https://api.unsplash.com/search/photos", params=params, headers=headers)
    results: list[dict[str, Any]] = []
    for ph in data.get("results", []):
        w, h = ph.get("width"), ph.get("height")
        if (w and w < min_w) or (h and h < min_h):
            continue
        urls = ph.get("urls") or {}
        dl = urls.get("regular") or urls.get("full")
        if not dl:
            continue
        user = ph.get("user") or {}
        results.append(
            {
                "id": f"unsplash:{ph.get('id')}",
                "provider": "unsplash",
                "media_type": "image",
                "title": ph.get("alt_description") or ph.get("description") or f"Unsplash {ph.get('id')}",
                "author": user.get("name") or user.get("username") or "Unsplash photographer",
                "license": "Unsplash License (free; attribution appreciated)",
                "license_url": "https://unsplash.com/license",
                "page_url": (ph.get("links") or {}).get("html") or "",
                "download_url": dl,
                "width": w,
                "height": h,
                "duration_s": None,
                "mime": "image/jpeg",
                "description": ph.get("description") or ph.get("alt_description") or "",
                "query": query,
                "asset_manifest_url": None,
                "archive_identifier": None,
            }
        )
    return results


# ---------------------------------------------------------------------------
# Download Logic
# ---------------------------------------------------------------------------


def guess_extension(url: str, content_type: str, media_type: str) -> str:
    parsed_ext = Path(urllib.parse.urlparse(url).path).suffix.lower()
    if parsed_ext in ALLOWED_IMAGE_EXTS | ALLOWED_VIDEO_EXTS:
        return parsed_ext
    ct = (content_type or "").lower()
    if "jpeg" in ct or "jpg" in ct:
        return ".jpg"
    if "png" in ct:
        return ".png"
    if "webp" in ct:
        return ".webp"
    if "webm" in ct:
        return ".webm"
    if "ogg" in ct:
        return ".ogv"
    if "quicktime" in ct:
        return ".mov"
    if "mp4" in ct or media_type == "video":
        return ".mp4"
    return ".jpg"


def download_item(
    session: requests.Session,
    item: dict[str, Any],
    out_dir: Path,
    min_w: int,
    min_h: int,
    max_mb: float,
    strict_license: bool,
) -> dict[str, Any]:
    credits_path = out_dir / "CREDITS.json"
    dl_url = item.get("download_url") or ""
    provider = item.get("provider") or "direct"
    mtype = item.get("media_type") or "image"

    if not dl_url and provider == "nasa" and item.get("asset_manifest_url"):
        dl_url = resolve_nasa_asset(session, item["asset_manifest_url"], mtype)
    elif not dl_url and provider == "archive" and item.get("archive_identifier"):
        dl_url, extra = resolve_archive_asset(session, item["archive_identifier"], mtype, max_mb)
        if extra.get("license_url") and not item.get("license_url"):
            item["license_url"] = extra["license_url"]
            if "publicdomain" in extra["license_url"].lower():
                item["license"] = "Public Domain (Internet Archive licenseurl)"
            elif "creativecommons" in extra["license_url"].lower():
                item["license"] = f"Creative Commons ({extra['license_url']})"
        if extra.get("author") and "Unknown creator" in item.get("author", ""):
            item["author"] = extra["author"]

    if not dl_url:
        raise RuntimeError(f"No downloadable URL resolved for item {item.get('id')}")

    if strict_license and provider not in ("direct", "archive") and not is_license_acceptable(item.get("license", ""), strict=True):
        raise RuntimeError(f"License '{item.get('license')}' blocked under strict mode for {item.get('id')}")

    subdir = out_dir / "raw" / ("videos" if mtype == "video" else "images")
    subdir.mkdir(parents=True, exist_ok=True)

    max_bytes = int(max_mb * 1024 * 1024) if max_mb > 0 else 0
    resp = session.get(dl_url, stream=True, timeout=45, allow_redirects=True)
    if resp.status_code in (401, 403, 429):
        raise RuntimeError(
            f"HTTP {resp.status_code} downloading {dl_url} — stopped cleanly (no bypass)."
        )
    resp.raise_for_status()

    ctype = resp.headers.get("Content-Type") or ""
    clen = resp.headers.get("Content-Length")
    if max_bytes and clen and clen.isdigit() and int(clen) > max_bytes:
        resp.close()
        raise RuntimeError(
            f"Remote file exceeds --max-mb ({int(clen) / (1024*1024):.1f} MB > {max_mb} MB): {dl_url}"
        )

    ext = guess_extension(resp.url or dl_url, ctype, mtype)
    fd, tmp_name = tempfile.mkstemp(prefix=".dl_", suffix=ext, dir=str(subdir))
    tmp_path = Path(tmp_name)
    hasher = hashlib.sha256()
    total = 0
    first_chunk = b""
    try:
        with os.fdopen(fd, "wb") as f:
            for chunk in resp.iter_content(chunk_size=1024 * 256):
                if not chunk:
                    continue
                if not first_chunk:
                    first_chunk = chunk[:512]
                    if is_html_or_error_bytes(ctype, first_chunk):
                        raise RuntimeError(
                            f"Received HTML/error response instead of media from {dl_url} ({ctype})."
                        )
                total += len(chunk)
                if max_bytes and total > max_bytes:
                    raise RuntimeError(f"Download exceeded --max-mb ({max_mb} MB); aborted.")
                hasher.update(chunk)
                f.write(chunk)
        if total == 0:
            raise RuntimeError(f"Downloaded 0 bytes from {dl_url}")

        digest = hasher.hexdigest()

        # Validate media integrity & resolution before committing
        info = probe_media(tmp_path)
        w, h = info["width"], info["height"]
        if mtype == "image" and (w < min_w or h < min_h):
            raise RuntimeError(f"Image below minimum resolution ({w}x{h} < {min_w}x{min_h}): {dl_url}")
        if mtype == "video" and (w < min(min_w, 480) or h < min(min_h, 270)):
            raise RuntimeError(f"Video below minimum resolution ({w}x{h}): {dl_url}")

        # SHA-256 deduplication against CREDITS.json
        existing = find_credit_by_sha256(credits_path, digest)
        if existing:
            existing_path = out_dir / existing.get("rel_path", "")
            if existing_path.exists():
                tmp_path.unlink(missing_ok=True)
                return {**existing, "deduplicated": True, "path": str(existing_path)}

        slug = slugify(item.get("title") or item.get("id") or "asset", 42)
        final_name = f"{provider}_{slug}_{digest[:10]}{ext}"
        final_path = subdir / final_name
        os.replace(tmp_path, final_path)

        rel_path = str(final_path.relative_to(out_dir))
        entry: dict[str, Any] = {
            "id": item.get("id") or f"{provider}:{digest[:12]}",
            "filename": final_name,
            "rel_path": rel_path,
            "sha256": digest,
            "bytes": total,
            "media_type": info["media_type"],
            "width": w,
            "height": h,
            "duration_s": info.get("duration_s"),
            "fps": info.get("fps"),
            "codec": info.get("codec"),
            "provider": provider,
            "source_url": item.get("page_url") or dl_url,
            "page_url": item.get("page_url") or dl_url,
            "download_url": dl_url,
            "title": item.get("title") or final_name,
            "author": item.get("author") or "Unknown — verify before publishing",
            "license": item.get("license") or "Unknown — verify before publishing",
            "license_url": item.get("license_url") or "",
            "query": item.get("query") or "",
            "downloaded_at": utc_now_iso(),
            "notes": item.get("description") or "",
        }
        upsert_credit(credits_path, entry)
        return {**entry, "deduplicated": False, "path": str(final_path)}
    except Exception:
        tmp_path.unlink(missing_ok=True)
        raise
    finally:
        resp.close()


# ---------------------------------------------------------------------------
# Easing & Grading Helpers (Signal Monograph Visual DNA)
# ---------------------------------------------------------------------------


def cubic_bezier_y(x: float, x1: float, y1: float, x2: float, y2: float) -> float:
    """Exact cubic-bezier evaluation via Newton-Raphson for t given x."""
    x = max(0.0, min(1.0, x))
    if x <= 0.0:
        return 0.0
    if x >= 1.0:
        return 1.0

    def sample_x(t: float) -> float:
        return ((1 - 3 * x2 + 3 * x1) * t + (3 * x2 - 6 * x1)) * t * t + 3 * x1 * t

    def sample_dx(t: float) -> float:
        return (3 * (1 - 3 * x2 + 3 * x1) * t + 2 * (3 * x2 - 6 * x1)) * t + 3 * x1

    def sample_y(t: float) -> float:
        return ((1 - 3 * y2 + 3 * y1) * t + (3 * y2 - 6 * y1)) * t * t + 3 * y1 * t

    t = x
    for _ in range(8):
        err = sample_x(t) - x
        if abs(err) < 1e-6:
            break
        dx = sample_dx(t)
        if abs(dx) < 1e-6:
            break
        t = max(0.0, min(1.0, t - err / dx))
    return max(0.0, min(1.0, sample_y(t)))


def apply_easing(t: float, name: str) -> float:
    t = max(0.0, min(1.0, t))
    if name == "linear":
        return t
    if name == "ease_out":
        return cubic_bezier_y(t, 0.22, 1.0, 0.36, 1.0)
    if name == "swiss":
        return cubic_bezier_y(t, 0.7, 0.0, 0.2, 1.0)
    if name == "ease_in_out":
        return cubic_bezier_y(t, 0.42, 0.0, 0.58, 1.0)
    return t


def build_vignette_mask(w: int, h: int, strength: float) -> np.ndarray:
    """Float32 vignette multiplier in [1-strength, 1.0], shape (h, w, 1)."""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    nx = (xx - (w - 1) * 0.5) / max(1.0, w * 0.5)
    ny = (yy - (h - 1) * 0.5) / max(1.0, h * 0.5)
    r2 = nx * nx + ny * ny
    # Keep inner ~50% untouched, gentle falloff to corners
    falloff = np.clip((r2 - 0.35) / 1.65, 0.0, 1.0)
    mask = 1.0 - strength * (falloff ** 1.35)
    return mask[:, :, None].astype(np.float32)


def build_halftone_screen(w: int, h: int, cell_px: int = 16) -> np.ndarray:
    """Anti-moiré Ben-Day dot modulation grid (values 0.0..1.0, shape (h, w))."""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    # 45-degree rotated screen eliminates horizontal/vertical banding
    ang = math.radians(45.0)
    ca, sa = math.cos(ang), math.sin(ang)
    rx = xx * ca - yy * sa
    ry = xx * sa + yy * ca
    gx = (np.mod(rx, cell_px) / cell_px) - 0.5
    gy = (np.mod(ry, cell_px) / cell_px) - 0.5
    dist = np.sqrt(gx * gx + gy * gy) / 0.7071  # 0 at cell center, ~1 at corner
    return np.clip(dist, 0.0, 1.0).astype(np.float32)


def write_halftone_overlay_png(out_path: Path, w: int, h: int, cell_px: int = 16, opacity: float = 0.24) -> None:
    """Generate a subtle seamless Ben-Day dot RGBA overlay for FFmpeg compositing."""
    screen = build_halftone_screen(w, h, cell_px=cell_px)
    # Smooth dot mask (dark rings/dots with soft anti-aliased edges)
    dots = np.clip((0.55 - screen) * 6.0, 0.0, 1.0)
    alpha = (dots * opacity * 255.0).astype(np.uint8)
    rgba = np.zeros((h, w, 4), dtype=np.uint8)
    rgba[:, :, :3] = 24  # near-obsidian ink dots (#181818)
    rgba[:, :, 3] = alpha
    Image.fromarray(rgba, mode="RGBA").save(out_path)


def apply_grade_cv(
    frame_bgr: np.ndarray,
    grade: str,
    grain_amount: float,
    vignette_mask: np.ndarray | None,
    halftone_screen: np.ndarray | None,
    rng: np.random.Generator,
) -> np.ndarray:
    """Apply Signal Monograph editorial grade + film grain + vignette (BGR uint8)."""
    if grade == "none" and grain_amount <= 0 and vignette_mask is None:
        return frame_bgr

    img = frame_bgr.astype(np.float32) / 255.0
    if grade != "none":
        # OpenCV BGR -> luminance
        luma = 0.114 * img[:, :, 0] + 0.587 * img[:, :, 1] + 0.299 * img[:, :, 2]
        luma3 = luma[:, :, None]

        if grade == "desat":
            img = luma3 + (img - luma3) * 0.28
            # Mild S-curve contrast
            img = np.clip((img - 0.5) * 1.12 + 0.5, 0.0, 1.0)
        elif grade == "bw":
            g = np.clip((luma - 0.5) * 1.24 + 0.5, 0.0, 1.0)
            g = 0.055 + g * 0.90  # subtle matte blacks & soft whites
            img = np.repeat(g[:, :, None], 3, axis=2)
        elif grade == "bw-halftone":
            g = np.clip((luma - 0.5) * 1.28 + 0.5, 0.0, 1.0)
            if halftone_screen is not None:
                # Soft-blend Ben-Day dot threshold with continuous tone so faces remain legible
                ht = np.clip((g - halftone_screen * 0.72 + 0.20) * 3.0, 0.0, 1.0)
                g = g * 0.62 + ht * 0.38
            # Slight warm museum-paper tint (#EAE6E3 / #1B1A1D)
            b = 0.095 + g * 0.805
            gr = 0.090 + g * 0.820
            r = 0.095 + g * 0.835
            img = np.stack([b, gr, r], axis=2)
        elif grade == "obsidian":
            img = luma3 + (img - luma3) * 0.24
            img = np.clip((img - 0.48) * 1.18 + 0.46, 0.0, 1.0)
            # Matte obsidian #1E1F24 lift in shadows, slight cool slate bias
            shadow_bgr = np.array([0.141, 0.122, 0.118], dtype=np.float32)  # #1E1F24
            img = shadow_bgr + img * (np.array([0.92, 0.91, 0.90], dtype=np.float32) - shadow_bgr)
        elif grade == "parchment":
            img = luma3 + (img - luma3) * 0.26
            img = np.clip((img - 0.5) * 0.94 + 0.52, 0.0, 1.0)
            # Shadows #2A2622 -> Highlights #E7DECF (warm parchment editorial paper)
            shadow_bgr = np.array([0.133, 0.149, 0.165], dtype=np.float32)
            hi_bgr = np.array([0.812, 0.871, 0.906], dtype=np.float32)
            img = shadow_bgr + img * (hi_bgr - shadow_bgr)
        elif grade == "dispatch":
            # Deep #08080C void blacks, crisp high-contrast desaturated cinema
            img = luma3 + (img - luma3) * 0.32
            img = np.clip((img - 0.46) * 1.32 + 0.44, 0.0, 1.0)
            shadow_bgr = np.array([0.047, 0.031, 0.031], dtype=np.float32)
            hi_bgr = np.array([0.953, 0.933, 0.925], dtype=np.float32)
            img = shadow_bgr + img * (hi_bgr - shadow_bgr)
        elif grade == "dossier":
            # Forensic newsprint #1F1F1F charcoal -> #DAD9D4 paper
            g = np.clip((luma - 0.5) * 1.28 + 0.5, 0.0, 1.0)
            shadow_bgr = np.array([0.122, 0.122, 0.122], dtype=np.float32)
            hi_bgr = np.array([0.831, 0.851, 0.855], dtype=np.float32)
            img = shadow_bgr + g[:, :, None] * (hi_bgr - shadow_bgr)

    if vignette_mask is not None:
        img = img * vignette_mask

    if grain_amount > 0:
        sigma = (grain_amount / 100.0) * 0.085
        # Half-res grain upsampled slightly feels more like organic 35mm silver halide
        gh, gw = max(2, img.shape[0] // 2), max(2, img.shape[1] // 2)
        noise = rng.normal(0.0, sigma, (gh, gw)).astype(np.float32)
        noise_full = cv2.resize(noise, (img.shape[1], img.shape[0]), interpolation=cv2.INTER_LINEAR)
        img = img + noise_full[:, :, None]

    return np.clip(img * 255.0 + 0.5, 0, 255).astype(np.uint8)


def ffmpeg_grade_chain(grade: str, grain_amount: float, vignette: bool) -> list[str]:
    """Return FFmpeg video filter clauses for fast native stock-video grading."""
    filters: list[str] = []
    if grade == "desat":
        filters.append("eq=saturation=0.28:contrast=1.08:brightness=0.01")
    elif grade == "bw":
        filters.append("format=gray,eq=contrast=1.22:brightness=0.01,format=yuv420p")
    elif grade == "bw-halftone":
        filters.append("hue=s=0,eq=contrast=1.28:brightness=0.01")
    elif grade == "obsidian":
        filters.append("hue=s=0.24,eq=contrast=1.18:brightness=-0.04")
        filters.append("colorbalance=rs=-0.03:gs=-0.01:bs=0.04:rm=-0.02:bm=0.02")
    elif grade == "parchment":
        filters.append("hue=s=0.26,eq=contrast=0.94:brightness=0.04")
        filters.append("colorbalance=rs=0.05:gs=0.02:bs=-0.05:rh=0.06:gh=0.03:bh=-0.06")
    elif grade == "dispatch":
        filters.append("hue=s=0.32,eq=contrast=1.30:brightness=-0.04")
        filters.append("colorbalance=rs=-0.01:gs=-0.01:bs=0.03")
    elif grade == "dossier":
        filters.append("hue=s=0.05,eq=contrast=1.26:brightness=0.00")
        filters.append("colorbalance=rs=0.02:gs=0.02:bs=-0.01")

    if grain_amount > 0:
        strength = max(1, min(35, int(round(grain_amount * 0.45))))
        filters.append(f"noise=alls={strength}:allf=t+u")
    if vignette:
        filters.append("vignette=angle=PI/5")
    return filters


# ---------------------------------------------------------------------------
# Subcommand Handlers
# ---------------------------------------------------------------------------


def cmd_search(args: argparse.Namespace) -> int:
    session = make_session()
    all_providers: dict[str, Callable[..., list[dict[str, Any]]]] = {
        "wikimedia": search_wikimedia,
        "nasa": search_nasa,
        "archive": search_archive,
        "pexels": search_pexels,
        "pixabay": search_pixabay,
        "unsplash": search_unsplash,
    }
    if args.source == "all":
        selected = ["wikimedia", "nasa", "archive"]
        if os.environ.get("PEXELS_API_KEY"):
            selected.append("pexels")
        if os.environ.get("PIXABAY_API_KEY"):
            selected.append("pixabay")
        if os.environ.get("UNSPLASH_ACCESS_KEY"):
            selected.append("unsplash")
    else:
        selected = [s.strip() for s in args.source.split(",") if s.strip()]
        for s in selected:
            if s not in all_providers:
                print(f"ERROR: Unknown source '{s}'. Choices: all, {', '.join(all_providers)}", file=sys.stderr)
                return 2
            env_map = {
                "pexels": "PEXELS_API_KEY",
                "pixabay": "PIXABAY_API_KEY",
                "unsplash": "UNSPLASH_ACCESS_KEY",
            }
            if s in env_map and not os.environ.get(env_map[s]):
                print(f"NOTICE: {env_map[s]} not set; skipping optional provider '{s}'.", file=sys.stderr)

    results: list[dict[str, Any]] = []
    errors: list[dict[str, str]] = []
    for prov in selected:
        try:
            if prov == "archive":
                hits = search_archive(
                    session,
                    args.query,
                    args.type,
                    args.limit,
                    args.min_width,
                    args.min_height,
                    args.orientation,
                    not args.include_unlicensed,
                    ia_collection=args.ia_collection,
                )
            else:
                hits = all_providers[prov](
                    session,
                    args.query,
                    args.type,
                    args.limit,
                    args.min_width,
                    args.min_height,
                    args.orientation,
                    not args.include_unlicensed,
                )
            results.extend(hits)
        except Exception as exc:
            errors.append({"provider": prov, "error": str(exc)})
            print(f"WARN [{prov}]: {exc}", file=sys.stderr)

    payload = {
        "schema_version": SCHEMA_VERSION,
        "queried_at": utc_now_iso(),
        "query": args.query,
        "type": args.type,
        "sources": selected,
        "count": len(results),
        "errors": errors,
        "results": results,
    }

    if args.save_results:
        out_path = Path(args.save_results).expanduser().resolve()
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    if args.json:
        print(json.dumps(payload, indent=2, ensure_ascii=False))
    else:
        if not results:
            print(f"No results found for '{args.query}' across {selected}.")
            return 0
        print(f"Found {len(results)} result(s) for '{args.query}' ({args.type}):")
        for idx, r in enumerate(results):
            dims = f"{r['width']}x{r['height']}" if r.get("width") and r.get("height") else "resolve-on-dl"
            dur = f" {r['duration_s']}s" if r.get("duration_s") else ""
            print(
                f"  [{idx}] {r['provider']:9s} | {r['media_type']:5s} | {dims:>13s}{dur} | "
                f"{r['title'][:58]} | lic={r['license'][:42]}"
            )
            print(f"       id={r['id']}  page={r['page_url']}")
        if args.save_results:
            print(f"\nSaved manifest: {Path(args.save_results).resolve()}")
    return 0


def cmd_download(args: argparse.Namespace) -> int:
    session = make_session()
    out_dir = Path(args.out_dir).expanduser().resolve()
    items: list[dict[str, Any]] = []

    if args.from_results:
        manifest_path = Path(args.from_results).expanduser().resolve()
        data = json.loads(manifest_path.read_text(encoding="utf-8"))
        all_results = data.get("results", [])
        if args.id:
            items = [r for r in all_results if r.get("id") == args.id]
            if not items:
                print(f"ERROR: No item with id '{args.id}' in {manifest_path}", file=sys.stderr)
                return 2
        elif args.all:
            items = all_results
        else:
            indices = [int(x.strip()) for x in str(args.index).split(",") if x.strip() != ""]
            for i in indices:
                if i < 0 or i >= len(all_results):
                    print(f"ERROR: Index {i} out of range (0..{len(all_results)-1})", file=sys.stderr)
                    return 2
                items.append(all_results[i])
    elif args.url:
        mtype = args.media_type
        if not mtype:
            ext = Path(urllib.parse.urlparse(args.url).path).suffix.lower()
            mtype = "video" if ext in ALLOWED_VIDEO_EXTS else "image"
        items.append(
            {
                "id": f"{args.provider}:{slugify(args.title or Path(urllib.parse.urlparse(args.url).path).stem, 32)}",
                "provider": args.provider,
                "media_type": mtype,
                "title": args.title or Path(urllib.parse.urlparse(args.url).path).name or "direct_download",
                "author": args.author or "Unknown — verify before publishing",
                "license": args.license or "Unknown — verify before publishing",
                "license_url": args.license_url or "",
                "page_url": args.source_url or args.url,
                "download_url": args.url,
                "query": args.query or "",
                "description": args.notes or "",
            }
        )
    else:
        print("ERROR: Provide either --from-results <manifest.json> or --url <url>.", file=sys.stderr)
        return 2

    downloaded: list[dict[str, Any]] = []
    failures = 0
    for item in items:
        try:
            res = download_item(
                session=session,
                item=item,
                out_dir=out_dir,
                min_w=args.min_width,
                min_h=args.min_height,
                max_mb=args.max_mb,
                strict_license=not args.include_unlicensed,
            )
            downloaded.append(res)
            tag = "DEDUP" if res.get("deduplicated") else "SAVED"
            print(
                f"[{tag}] {res['path']} ({res['width']}x{res['height']}, "
                f"sha256={res['sha256'][:12]}..., lic={res['license']})"
            )
        except Exception as exc:
            failures += 1
            print(f"[FAIL] {item.get('id')}: {exc}", file=sys.stderr)

    if args.json:
        print(json.dumps({"downloaded": downloaded, "failures": failures}, indent=2))
    return 1 if failures and not downloaded else 0


def cmd_prep_video(args: argparse.Namespace) -> int:
    ensure_ffmpeg()
    in_path = Path(args.input).expanduser().resolve()
    out_path = Path(args.output).expanduser().resolve()
    out_path.parent.mkdir(parents=True, exist_ok=True)
    if not in_path.exists():
        print(f"ERROR: Input not found: {in_path}", file=sys.stderr)
        return 2

    target_w, target_h = parse_aspect_dims(args.aspect, args.width, args.height)
    crop_box = None if args.no_auto_crop_bars else detect_letterbox_crop(in_path)
    filters: list[str] = []
    if crop_box:
        cx, cy, cw, ch = crop_box
        print(f"Auto-cropping baked black bars: crop={cw}:{ch}:{cx}:{cy}")
        filters.append(f"crop={cw}:{ch}:{cx}:{cy}")

    fx = max(0.0, min(1.0, args.focus_x))
    fy = max(0.0, min(1.0, args.focus_y))
    filters.append(
        f"scale={target_w}:{target_h}:force_original_aspect_ratio=increase,"
        f"crop={target_w}:{target_h}:(in_w-out_w)*{fx:.4f}:(in_h-out_h)*{fy:.4f},"
        f"setsar=1,fps={args.fps}"
    )

    grain = args.grain if args.grain is not None else (0.0 if args.grade == "none" else 14.0)
    filters.extend(ffmpeg_grade_chain(args.grade, grain, args.vignette))

    tmp_halftone: Path | None = None
    try:
        cmd = [FFMPEG, "-y", "-hide_banner", "-loglevel", "error"]
        if args.start is not None:
            cmd += ["-ss", str(args.start)]
        cmd += ["-i", str(in_path)]
        if args.duration is not None:
            cmd += ["-t", str(args.duration)]

        if args.grade == "bw-halftone":
            fd, ht_name = tempfile.mkstemp(prefix=".sm_ht_", suffix=".png")
            os.close(fd)
            tmp_halftone = Path(ht_name)
            cell = max(12, min(22, int(round(min(target_w, target_h) / 68))))
            write_halftone_overlay_png(tmp_halftone, target_w, target_h, cell_px=cell, opacity=0.22)
            cmd += ["-loop", "1", "-i", str(tmp_halftone)]
            vf = f"[0:v]{','.join(filters)}[base];[base][1:v]overlay=0:0:shortest=1,format=yuv420p[vout]"
            cmd += ["-filter_complex", vf, "-map", "[vout]"]
        else:
            filters.append("format=yuv420p")
            cmd += ["-vf", ",".join(filters)]

        if args.keep_audio:
            cmd += ["-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2"]
        else:
            cmd += ["-an"]

        cmd += [
            "-c:v",
            "libx264",
            "-preset",
            args.preset,
            "-crf",
            str(args.crf),
            "-pix_fmt",
            "yuv420p",
            "-movflags",
            "+faststart",
            str(out_path),
        ]
        res = subprocess.run(cmd, capture_output=True, text=True, check=False)
        if res.returncode != 0:
            print(f"ERROR: FFmpeg prep-video failed:\n{res.stderr}", file=sys.stderr)
            return 1
    finally:
        if tmp_halftone:
            tmp_halftone.unlink(missing_ok=True)

    info = probe_media(out_path)
    edge_check = check_frame_edges_black(out_path)
    print(
        f"[PREPPED] {out_path} ({info['width']}x{info['height']}, {info['fps']} fps, "
        f"{info['duration_s']}s, sar={info['sar']}, grade={args.grade}, "
        f"edge_check={'OK' if edge_check['ok'] else 'WARN:' + str(edge_check.get('suspected_dark_edges'))})"
    )

    if args.credits:
        cpath = Path(args.credits).expanduser().resolve()
        parent = find_credit_by_path(cpath, in_path)
        entry = {
            "id": f"prepped:{out_path.stem}",
            "filename": out_path.name,
            "rel_path": str(out_path.relative_to(cpath.parent)) if out_path.is_relative_to(cpath.parent) else str(out_path),
            "sha256": sha256_file(out_path),
            "bytes": out_path.stat().st_size,
            "media_type": "video",
            "width": info["width"],
            "height": info["height"],
            "duration_s": info["duration_s"],
            "fps": info["fps"],
            "codec": info["codec"],
            "provider": parent["provider"] if parent else "derived-video",
            "source_url": parent["source_url"] if parent else str(in_path),
            "title": out_path.stem,
            "author": parent["author"] if parent else "Unknown — verify before publishing",
            "license": parent["license"] if parent else "Derived — inherit source license",
            "license_url": parent.get("license_url", "") if parent else "",
            "derived_from_sha256": parent["sha256"] if parent else sha256_file(in_path),
            "grade": args.grade,
            "downloaded_at": utc_now_iso(),
        }
        upsert_credit(cpath, entry)
    return 0


def _load_still_bgr(path: Path, bg_hex: str) -> np.ndarray:
    with Image.open(path) as im:
        im = ImageOps.exif_transpose(im)
        if im.mode in ("RGBA", "LA") or (im.mode == "P" and "transparency" in im.info):
            rgba = im.convert("RGBA")
            hx = bg_hex.lstrip("#")
            bg_rgb = tuple(int(hx[i : i + 2], 16) for i in (0, 2, 4)) if len(hx) == 6 else (231, 222, 207)
            canvas = Image.new("RGBA", rgba.size, (*bg_rgb, 255))
            canvas.alpha_composite(rgba)
            rgb = canvas.convert("RGB")
        else:
            rgb = im.convert("RGB")
        arr = np.asarray(rgb, dtype=np.uint8)
        return cv2.cvtColor(arr, cv2.COLOR_RGB2BGR)


def _cover_fit_canvas(img_bgr: np.ndarray, target_w: int, target_h: int, overscan: float) -> np.ndarray:
    """Cover-fit image onto working canvas (target * overscan) with zero black edges."""
    sh, sw = img_bgr.shape[:2]
    cw = int(math.ceil(target_w * overscan))
    ch = int(math.ceil(target_h * overscan))
    scale = max(cw / sw, ch / sh)
    nw = max(cw, int(math.ceil(sw * scale)))
    nh = max(ch, int(math.ceil(sh * scale)))
    interp = cv2.INTER_AREA if scale < 1.0 else cv2.INTER_CUBIC
    resized = cv2.resize(img_bgr, (nw, nh), interpolation=interp)
    return resized


def _directional_blur(frame_bgr: np.ndarray, ksize: int) -> np.ndarray:
    if ksize < 3:
        return frame_bgr
    k = ksize if ksize % 2 == 1 else ksize + 1
    kernel = np.zeros((k, k), dtype=np.float32)
    kernel[k // 2, :] = 1.0 / k
    return cv2.filter2D(frame_bgr, -1, kernel, borderType=cv2.BORDER_REPLICATE)


def cmd_animate_still(args: argparse.Namespace) -> int:
    ensure_ffmpeg()
    in_path = Path(args.input).expanduser().resolve()
    out_path = Path(args.output).expanduser().resolve()
    out_path.parent.mkdir(parents=True, exist_ok=True)
    if not in_path.exists():
        print(f"ERROR: Input image not found: {in_path}", file=sys.stderr)
        return 2

    target_w, target_h = parse_aspect_dims(args.aspect, args.width, args.height)
    fps = args.fps
    duration = float(args.duration)
    n_frames = max(2, int(round(duration * fps)))

    default_bg = "#1E1F24" if args.grade in ("obsidian", "dispatch", "dossier") else "#E7DECF"
    img_bgr = _load_still_bgr(in_path, args.bg_color or default_bg)

    move = args.move
    # Default zoom bounds per move
    move_defaults = {
        "ken-burns-in": (1.00, 1.12, "linear"),
        "ken-burns-out": (1.14, 1.00, "linear"),
        "pan-left": (1.14, 1.14, "ease_in_out"),
        "pan-right": (1.14, 1.14, "ease_in_out"),
        "pan-up": (1.14, 1.14, "ease_in_out"),
        "pan-down": (1.14, 1.14, "ease_in_out"),
        "dolly-in": (1.00, 1.22, "ease_out"),
        "dolly-out": (1.24, 1.00, "ease_out"),
        "whip-in": (1.42, 1.00, "ease_out"),
        "focus-rack": (1.00, 1.08, "ease_out"),
        "strobe-plate": (1.02, 1.09, "ease_out"),
    }
    def_z0, def_z1, def_ease = move_defaults[move]
    z0 = args.zoom_start if args.zoom_start is not None else def_z0
    z1 = args.zoom_end if args.zoom_end is not None else def_z1
    easing = args.easing or def_ease

    max_zoom = max(z0, z1, 1.05)
    overscan = min(2.0, max(1.06, max_zoom * 1.08))
    canvas = _cover_fit_canvas(img_bgr, target_w, target_h, overscan=overscan)
    ch, cw = canvas.shape[:2]

    # Normalized focus anchor inside [0, 1]
    fx = max(0.0, min(1.0, args.focus_x))
    fy = max(0.0, min(1.0, args.focus_y))

    grain = args.grain if args.grain is not None else (16.0 if move == "strobe-plate" else (0.0 if args.grade == "none" else 11.0))
    vig_strength = args.vignette_strength if args.vignette else 0.0
    vignette_mask = build_vignette_mask(target_w, target_h, vig_strength) if vig_strength > 0 else None
    ht_cell = max(12, min(22, int(round(min(target_w, target_h) / 68))))
    halftone_screen = build_halftone_screen(target_w, target_h, cell_px=ht_cell) if args.grade == "bw-halftone" else None

    cmd = [
        FFMPEG,
        "-y",
        "-hide_banner",
        "-loglevel",
        "error",
        "-f",
        "rawvideo",
        "-pix_fmt",
        "bgr24",
        "-s",
        f"{target_w}x{target_h}",
        "-r",
        str(fps),
        "-i",
        "-",
        "-vf",
        "setsar=1",
        "-an",
        "-c:v",
        "libx264",
        "-preset",
        args.preset,
        "-crf",
        str(args.crf),
        "-pix_fmt",
        "yuv420p",
        "-movflags",
        "+faststart",
        str(out_path),
    ]

    proc = subprocess.Popen(cmd, stdin=subprocess.PIPE, stderr=subprocess.PIPE)
    assert proc.stdin is not None
    try:
        for i in range(n_frames):
            u = i / max(1, n_frames - 1)
            e = apply_easing(u, easing)
            zoom = z0 + (z1 - z0) * e

            # Base crop size in canvas pixels so zoom=1 fits the largest safe viewport
            base_scale = min(cw / target_w, ch / target_h)
            crop_w = (target_w * base_scale) / zoom
            crop_h = (target_h * base_scale) / zoom
            slack_x = max(0.0, cw - crop_w)
            slack_y = max(0.0, ch - crop_h)

            if move == "pan-left":
                px, py = 1.0 - e, fy
            elif move == "pan-right":
                px, py = e, fy
            elif move == "pan-up":
                px, py = fx, 1.0 - e
            elif move == "pan-down":
                px, py = fx, e
            elif move == "whip-in":
                px = min(1.0, fx + 0.35 * (1.0 - e))
                py = fy
            elif move == "ken-burns-in":
                px = max(0.0, min(1.0, fx + (e - 0.5) * 0.18))
                py = max(0.0, min(1.0, fy + (e - 0.5) * 0.10))
            elif move == "ken-burns-out":
                px = max(0.0, min(1.0, fx - (e - 0.5) * 0.18))
                py = max(0.0, min(1.0, fy - (e - 0.5) * 0.10))
            else:
                px, py = fx, fy

            x0 = slack_x * px
            y0 = slack_y * py

            # Exact float32 affine warp: maps target (0,0)->(x0,y0), (target_w,target_h)->(x0+crop_w,y0+crop_h)
            sx = target_w / crop_w
            sy = target_h / crop_h
            M = np.array([[sx, 0.0, -x0 * sx], [0.0, sy, -y0 * sy]], dtype=np.float32)
            frame = cv2.warpAffine(
                canvas,
                M,
                (target_w, target_h),
                flags=cv2.INTER_CUBIC,
                borderMode=cv2.BORDER_REPLICATE,
            )

            # Optional directional whip blur on opening frames
            if move == "whip-in":
                t_sec = i / fps
                if t_sec < 0.24:
                    amt = (1.0 - t_sec / 0.24) ** 2
                    k = int(round(3 + amt * 26))
                    frame = _directional_blur(frame, k)

            # Focus-rack Z-depth Gaussian blur arrival
            if move == "focus-rack" or args.blur_start > 0 or args.blur_end > 0:
                if move == "focus-rack" and args.blur_start == 0 and args.blur_end == 0:
                    rack_u = min(1.0, (i / fps) / min(0.75, duration * 0.45))
                    sigma = (1.0 - apply_easing(rack_u, "ease_out")) * 14.0
                else:
                    sigma = args.blur_start + (args.blur_end - args.blur_start) * e
                if sigma > 0.35:
                    frame = cv2.GaussianBlur(frame, (0, 0), sigmaX=sigma, sigmaY=sigma)

            # Subtle strobe exposure punch for dispatch beats
            if move == "strobe-plate":
                pulse = 1.0 + (0.14 if i == 0 else 0.07 if i == 1 else 0.0)
                if pulse != 1.0:
                    frame = np.clip(frame.astype(np.float32) * pulse, 0, 255).astype(np.uint8)

            rng = np.random.default_rng(args.seed + i)
            frame = apply_grade_cv(frame, args.grade, grain, vignette_mask, halftone_screen, rng)
            proc.stdin.write(frame.tobytes())
        proc.stdin.close()
        stderr = proc.stderr.read().decode("utf-8", errors="replace") if proc.stderr else ""
        rc = proc.wait()
        if rc != 0:
            print(f"ERROR: FFmpeg animate-still failed (rc={rc}):\n{stderr}", file=sys.stderr)
            return 1
    except BrokenPipeError:
        stderr = proc.stderr.read().decode("utf-8", errors="replace") if proc.stderr else ""
        proc.wait()
        print(f"ERROR: FFmpeg pipe closed early:\n{stderr}", file=sys.stderr)
        return 1

    info = probe_media(out_path)
    edge_check = check_frame_edges_black(out_path)
    print(
        f"[ANIMATED] {out_path} ({info['width']}x{info['height']}, {info['fps']} fps, "
        f"{info['duration_s']}s, move={move}, grade={args.grade}, easing={easing}, "
        f"edge_check={'OK' if edge_check['ok'] else 'WARN:' + str(edge_check.get('suspected_dark_edges'))})"
    )

    if args.credits:
        cpath = Path(args.credits).expanduser().resolve()
        parent = find_credit_by_path(cpath, in_path)
        is_nano = args.origin == "nano-banana" or "generated" in str(in_path).split(os.sep)
        entry = {
            "id": f"animated:{out_path.stem}",
            "filename": out_path.name,
            "rel_path": str(out_path.relative_to(cpath.parent)) if out_path.is_relative_to(cpath.parent) else str(out_path),
            "sha256": sha256_file(out_path),
            "bytes": out_path.stat().st_size,
            "media_type": "video",
            "width": info["width"],
            "height": info["height"],
            "duration_s": info["duration_s"],
            "fps": info["fps"],
            "codec": info["codec"],
            "provider": parent["provider"] if parent else ("nano-banana" if is_nano else "local-still"),
            "source_url": parent["source_url"] if parent else ("generate_image (Nano Banana)" if is_nano else str(in_path)),
            "title": out_path.stem,
            "author": parent["author"] if parent else ("AI-generated via Nano Banana (zero baked text)" if is_nano else "Local asset"),
            "license": parent["license"] if parent else ("AI-generated (Nano Banana)" if is_nano else "User/local asset — verify rights"),
            "license_url": parent.get("license_url", "") if parent else "",
            "derived_from_sha256": parent["sha256"] if parent else sha256_file(in_path),
            "move": move,
            "grade": args.grade,
            "downloaded_at": utc_now_iso(),
        }
        upsert_credit(cpath, entry)
    return 0


def cmd_credits(args: argparse.Namespace) -> int:
    cpath = Path(args.credits_file).expanduser().resolve()
    if not cpath.exists():
        print(f"No CREDITS.json found at {cpath}")
        return 0
    data = load_credits(cpath)
    assets = data.get("assets", [])
    print(f"CREDITS ledger: {cpath} ({len(assets)} asset(s), updated {data.get('updated_at')})")
    mismatches = 0
    missing = 0
    for a in assets:
        p = cpath.parent / a.get("rel_path", "")
        status = ""
        if args.verify:
            if not p.exists():
                status = " [MISSING]"
                missing += 1
            else:
                actual = sha256_file(p)
                if actual != a.get("sha256"):
                    status = " [SHA256 MISMATCH]"
                    mismatches += 1
                else:
                    status = " [OK]"
        print(
            f"  - {a.get('provider', '?'):11s} | {a.get('media_type', '?'):5s} | "
            f"{a.get('width', '?')}x{a.get('height', '?')} | {a.get('filename', '?')} | "
            f"lic={a.get('license', 'unknown')[:40]}{status}"
        )
    if args.verify:
        print(f"Verify summary: ok={len(assets)-missing-mismatches}, missing={missing}, mismatches={mismatches}")
        return 1 if (missing or mismatches) else 0
    return 0


# ---------------------------------------------------------------------------
# CLI Definition
# ---------------------------------------------------------------------------


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(
        prog="fetch_stock.py",
        description="Signal Monograph v2 free stock sourcing, grading, and still-animation pipeline.",
    )
    sub = p.add_subparsers(dest="command", required=True)

    # search
    ps = sub.add_parser("search", help="Search free open stock APIs (no keys required by default).")
    ps.add_argument("query", help="Search terms.")
    ps.add_argument("--source", default="all", help="all | wikimedia | nasa | archive | pexels | pixabay | unsplash (comma-separated allowed).")
    ps.add_argument("--type", choices=("image", "video", "all"), default="all", help="Media type filter.")
    ps.add_argument("--limit", type=int, default=6, help="Max results per source.")
    ps.add_argument("--min-width", type=int, default=800, help="Min width for images (videos use <=480 floor).")
    ps.add_argument("--min-height", type=int, default=450, help="Min height for images.")
    ps.add_argument("--orientation", choices=("any", "landscape", "portrait", "square"), default="any")
    ps.add_argument("--ia-collection", default=None, help="Optional Internet Archive collection (e.g. prelinger, nasa).")
    ps.add_argument("--include-unlicensed", action="store_true", help="Include items lacking explicit PD/CC metadata (manual review required).")
    ps.add_argument("--save-results", default=None, help="Save normalized results to JSON manifest.")
    ps.add_argument("--json", action="store_true", help="Print JSON output to stdout.")
    ps.set_defaults(func=cmd_search)

    # download
    pd = sub.add_parser("download", help="Download stock media with SHA-256 dedup, resolution check, and CREDITS.json logging.")
    pd.add_argument("--from-results", default=None, help="Path to JSON manifest created by search --save-results.")
    pd.add_argument("--index", default="0", help="Result index or comma-separated indices (e.g. 0,2).")
    pd.add_argument("--id", default=None, help="Exact item id from manifest.")
    pd.add_argument("--all", action="store_true", help="Download all items in manifest.")
    pd.add_argument("--url", default=None, help="Direct download URL (non-manifest mode).")
    pd.add_argument("--provider", default="direct", help="Provider label for --url mode.")
    pd.add_argument("--media-type", choices=("image", "video"), default=None)
    pd.add_argument("--title", default=None)
    pd.add_argument("--author", default=None)
    pd.add_argument("--license", default=None)
    pd.add_argument("--license-url", default=None)
    pd.add_argument("--source-url", default=None)
    pd.add_argument("--query", default=None)
    pd.add_argument("--notes", default=None)
    pd.add_argument("--out-dir", default=str(DEFAULT_CACHE_DIR), help="Media cache root (holds raw/ and CREDITS.json).")
    pd.add_argument("--min-width", type=int, default=640)
    pd.add_argument("--min-height", type=int, default=360)
    pd.add_argument("--max-mb", type=float, default=120.0, help="Max download size in MB (0 = unlimited).")
    pd.add_argument("--include-unlicensed", action="store_true", help="Allow items without strict PD/CC label (manual review required).")
    pd.add_argument("--json", action="store_true")
    pd.set_defaults(func=cmd_download)

    # prep-video
    pv = sub.add_parser("prep-video", help="Crop/scale video to native aspect ratio (zero letterbox bars) + editorial grade.")
    pv.add_argument("input", help="Input video file path.")
    pv.add_argument("-o", "--output", required=True, help="Output MP4 path.")
    pv.add_argument("--aspect", default="16:9", choices=sorted(ASPECT_PRESETS), help="Target native aspect ratio.")
    pv.add_argument("--width", type=int, default=None, help="Custom width override.")
    pv.add_argument("--height", type=int, default=None, help="Custom height override.")
    pv.add_argument("--fps", type=int, default=30, help="Target FPS.")
    pv.add_argument("--start", type=float, default=None, help="Trim start offset (seconds).")
    pv.add_argument("--duration", type=float, default=None, help="Trim duration (seconds).")
    pv.add_argument("--focus-x", type=float, default=0.5, help="Horizontal crop anchor [0..1].")
    pv.add_argument("--focus-y", type=float, default=0.5, help="Vertical crop anchor [0..1].")
    pv.add_argument("--no-auto-crop-bars", action="store_true", help="Disable auto-removal of baked black bars.")
    pv.add_argument("--grade", choices=GRADES, default="none", help="Editorial color/surface grade.")
    pv.add_argument("--grain", type=float, default=None, help="Film grain amount [0..100].")
    pv.add_argument("--vignette", action="store_true", help="Add subtle radial vignette.")
    pv.add_argument("--keep-audio", action="store_true", help="Preserve source audio (default strips for clean B-roll).")
    pv.add_argument("--preset", default="medium")
    pv.add_argument("--crf", type=int, default=18)
    pv.add_argument("--credits", default=None, help="Optional CREDITS.json path to record derived clip.")
    pv.set_defaults(func=cmd_prep_video)

    # animate-still
    pa = sub.add_parser("animate-still", help="Animate any static photo or Nano Banana PNG into smooth B-roll MP4.")
    pa.add_argument("input", help="Input image path (JPG/PNG/WebP).")
    pa.add_argument("-o", "--output", required=True, help="Output MP4 path.")
    pa.add_argument("--aspect", default="16:9", choices=sorted(ASPECT_PRESETS))
    pa.add_argument("--width", type=int, default=None)
    pa.add_argument("--height", type=int, default=None)
    pa.add_argument("--duration", type=float, default=3.0, help="Output duration in seconds.")
    pa.add_argument("--fps", type=int, default=30)
    pa.add_argument("--move", choices=ANIMATE_MOVES, default="ken-burns-in")
    pa.add_argument("--easing", choices=EASINGS, default=None, help="Override easing curve.")
    pa.add_argument("--zoom-start", type=float, default=None)
    pa.add_argument("--zoom-end", type=float, default=None)
    pa.add_argument("--focus-x", type=float, default=0.5)
    pa.add_argument("--focus-y", type=float, default=0.5)
    pa.add_argument("--blur-start", type=float, default=0.0, help="Opening Gaussian blur sigma.")
    pa.add_argument("--blur-end", type=float, default=0.0, help="Ending Gaussian blur sigma.")
    pa.add_argument("--grade", choices=GRADES, default="none")
    pa.add_argument("--grain", type=float, default=None, help="Film grain amount [0..100].")
    pa.add_argument("--vignette", action="store_true")
    pa.add_argument("--vignette-strength", type=float, default=0.34)
    pa.add_argument("--bg-color", default=None, help="RGBA composite background hex (default matches grade polarity).")
    pa.add_argument("--seed", type=int, default=42, help="Deterministic RNG seed for film grain.")
    pa.add_argument("--origin", default="auto", choices=("auto", "nano-banana", "stock", "local"), help="Credit origin tag.")
    pa.add_argument("--preset", default="medium")
    pa.add_argument("--crf", type=int, default=18)
    pa.add_argument("--credits", default=None, help="Optional CREDITS.json path to record derived clip.")
    pa.set_defaults(func=cmd_animate_still)

    # credits
    pc = sub.add_parser("credits", help="Inspect or SHA-256 verify CREDITS.json ledger.")
    pc.add_argument("--credits-file", default=str(DEFAULT_CACHE_DIR / "CREDITS.json"))
    pc.add_argument("--verify", action="store_true", help="Re-hash files on disk and check against ledger.")
    pc.set_defaults(func=cmd_credits)

    return p


def main() -> int:
    parser = build_parser()
    args = parser.parse_args()
    return args.func(args)


if __name__ == "__main__":
    raise SystemExit(main())
