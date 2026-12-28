#!/usr/bin/env python3
"""Harvest genuine colored ASS/SSA fansub styles and inline color tags.

Strictly discards monochrome white/gray/black styles and transparent/vector lines.
Converts ASS &HAABBGGRR colors (little-endian BGR + inverted alpha) to sRGB and
CIE-L*a*b* (L*, a*, b*, C*, h°), deduplicates perceptually, and writes a clean
JSONL dataset to ml/dataset/colored_subtitles_corpus.jsonl.
"""

from __future__ import annotations

import json
import math
import os
import re
import shutil
from collections import Counter, defaultdict
from pathlib import Path
from typing import Dict, List, Optional, Tuple

REPO_ROOT = Path(__file__).resolve().parent.parent
STAGING_ROOT = Path("/tmp/vela_ass_staging")
OUTPUT_JSONL = REPO_ROOT / "ml" / "dataset" / "colored_subtitles_corpus.jsonl"
FIXTURES_DIR = REPO_ROOT / "test_fixtures" / "subtitles" / "colored_samples"

MIN_CHROMA = 14.0
MIN_WCAG_CONTRAST = 2.8
MIN_OUTLINE_WIDTH = 0.5
MAX_ALPHA = 127  # ASS alpha: 0 = opaque, 255 = fully transparent

INLINE_COLOR_RE = re.compile(r"\\([134]?c)&H([0-9A-Fa-f]{1,8})&")
VECTOR_DRAW_RE = re.compile(r"\\p[1-9]\b")
BORD_RE = re.compile(r"\\bord([0-9.]+)")
SHAD_RE = re.compile(r"\\shad([0-9.]+)")

SOURCE_LABELS = {
    "tidal": "winddramon/Tidal-Fansub",
    "elite": "EliteFansub/Fansub",
    "karaoke481": "Seekladoom/Aegisub-Karaoke-Effect-481-Templates",
    "arabic_fx": "kakashi1987/aegisub-lua-pyonfx-karaoke-fx-collection",
    "ytsub": "arcusmaximus/YTSubConverter",
    "toa": "Toa-of-Gallifrey/Fansubs",
    "opensubs": "MatheusGrilo/OpenSubs",
    "one_pace": "one-pace/one-pace-public-subtitles",
    "lksub": "qiusj759039257/LKSUB",
    "sweetsub": "SweetSub/SweetSub",
}


def parse_ass_color(raw: str) -> Optional[Tuple[int, int, int, int]]:
    """Parse ASS &HAABBGGRR (or &HBBGGRR&) into (r, g, b, alpha)."""
    s = raw.strip()
    if s.startswith("&H") or s.startswith("&h"):
        s = s[2:]
    s = s.rstrip("&").strip()
    if not s or not re.fullmatch(r"[0-9A-Fa-f]{1,8}", s):
        return None
    val = int(s, 16)
    alpha = (val >> 24) & 0xFF
    b = (val >> 16) & 0xFF
    g = (val >> 8) & 0xFF
    r = val & 0xFF
    return (r, g, b, alpha)


def rgb_to_hex(r: int, g: int, b: int) -> str:
    return f"#{r:02X}{g:02X}{b:02X}"


def srgb_to_linear(c: int) -> float:
    v = c / 255.0
    return ((v + 0.055) / 1.055) ** 2.4 if v > 0.04045 else v / 12.92


def relative_luminance(r: int, g: int, b: int) -> float:
    return (
        0.2126 * srgb_to_linear(r)
        + 0.7152 * srgb_to_linear(g)
        + 0.0722 * srgb_to_linear(b)
    )


def wcag_contrast(c1: Tuple[int, int, int], c2: Tuple[int, int, int]) -> float:
    l1 = relative_luminance(*c1)
    l2 = relative_luminance(*c2)
    hi = max(l1, l2)
    lo = min(l1, l2)
    return (hi + 0.05) / (lo + 0.05)


def rgb_to_lab(r: int, g: int, b: int) -> Tuple[float, float, float, float, float]:
    """Convert sRGB (0..255) to CIE-L*a*b* plus Chroma C* and Hue angle (deg 0..360)."""
    lr = srgb_to_linear(r)
    lg = srgb_to_linear(g)
    lb = srgb_to_linear(b)

    x = (lr * 0.4124564 + lg * 0.3575761 + lb * 0.1804375) / 0.95047
    y = (lr * 0.2126729 + lg * 0.7151522 + lb * 0.0721750) / 1.00000
    z = (lr * 0.0193339 + lg * 0.1191920 + lb * 0.9503041) / 1.08883

    def f(t: float) -> float:
        return t ** (1.0 / 3.0) if t > 0.008856 else (7.787 * t) + (16.0 / 116.0)

    fx, fy, fz = f(x), f(y), f(z)
    L = (116.0 * fy) - 16.0
    a = 500.0 * (fx - fy)
    b_val = 200.0 * (fy - fz)
    chroma = math.hypot(a, b_val)
    hue = math.degrees(math.atan2(b_val, a)) % 360.0
    return (L, a, b_val, chroma, hue)


def read_text_safely(path: Path) -> Optional[str]:
    try:
        raw = path.read_bytes()
    except OSError:
        return None
    if len(raw) > 2_000_000 or len(raw) < 40:
        return None
    if raw.startswith(b"\xff\xfe") or raw.startswith(b"\xfe\xff"):
        try:
            return raw.decode("utf-16")
        except UnicodeDecodeError:
            pass
    for enc in ("utf-8-sig", "utf-8", "cp1256", "cp1252", "gb18030", "shift_jis", "latin-1"):
        try:
            return raw.decode(enc)
        except UnicodeDecodeError:
            continue
    return None


def safe_float(val: str, default: float = 0.0) -> float:
    try:
        return float(val.strip())
    except (ValueError, TypeError):
        return default


def parse_ass_file(path: Path, source_repo: str, rel_file: str) -> List[dict]:
    text = read_text_safely(path)
    if not text:
        return []

    section = ""
    style_fields: List[str] = []
    event_fields: List[str] = []
    styles_by_name: Dict[str, dict] = {}
    extracted: List[dict] = []

    for raw_line in text.splitlines():
        line = raw_line.strip()
        if not line or line.startswith(";"):
            continue
        if line.startswith("[") and line.endswith("]"):
            section = line.lower()
            continue

        if section in ("[v4+ styles]", "[v4 styles]"):
            if line.lower().startswith("format:"):
                style_fields = [f.strip().lower() for f in line.split(":", 1)[1].split(",")]
            elif line.lower().startswith("style:"):
                payload = line.split(":", 1)[1]
                parts = [p.strip() for p in payload.split(",")]
                fields = style_fields or [
                    "name", "fontname", "fontsize", "primarycolour", "secondarycolour",
                    "outlinecolour", "backcolour", "bold", "italic", "underline",
                    "strikeout", "scalex", "scaley", "spacing", "angle", "borderstyle",
                    "outline", "shadow", "alignment", "marginl", "marginr", "marginv", "encoding",
                ]
                if len(parts) < 7:
                    continue
                row = {fields[i]: parts[i] for i in range(min(len(fields), len(parts)))}
                style_name = row.get("name", "Default")
                primary = parse_ass_color(row.get("primarycolour", ""))
                outline = parse_ass_color(row.get("outlinecolour", ""))
                shadow = parse_ass_color(row.get("backcolour", ""))
                if primary is None or outline is None:
                    continue
                if shadow is None:
                    shadow = (0, 0, 0, 128)
                outline_w = safe_float(row.get("outline", "2.0"), 2.0)
                shadow_d = safe_float(row.get("shadow", "1.0"), 1.0)
                styles_by_name[style_name.lower()] = {
                    "style_name": style_name,
                    "primary": primary,
                    "outline": outline,
                    "shadow": shadow,
                    "outline_w": outline_w,
                    "shadow_d": shadow_d,
                }
                rec = build_colored_record(
                    source_repo=source_repo,
                    rel_file=rel_file,
                    style_name=style_name,
                    primary=primary,
                    outline=outline,
                    shadow=shadow,
                    outline_w=outline_w,
                    shadow_d=shadow_d,
                )
                if rec is not None:
                    extracted.append(rec)

        elif section == "[events]":
            if line.lower().startswith("format:"):
                event_fields = [f.strip().lower() for f in line.split(":", 1)[1].split(",")]
            elif line.lower().startswith("dialogue:"):
                payload = line.split(":", 1)[1]
                fields = event_fields or [
                    "layer", "start", "end", "style", "name",
                    "marginl", "marginr", "marginv", "effect", "text",
                ]
                text_idx = fields.index("text") if "text" in fields else len(fields) - 1
                parts = payload.split(",", text_idx)
                if len(parts) <= text_idx:
                    continue
                diag_text = parts[text_idx]
                if VECTOR_DRAW_RE.search(diag_text):
                    continue
                if "c&H" not in diag_text and "c&h" not in diag_text:
                    continue
                matches = INLINE_COLOR_RE.findall(diag_text)
                if not matches:
                    continue

                style_idx = fields.index("style") if "style" in fields else -1
                style_key = parts[style_idx].strip().lower() if 0 <= style_idx < len(parts) else ""
                base = styles_by_name.get(style_key)
                if base is None:
                    primary = (255, 255, 255, 0)
                    outline = (0, 0, 0, 0)
                    shadow = (0, 0, 0, 128)
                    outline_w = 2.2
                    shadow_d = 1.0
                    style_name = "inline"
                else:
                    primary = base["primary"]
                    outline = base["outline"]
                    shadow = base["shadow"]
                    outline_w = base["outline_w"]
                    shadow_d = base["shadow_d"]
                    style_name = f"{base['style_name']}+inline"

                for tag, hex_val in matches:
                    parsed = parse_ass_color(f"&H{hex_val}&")
                    if parsed is None:
                        continue
                    if tag in ("c", "1c"):
                        primary = parsed
                    elif tag == "3c":
                        outline = parsed
                    elif tag == "4c":
                        shadow = parsed

                bm = BORD_RE.search(diag_text)
                if bm:
                    outline_w = safe_float(bm.group(1), outline_w)
                sm = SHAD_RE.search(diag_text)
                if sm:
                    shadow_d = safe_float(sm.group(1), shadow_d)

                rec = build_colored_record(
                    source_repo=source_repo,
                    rel_file=rel_file,
                    style_name=style_name,
                    primary=primary,
                    outline=outline,
                    shadow=shadow,
                    outline_w=outline_w,
                    shadow_d=shadow_d,
                )
                if rec is not None:
                    extracted.append(rec)

    return extracted


def build_colored_record(
    *,
    source_repo: str,
    rel_file: str,
    style_name: str,
    primary: Tuple[int, int, int, int],
    outline: Tuple[int, int, int, int],
    shadow: Tuple[int, int, int, int],
    outline_w: float,
    shadow_d: float,
) -> Optional[dict]:
    pr, pg, pb, pa = primary
    or_, og, ob, oa = outline
    sr, sg, sb, sa = shadow

    if pa > MAX_ALPHA or oa > MAX_ALPHA:
        return None
    if outline_w < MIN_OUTLINE_WIDTH or outline_w > 16.0:
        return None

    pL, pA, pB, pC, pH = rgb_to_lab(pr, pg, pb)
    oL, oA, oB, oC, oH = rgb_to_lab(or_, og, ob)
    sL, sA, sB, sC, sH = rgb_to_lab(sr, sg, sb)

    if max(pC, oC) < MIN_CHROMA:
        return None

    contrast = wcag_contrast((pr, pg, pb), (or_, og, ob))
    if contrast < MIN_WCAG_CONTRAST:
        return None

    if pC >= MIN_CHROMA and oC >= MIN_CHROMA:
        color_role = "dual_colored"
    elif pC >= MIN_CHROMA:
        color_role = "primary_colored"
    else:
        color_role = "outline_colored"

    return {
        "source_repo": source_repo,
        "file": rel_file,
        "style_name": style_name[:60],
        "primary_hex": rgb_to_hex(pr, pg, pb),
        "outline_hex": rgb_to_hex(or_, og, ob),
        "shadow_hex": rgb_to_hex(sr, sg, sb),
        "primary_lab": [round(pL, 3), round(pA, 3), round(pB, 3)],
        "outline_lab": [round(oL, 3), round(oA, 3), round(oB, 3)],
        "shadow_lab": [round(sL, 3), round(sA, 3), round(sB, 3)],
        "primary_chroma": round(pC, 3),
        "outline_chroma": round(oC, 3),
        "dominant_hue": round(pH if pC >= oC else oH, 2),
        "outline_width": round(min(outline_w, 8.0), 3),
        "shadow_depth": round(min(max(shadow_d, 0.0), 6.0), 3),
        "wcag_contrast": round(contrast, 3),
        "color_role": color_role,
    }


def copy_sample_fixtures(rich_files: List[Tuple[int, Path, str]]) -> List[str]:
    FIXTURES_DIR.mkdir(parents=True, exist_ok=True)
    # Remove any old fixtures to keep reproducible
    for old in FIXTURES_DIR.glob("*.ass"):
        old.unlink()
    copied: List[str] = []
    seen_repos = set()
    # Pick compact files (< 120KB) with diverse colored styles
    for count, path, repo_key in sorted(rich_files, key=lambda x: (-x[0], x[1].stat().st_size)):
        if len(copied) >= 4:
            break
        if path.stat().st_size > 120_000 or count < 3:
            continue
        if repo_key in seen_repos and len(rich_files) > 10:
            continue
        seen_repos.add(repo_key)
        safe_name = f"{len(copied)+1}_{repo_key}_{re.sub(r'[^A-Za-z0-9_.-]+', '_', path.name)}"
        if not safe_name.endswith(".ass"):
            safe_name += ".ass"
        dst = FIXTURES_DIR / safe_name[:70]
        if not dst.name.endswith(".ass"):
            dst = dst.with_suffix(".ass")
        shutil.copyfile(path, dst)
        copied.append(str(dst.relative_to(REPO_ROOT)))
    return copied


def main() -> None:
    OUTPUT_JSONL.parent.mkdir(parents=True, exist_ok=True)
    if not STAGING_ROOT.exists():
        raise SystemExit(f"Staging directory not found: {STAGING_ROOT}")

    ass_files: List[Tuple[str, Path]] = []
    for repo_dir in sorted(STAGING_ROOT.iterdir()):
        if not repo_dir.is_dir():
            continue
        repo_key = repo_dir.name
        found = list(repo_dir.rglob("*.ass")) + list(repo_dir.rglob("*.ssa"))
        # Scan all available ASS/SSA files (bounded safely at 1200 per repo)
        found = sorted(found)[:1200]
        for p in found:
            ass_files.append((repo_key, p))

    print(f"Scanning {len(ass_files)} ASS/SSA files across {len(list(STAGING_ROOT.iterdir()))} staged repos...")

    dedup: Dict[Tuple[int, ...], dict] = {}
    counts: Counter[Tuple[int, ...]] = Counter()
    raw_total = 0
    per_repo_raw: Counter[str] = Counter()
    rich_files: List[Tuple[int, Path, str]] = []

    for repo_key, path in ass_files:
        source_repo = SOURCE_LABELS.get(repo_key, repo_key)
        rel_file = str(path.relative_to(STAGING_ROOT / repo_key))
        recs = parse_ass_file(path, source_repo, rel_file)
        if recs:
            # Count unique style colors inside this file for fixture selection
            uniq_hex = {(r["primary_hex"], r["outline_hex"]) for r in recs}
            rich_files.append((len(uniq_hex), path, repo_key))
        for r in recs:
            raw_total += 1
            per_repo_raw[source_repo] += 1
            pL, pA, pB = r["primary_lab"]
            oL, oA, oB = r["outline_lab"]
            key = (
                int(round(pL / 2.0)),
                int(round(pA / 2.0)),
                int(round(pB / 2.0)),
                int(round(oL / 2.0)),
                int(round(oA / 2.0)),
                int(round(oB / 2.0)),
            )
            counts[key] += 1
            if key not in dedup or r["wcag_contrast"] > dedup[key]["wcag_contrast"]:
                dedup[key] = r

    records = []
    hue_sectors = defaultdict(int)
    role_counts = Counter()
    repo_unique = Counter()

    for key, rec in dedup.items():
        c = counts[key]
        rec = dict(rec)
        rec["count"] = c
        rec["sample_weight"] = round(math.log1p(c), 4)
        records.append(rec)
        sector = int(rec["dominant_hue"] // 30) % 12
        hue_sectors[sector] += 1
        role_counts[rec["color_role"]] += 1
        repo_unique[rec["source_repo"]] += 1

    records.sort(key=lambda r: (-r["count"], r["source_repo"], r["primary_hex"]))

    with OUTPUT_JSONL.open("w", encoding="utf-8") as fh:
        for rec in records:
            fh.write(json.dumps(rec, ensure_ascii=False) + "\n")

    copied_fixtures = copy_sample_fixtures(rich_files)

    print(f"Raw colored entries found: {raw_total}")
    print(f"Unique perceptually deduplicated colored styles: {len(records)}")
    print(f"Color roles: {dict(role_counts)}")
    print(f"Per-repo raw counts: {dict(per_repo_raw)}")
    print(f"Per-repo unique counts: {dict(repo_unique)}")
    print("Hue sector coverage (12 x 30°):")
    for sec in range(12):
        print(f"  {sec*30:3d}°-{(sec+1)*30:3d}°: {hue_sectors[sec]}")
    print(f"Saved corpus to: {OUTPUT_JSONL}")
    print(f"Copied sample fixtures: {copied_fixtures}")

    # Sanity check ASS color conversion against Tidal-Fansub Applejack & Rainbow Dash
    print("\nASS Color Conversion Sanity Check:")
    for label, ass_str in [("AJ (&H0053B4FF)", "&H0053B4FF"), ("RD (&H00FCE5AB)", "&H00FCE5AB")]:
        p = parse_ass_color(ass_str)
        if p:
            print(f"  {label} -> {rgb_to_hex(p[0], p[1], p[2])} (alpha={p[3]})")


if __name__ == "__main__":
    main()
