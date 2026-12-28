#!/usr/bin/env python3
"""Train VelaColorNet: Multi-task perceptual neural network for real-time
speaking-character hair/eye subtitle coloring.

Trains on authentic colored ASS/SSA fansub styles harvested from classic public
fansub repositories (ml/dataset/colored_subtitles_corpus.jsonl) combined with
high-precision character hair/eye anchor palettes.

Benchmarks 4 models on a stratified 80/20 held-out test split (+ 5-fold CV):
  1. HeuristicBaseline
  2. RidgeRegression (scikit-learn)
  3. HistGradientBoostingRegressor (scikit-learn)
  4. VelaColorNet (Residual Multi-Task MLP with Perceptual Hue & WCAG Loss)

Exports:
  - assets/ml/vela_character_color_model.json
  - packages/ai/lib/ml/vela_color_net_weights.dart
  - ml/MODEL_CARD.md
"""

from __future__ import annotations

import json
import math
import time
from collections import Counter
from datetime import datetime, timezone
from pathlib import Path
from typing import Dict, List, Tuple

import numpy as np
from sklearn.ensemble import HistGradientBoostingRegressor
from sklearn.linear_model import Ridge
from sklearn.model_selection import StratifiedKFold

REPO_ROOT = Path(__file__).resolve().parent.parent
CORPUS_PATH = REPO_ROOT / "ml" / "dataset" / "colored_subtitles_corpus.jsonl"
MODEL_JSON_PATH = REPO_ROOT / "assets" / "ml" / "vela_character_color_model.json"
DART_WEIGHTS_PATH = REPO_ROOT / "packages" / "ai" / "lib" / "ml" / "vela_color_net_weights.dart"
MODEL_CARD_PATH = REPO_ROOT / "ml" / "MODEL_CARD.md"

SEED = 42
MODEL_VERSION = "1.0.0"

# ─────────────────────────────────────────────────────────────────────────────
# Color Space Utilities (exact parity with Dart LabColor)
# ─────────────────────────────────────────────────────────────────────────────

def srgb_to_linear(c: float) -> float:
    v = max(0.0, min(1.0, c / 255.0))
    return ((v + 0.055) / 1.055) ** 2.4 if v > 0.04045 else v / 12.92


def linear_to_srgb_vec(v: np.ndarray) -> np.ndarray:
    c = np.clip(v, 0.0, 1.0)
    out = np.where(c > 0.0031308, 1.055 * (c ** (1.0 / 2.4)) - 0.055, 12.92 * c)
    return np.clip(np.round(out * 255.0), 0, 255).astype(np.int32)


def hex_to_rgb(h: str) -> Tuple[int, int, int]:
    s = h.lstrip("#")
    return (int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16))


def rgb_to_lab(r: int, g: int, b: int) -> np.ndarray:
    lr, lg, lb = srgb_to_linear(r), srgb_to_linear(g), srgb_to_linear(b)
    x = (lr * 0.4124564 + lg * 0.3575761 + lb * 0.1804375) / 0.95047
    y = (lr * 0.2126729 + lg * 0.7151522 + lb * 0.0721750) / 1.00000
    z = (lr * 0.0193339 + lg * 0.1191920 + lb * 0.9503041) / 1.08883

    def f(t: float) -> float:
        return t ** (1.0 / 3.0) if t > 0.008856 else (7.787 * t) + (16.0 / 116.0)

    fx, fy, fz = f(x), f(y), f(z)
    return np.array([(116.0 * fy) - 16.0, 500.0 * (fx - fy), 200.0 * (fy - fz)], dtype=np.float64)


def lab_to_rgb_batch(lab: np.ndarray) -> np.ndarray:
    """Convert (..., 3) CIE-L*a*b* array to (..., 3) uint8/int32 sRGB."""
    L = np.clip(lab[..., 0], 0.0, 100.0)
    a = np.clip(lab[..., 1], -128.0, 127.0)
    b = np.clip(lab[..., 2], -128.0, 127.0)

    fy = (L + 16.0) / 116.0
    fx = (a / 500.0) + fy
    fz = fy - (b / 200.0)

    def f_inv(t: np.ndarray) -> np.ndarray:
        return np.where(t > 0.206893, t ** 3.0, (t - 16.0 / 116.0) / 7.787)

    x = f_inv(fx) * 0.95047
    y = f_inv(fy) * 1.00000
    z = f_inv(fz) * 1.08883

    lr = x * 3.2404542 + y * -1.5371385 + z * -0.4985314
    lg = x * -0.9692660 + y * 1.8760108 + z * 0.0415560
    lb = x * 0.0556434 + y * -0.2040259 + z * 1.0572252

    r = linear_to_srgb_vec(lr)
    g = linear_to_srgb_vec(lg)
    bl = linear_to_srgb_vec(lb)
    return np.stack([r, g, bl], axis=-1)


def wcag_contrast_batch(rgb1: np.ndarray, rgb2: np.ndarray) -> np.ndarray:
    def lum(rgb: np.ndarray) -> np.ndarray:
        v = rgb.astype(np.float64) / 255.0
        lin = np.where(v <= 0.04045, v / 12.92, ((v + 0.055) / 1.055) ** 2.4)
        return 0.2126 * lin[..., 0] + 0.7152 * lin[..., 1] + 0.0722 * lin[..., 2]

    l1 = lum(rgb1)
    l2 = lum(rgb2)
    hi = np.maximum(l1, l2)
    lo = np.minimum(l1, l2)
    return (hi + 0.05) / (lo + 0.05)


def hue_error_deg(pred_ab: np.ndarray, true_ab: np.ndarray) -> np.ndarray:
    p_c = np.hypot(pred_ab[:, 0], pred_ab[:, 1])
    t_c = np.hypot(true_ab[:, 0], true_ab[:, 1])
    mask = (t_c >= 10.0) & (p_c >= 4.0)
    if not np.any(mask):
        return np.array([], dtype=np.float64)
    p_h = np.degrees(np.arctan2(pred_ab[mask, 1], pred_ab[mask, 0]))
    t_h = np.degrees(np.arctan2(true_ab[mask, 1], true_ab[mask, 0]))
    diff = np.abs(p_h - t_h) % 360.0
    return np.minimum(diff, 360.0 - diff)


# ─────────────────────────────────────────────────────────────────────────────
# Ground-Truth Iconic Character Hair/Eye Anchors (incl. Tidal-Fansub characters)
# ─────────────────────────────────────────────────────────────────────────────

# (name, hair_hex, eye_hex, fansub_primary_hex, fansub_outline_hex, outline_w, hetero)
CHARACTER_ANCHORS: List[Tuple[str, str, str, str, str, float, bool]] = [
    # Direct Tidal-Fansub ground-truth character mappings (MLP S1 ASS)
    ("Fluttershy (Tidal)", "#F5F3B5", "#2AA198", "#F5F3B5", "#E77EB2", 3.5, False),
    ("Applejack (Tidal)", "#FFE066", "#44DE4C", "#FFB453", "#E6540D", 3.5, False),
    ("Rarity (Tidal)", "#7D4BB8", "#4AA3DF", "#E6E6F5", "#6153AA", 3.5, False),
    ("Twilight (Tidal)", "#3A2F6B", "#7E3AF2", "#D099D3", "#293B7B", 3.5, False),
    ("Rainbow Dash (Tidal)", "#38BDF8", "#E84393", "#ABE5FC", "#529CBB", 3.5, False),
    ("Pinkie Pie (Tidal)", "#EC4899", "#38BDF8", "#F6C2DF", "#CD2C7F", 3.5, False),
    # Classic anime blonde / golden characters
    ("Naruto-style", "#FACC15", "#38BDF8", "#FDE047", "#1E293B", 3.2, False),
    ("Saber-style", "#EAB308", "#10B981", "#FEF08A", "#064E3B", 3.0, False),
    ("Sanji-style", "#FBBF24", "#1E293B", "#FDE68A", "#451A03", 3.0, False),
    ("Zenitsu-style", "#F59E0B", "#B45309", "#FCD34D", "#451A03", 3.2, False),
    ("Minato-style", "#FEF08A", "#0EA5E9", "#FEF08A", "#0C4A6E", 3.0, False),
    ("Lucy-style", "#FDE047", "#92400E", "#FEF08A", "#422006", 2.8, False),
    ("Misa-style", "#FDE68A", "#60A5FA", "#FEF3C7", "#1E3A8A", 2.8, False),
    ("Dio-style", "#FACC15", "#DC2626", "#FDE047", "#7F1D1D", 3.6, False),
    ("Bakugo-style", "#FDE68A", "#EF4444", "#FDE047", "#7F1D1D", 3.4, False),
    ("Ed-style", "#EAB308", "#F59E0B", "#FCD34D", "#422006", 3.0, False),
    # Crimson / red / orange / ginger characters
    ("Erza-style", "#DC2626", "#78350F", "#FCA5A5", "#450A0A", 3.2, False),
    ("Rias-style", "#B91C1C", "#2DD4BF", "#F87171", "#450A0A", 3.2, False),
    ("Ichigo-style", "#F97316", "#78350F", "#FDBA74", "#431407", 3.2, False),
    ("Nami-style", "#FB923C", "#92400E", "#FDBA74", "#431407", 2.8, False),
    ("Asuka-style", "#EA580C", "#3B82F6", "#FDBA74", "#1E3A8A", 3.2, False),
    ("Red-Eye-Black", "#171717", "#EF4444", "#F87171", "#2A0A0A", 3.4, False),
    ("Shanks-style", "#991B1B", "#1F2937", "#FCA5A5", "#3B0707", 3.2, False),
    ("Tanjiro-style", "#4C1D24", "#DC2626", "#F87171", "#1F1215", 3.2, False),
    ("Gaara-style", "#9F1239", "#06B6D4", "#FDA4AF", "#083344", 3.2, False),
    ("Kushina-style", "#DC2626", "#4F46E5", "#FCA5A5", "#1E1B4B", 3.0, False),
    ("Hinata-Haikyu", "#F97316", "#B45309", "#FDBA74", "#431407", 3.0, False),
    ("Kurama-Orange", "#EA580C", "#FACC15", "#FDBA74", "#431407", 3.2, False),
    # Sakura / pink / magenta characters
    ("Sakura-style", "#F472B6", "#10B981", "#F9A8D4", "#500724", 3.0, False),
    ("ZeroTwo-style", "#F9A8D4", "#14B8A6", "#FBCFE8", "#042F2E", 3.2, False),
    ("Anya-style", "#EC4899", "#22C55E", "#F9A8D4", "#500724", 3.0, False),
    ("Nezuko-style", "#1C1917", "#EC4899", "#F9A8D4", "#3B0764", 3.2, False),
    ("Mitsuri-style", "#F472B6", "#4ADE80", "#FBCFE8", "#052E16", 3.0, False),
    ("Madoka-style", "#F9A8D4", "#DB2777", "#FCE7F3", "#500724", 2.8, False),
    ("Yuno-style", "#EC4899", "#F43F5E", "#F9A8D4", "#4C0519", 3.2, False),
    ("Mori-Rose", "#BE123C", "#F472B6", "#FDA4AF", "#4C0519", 3.0, False),
    # Emerald / mint / green characters
    ("Zoro-style", "#22C55E", "#1F2937", "#86EFAC", "#052E16", 3.2, False),
    ("Deku-style", "#166534", "#22C55E", "#86EFAC", "#052E16", 3.0, False),
    ("CC-style", "#84CC16", "#FACC15", "#BEF264", "#1A2E05", 3.0, False),
    ("Eren-style", "#451A03", "#10B981", "#6EE7B7", "#022C22", 3.0, False),
    ("Tatsumaki-style", "#34D399", "#10B981", "#6EE7B7", "#022C22", 3.0, False),
    ("Miku-Teal", "#2DD4BF", "#06B6D4", "#5EEAD4", "#042F2E", 3.0, False),
    ("Gon-style", "#14532D", "#78350F", "#86EFAC", "#052E16", 3.0, False),
    ("Giorno-Emerald", "#EAB308", "#22C55E", "#FDE047", "#052E16", 3.0, False),
    # Blue / cyan / indigo / navy characters
    ("Rem-style", "#38BDF8", "#60A5FA", "#7DD3FC", "#082F49", 3.0, False),
    ("Rei-style", "#60A5FA", "#EF4444", "#93C5FD", "#7F1D1D", 3.0, False),
    ("Bulma-style", "#06B6D4", "#0EA5E9", "#67E8F9", "#083344", 3.0, False),
    ("Hinata-Naruto", "#1E1B4B", "#C4B5FD", "#DDD6FE", "#1E1B4B", 3.0, False),
    ("Blue-Eye-Gojo", "#F1F5F9", "#38BDF8", "#7DD3FC", "#082F49", 3.2, False),
    ("Aqua-style", "#0EA5E9", "#38BDF8", "#7DD3FC", "#0C4A6E", 3.0, False),
    ("Esdeath-style", "#67E8F9", "#0284C7", "#A5F3FC", "#082F49", 3.0, False),
    ("Gray-style", "#1E293B", "#3B82F6", "#93C5FD", "#0F172A", 3.0, False),
    ("Konan-style", "#4338CA", "#F59E0B", "#A5B4FC", "#1E1B4B", 3.0, False),
    ("Juvia-style", "#2563EB", "#1D4ED8", "#93C5FD", "#172554", 3.0, False),
    # Violet / purple / lavender characters
    ("Shinobu-style", "#312E81", "#A855F7", "#D8B4FE", "#2E1065", 3.2, False),
    ("Yoruichi-style", "#7C3AED", "#F59E0B", "#C4B5FD", "#2E1065", 3.2, False),
    ("Hitagi-style", "#6D28D9", "#38BDF8", "#C4B5FD", "#1E1B4B", 3.0, False),
    ("Homura-style", "#1E1B4B", "#9333EA", "#D8B4FE", "#1E1B4B", 3.0, False),
    ("Raiden-Violet", "#6B21A8", "#C084FC", "#E9D5FF", "#3B0764", 3.2, False),
    ("Fern-style", "#9333EA", "#7E22CE", "#E9D5FF", "#3B0764", 3.0, False),
    # Silver / white / pale characters
    ("Kakashi-style", "#CBD5E1", "#334155", "#E2E8F0", "#0F172A", 2.8, True),
    ("Killua-style", "#E2E8F0", "#3B82F6", "#BAE6FD", "#0C4A6E", 3.0, False),
    ("Inuyasha-style", "#F8FAFC", "#F59E0B", "#FEF3C7", "#451A03", 3.0, False),
    ("Frieren-style", "#E2E8F0", "#22C55E", "#A7F3D0", "#064E3B", 2.8, False),
    ("Kaneki-style", "#F1F5F9", "#EF4444", "#FCA5A5", "#450A0A", 3.2, True),
    ("Griffith-style", "#E2E8F0", "#60A5FA", "#E0F2FE", "#1E3A8A", 2.8, False),
    ("Gintoki-style", "#93C5FD", "#DC2626", "#BAE6FD", "#450A0A", 3.0, False),
    ("Emilia-style", "#E2E8F0", "#A855F7", "#E9D5FF", "#3B0764", 3.0, False),
    ("2B-style", "#E2E8F0", "#64748B", "#F1F5F9", "#0F172A", 2.8, False),
    # Jet-black / dark-brown hair + vivid eye contrasts
    ("Lelouch-style", "#0F172A", "#9333EA", "#D8B4FE", "#1E1B4B", 3.2, False),
    ("Sasuke-style", "#1E293B", "#EF4444", "#FCA5A5", "#1E293B", 3.2, True),
    ("Levi-style", "#18181B", "#64748B", "#CBD5E1", "#09090B", 2.8, False),
    ("Mikasa-style", "#111827", "#475569", "#E2E8F0", "#09090B", 2.8, False),
    ("Light-Brown", "#78350F", "#B45309", "#FCD34D", "#291202", 2.8, False),
    ("Luffy-BlackRed", "#111827", "#1F2937", "#FCA5A5", "#2A0A0A", 3.0, False),
    ("Robin-BlackBlue", "#171717", "#0EA5E9", "#7DD3FC", "#082F49", 3.0, False),
    ("Yor-BlackRed", "#0B0F19", "#E11D48", "#FDA4AF", "#2B0611", 3.0, False),
    ("Shoto-Hetero", "#EF4444", "#06B6D4", "#FCA5A5", "#083344", 3.4, True),
    ("Kurapika-GoldRed", "#FACC15", "#DC2626", "#FDE047", "#7F1D1D", 3.2, True),
    ("Ciel-NavyCyan", "#1E293B", "#38BDF8", "#7DD3FC", "#082F49", 3.0, True),
    ("Makima-CoralAmber", "#DC2626", "#F59E0B", "#FCA5A5", "#451A03", 3.0, False),
    ("Power-PeachRed", "#FB923C", "#EF4444", "#FDBA74", "#7F1D1D", 3.0, False),
    ("Saitama-Amber", "#E5C1A0", "#92400E", "#FDE68A", "#291202", 3.0, False),
    ("Usopp-DarkAmber", "#1C1917", "#D97706", "#FCD34D", "#291202", 2.8, False),
    ("Live-Brunette-Green", "#5C3A21", "#22C55E", "#86EFAC", "#14532D", 2.8, False),
    ("Live-Blonde-Blue", "#D4A359", "#3B82F6", "#FDE68A", "#1E3A8A", 2.8, False),
    ("Live-Black-Hazel", "#1F1D1B", "#A16207", "#FDE68A", "#1C1917", 2.8, False),
    ("Live-Auburn-Amber", "#8D3B24", "#D97706", "#FDBA74", "#3B1307", 2.8, False),
    ("Live-Silver-Blue", "#B8C0CC", "#60A5FA", "#E0F2FE", "#1E3A8A", 2.8, False),
    ("Live-Black-Brown", "#1C1917", "#7C4A2D", "#FCD34D", "#18120E", 2.8, False),
]


def lab_features(lab: np.ndarray) -> Tuple[float, float, float, float, float, float]:
    L, a, b = float(lab[0]), float(lab[1]), float(lab[2])
    c = math.hypot(a, b)
    h = math.atan2(b, a)
    return (L / 100.0, a / 128.0, b / 128.0, c / 128.0, math.sin(h), math.cos(h))


def build_feature_vector(
    hair_lab: np.ndarray,
    eye_lab: np.ndarray,
    bg_lab: np.ndarray,
    *,
    has_hetero: float,
    mode_hair_weight: float,
    vibrancy: float,
    fidelity: float,
    hair_conf: float,
    eye_conf: float,
    dark_hair_ratio: float,
) -> np.ndarray:
    h_feats = lab_features(hair_lab)
    e_feats = lab_features(eye_lab)
    de = float(np.linalg.norm(hair_lab - eye_lab)) / 100.0
    bg_L = float(bg_lab[0]) / 100.0
    bg_a = float(bg_lab[1]) / 128.0
    bg_b = float(bg_lab[2]) / 128.0
    bg_C = math.hypot(float(bg_lab[1]), float(bg_lab[2])) / 128.0
    return np.array([
        *h_feats,
        *e_feats,
        de,
        has_hetero,
        bg_L,
        bg_a,
        bg_b,
        bg_C,
        mode_hair_weight,
        vibrancy,
        fidelity,
        hair_conf,
        eye_conf,
        dark_hair_ratio,
    ], dtype=np.float64)


def ensure_readable_lab(
    primary_lab: np.ndarray,
    outline_lab: np.ndarray,
    bg_lab: np.ndarray,
    target_l_gap: float = 48.0,
) -> Tuple[np.ndarray, np.ndarray]:
    """Ensure high perceptual readability while strictly preserving hue angle."""
    p = primary_lab.copy()
    o = outline_lab.copy()

    # Keep fill vibrant and clearly legible against scene bg
    bg_l = bg_lab[0]
    if bg_l < 42.0 and p[0] < 60.0:
        p[0] = max(p[0], 68.0 + (bg_l * 0.15))
    elif bg_l > 68.0 and p[0] > 78.0:
        # On very bright scenes keep bright fill + thick dark outline
        o[0] = min(o[0], 14.0)

    gap = abs(p[0] - o[0])
    if gap < target_l_gap:
        if p[0] >= 48.0:
            o[0] = max(4.0, min(o[0], p[0] - target_l_gap))
        else:
            o[0] = min(96.0, max(o[0], p[0] + target_l_gap))
    return p, o


def synthesize_stylized_lab(
    anchor_lab: np.ndarray,
    *,
    is_dark_source: bool,
    vibrancy: float,
    fidelity: float,
    bg_lab: np.ndarray,
) -> np.ndarray:
    """Scale pigment into readable fansub luminance & chroma preserving exact hue."""
    L, a, b = float(anchor_lab[0]), float(anchor_lab[1]), float(anchor_lab[2])
    c = math.hypot(a, b)
    hue = math.atan2(b, a)

    # Blend between raw exact pigment and fansub-tuned luminance/chroma
    chroma_gain = 0.72 + 0.52 * vibrancy
    target_c = min(105.0, max(c * chroma_gain, 18.0 if c > 6.0 else c))
    target_l = L
    if is_dark_source or L < 55.0:
        target_l = 70.0 + 16.0 * (L / 100.0)
    elif L > 92.0:
        target_l = 86.0
    if bg_lab[0] > 72.0 and target_c < 25.0:
        target_l = min(target_l, 82.0)

    styled = np.array([target_l, target_c * math.cos(hue), target_c * math.sin(hue)])
    raw_clamped = np.array([max(L, 62.0) if bg_lab[0] < 38.0 and L < 40.0 else L, a, b])
    return (1.0 - fidelity) * styled + fidelity * raw_clamped


def build_dataset(corpus: List[dict], rng: np.random.Generator) -> Tuple[np.ndarray, np.ndarray, np.ndarray, np.ndarray, np.ndarray]:
    X_list: List[np.ndarray] = []
    Y_color_list: List[np.ndarray] = []
    Y_strat_list: List[int] = []
    W_list: List[float] = []
    Hue_bucket_list: List[int] = []

    def sample_bg_lab() -> np.ndarray:
        scene = rng.choice(["night", "indoor", "day", "bright", "anime"], p=[0.32, 0.25, 0.18, 0.10, 0.15])
        if scene == "night":
            return np.array([rng.uniform(4, 24), rng.uniform(-6, 6), rng.uniform(-12, 6)])
        if scene == "indoor":
            return np.array([rng.uniform(22, 48), rng.uniform(-8, 12), rng.uniform(-10, 14)])
        if scene == "day":
            return np.array([rng.uniform(46, 70), rng.uniform(-15, 10), rng.uniform(-15, 20)])
        if scene == "bright":
            return np.array([rng.uniform(70, 94), rng.uniform(-6, 6), rng.uniform(-8, 8)])
        return np.array([rng.uniform(18, 62), rng.uniform(-22, 22), rng.uniform(-22, 22)])

    def perturb_pigment(lab: np.ndarray, scale_l: float = 7.0, scale_ab: float = 6.0) -> np.ndarray:
        # Simulate real-world lighting shifts while preserving identity hue
        out = lab + np.array([
            rng.normal(0.0, scale_l),
            rng.normal(0.0, scale_ab),
            rng.normal(0.0, scale_ab),
        ])
        out[0] = np.clip(out[0], 3.0, 98.0)
        out[1] = np.clip(out[1], -115.0, 115.0)
        out[2] = np.clip(out[2], -115.0, 115.0)
        return out

    # 1. Grounded real colored fansub corpus
    # Cap corpus expansion so we generate ~10,000 diverse real-style-grounded samples
    corpus_samples = corpus[:1800] if len(corpus) > 1800 else corpus
    samples_per_record = max(2, min(8, int(round(10000 / max(1, len(corpus_samples))))))

    for rec in corpus_samples:
        p_lab = np.array(rec["primary_lab"], dtype=np.float64)
        o_lab = np.array(rec["outline_lab"], dtype=np.float64)
        s_lab = np.array(rec["shadow_lab"], dtype=np.float64)
        outline_w = float(rec["outline_width"])
        role = rec["color_role"]
        sample_w = float(rec.get("sample_weight", 1.0))
        hue_bucket = int(float(rec.get("dominant_hue", 0.0)) // 30) % 12

        p_chroma = math.hypot(p_lab[1], p_lab[2])
        o_chroma = math.hypot(o_lab[1], o_lab[2])

        # Select dominant chromatic anchor from authentic fansub style
        anchor_main = p_lab if p_chroma >= o_chroma else o_lab
        anchor_second = o_lab if role == "dual_colored" else np.array([
            max(8.0, min(90.0, o_lab[0] if o_chroma > 8 else 22.0)),
            -0.35 * anchor_main[1],
            -0.35 * anchor_main[2],
        ])

        for _ in range(samples_per_record):
            bg_lab = sample_bg_lab()
            vibrancy = float(rng.uniform(0.35, 0.95))
            fidelity = float(rng.uniform(0.45, 0.98))
            hair_conf = float(rng.uniform(0.55, 0.99))
            eye_conf = float(rng.uniform(0.40, 0.96))
            has_hetero = float(rng.random() < 0.08)

            mode = rng.choice(
                ["auto", "exact_hair", "exact_eye", "fansub_dual", "blend"],
                p=[0.30, 0.22, 0.22, 0.14, 0.12],
            )

            # Construct realistic hair/eye observations tied to the real fansub anchor
            if mode == "exact_hair":
                hair_obs = perturb_pigment(anchor_main, 6.0, 5.0)
                eye_obs = perturb_pigment(anchor_second, 10.0, 14.0)
                mode_hair_w = 1.0
                dark_hair_ratio = 0.0 if hair_obs[0] >= 25 else 0.72
                target_p = (1.0 - fidelity) * p_lab + fidelity * synthesize_stylized_lab(
                    hair_obs, is_dark_source=(dark_hair_ratio > 0.5), vibrancy=vibrancy, fidelity=fidelity, bg_lab=bg_lab
                )
                target_o = o_lab.copy()
                strat = 0
            elif mode == "exact_eye":
                is_dark_hair = rng.random() < 0.45
                if is_dark_hair:
                    hair_obs = np.array([rng.uniform(6, 22), rng.uniform(-4, 5), rng.uniform(-6, 6)])
                    dark_hair_ratio = float(rng.uniform(0.58, 0.95))
                else:
                    hair_obs = perturb_pigment(anchor_second, 12.0, 16.0)
                    dark_hair_ratio = 0.0
                eye_obs = perturb_pigment(anchor_main, 5.5, 4.5)
                mode_hair_w = 0.0
                target_p = (1.0 - fidelity) * p_lab + fidelity * synthesize_stylized_lab(
                    eye_obs, is_dark_source=False, vibrancy=vibrancy, fidelity=fidelity, bg_lab=bg_lab
                )
                target_o = o_lab.copy()
                strat = 1
            elif mode == "fansub_dual":
                hair_obs = perturb_pigment(p_lab if p_chroma >= 14 else anchor_main, 6.0, 5.0)
                eye_obs = perturb_pigment(o_lab if o_chroma >= 14 else anchor_second, 6.0, 5.0)
                mode_hair_w = 0.75
                dark_hair_ratio = 0.0 if hair_obs[0] >= 25 else 0.65
                target_p = p_lab.copy()
                target_o = o_lab.copy()
                # Make outline genuinely tinted toward the secondary pigment for authentic dual-tone fansub
                if math.hypot(target_o[1], target_o[2]) < 14.0:
                    target_o = np.array([16.0, eye_obs[1] * 0.45, eye_obs[2] * 0.45])
                strat = 2 if hair_obs[0] >= eye_obs[0] else 3
            elif mode == "blend":
                hair_obs = perturb_pigment(p_lab if p_chroma >= 14 else anchor_main, 7.0, 6.0)
                eye_obs = perturb_pigment(anchor_second, 8.0, 10.0)
                mode_hair_w = float(rng.uniform(0.25, 0.75))
                dark_hair_ratio = 0.0 if hair_obs[0] >= 25 else 0.6
                mix = mode_hair_w * hair_obs + (1.0 - mode_hair_w) * eye_obs
                target_p = synthesize_stylized_lab(
                    mix, is_dark_source=False, vibrancy=vibrancy, fidelity=fidelity, bg_lab=bg_lab
                )
                target_o = np.array([
                    max(6.0, min(22.0, o_lab[0])),
                    o_lab[1] * 0.6 + eye_obs[1] * 0.25,
                    o_lab[2] * 0.6 + eye_obs[2] * 0.25,
                ])
                strat = 2 if mode_hair_w >= 0.5 else 3
            else:  # auto ML decision between hair & eye based on visibility, dark hair & chroma
                is_dark_hair = rng.random() < 0.35
                if is_dark_hair:
                    hair_obs = np.array([rng.uniform(5, 19), rng.uniform(-3, 4), rng.uniform(-5, 5)])
                    eye_obs = perturb_pigment(anchor_main, 5.5, 4.5)
                    dark_hair_ratio = float(rng.uniform(0.62, 0.96))
                    # Dark hair -> automatically showcase character's vivid eye color!
                    target_p = 0.35 * p_lab + 0.65 * synthesize_stylized_lab(
                        eye_obs, is_dark_source=False, vibrancy=vibrancy, fidelity=fidelity, bg_lab=bg_lab
                    )
                    target_o = np.array([12.0, eye_obs[1] * 0.28, eye_obs[2] * 0.28])
                    strat = 1
                else:
                    hair_obs = perturb_pigment(anchor_main, 6.0, 5.0)
                    eye_obs = perturb_pigment(anchor_second, 7.0, 8.0)
                    dark_hair_ratio = 0.0
                    # Distinct vivid hair + contrasting eye -> fansub dual or hair primary
                    if role == "dual_colored" or math.hypot(eye_obs[1], eye_obs[2]) >= 22.0:
                        target_p = p_lab.copy() if p_chroma >= 14.0 else synthesize_stylized_lab(
                            hair_obs, is_dark_source=False, vibrancy=vibrancy, fidelity=fidelity, bg_lab=bg_lab
                        )
                        target_o = o_lab.copy() if o_chroma >= 14.0 else np.array([
                            15.0, eye_obs[1] * 0.42, eye_obs[2] * 0.42
                        ])
                        strat = 2
                    else:
                        target_p = 0.45 * p_lab + 0.55 * synthesize_stylized_lab(
                            hair_obs, is_dark_source=False, vibrancy=vibrancy, fidelity=fidelity, bg_lab=bg_lab
                        )
                        target_o = o_lab.copy()
                        strat = 0
                mode_hair_w = 0.55

            target_p, target_o = ensure_readable_lab(target_p, target_o, bg_lab, target_l_gap=48.0)
            target_glow = np.array([
                min(90.0, max(20.0, target_p[0] * 0.85)),
                target_p[1] * 0.82,
                target_p[2] * 0.82,
            ]) if math.hypot(target_p[1], target_p[2]) > 14 else s_lab
            target_ow = np.clip(outline_w if bg_lab[0] < 65 else max(outline_w, 3.4), 1.8, 5.0)

            X_list.append(build_feature_vector(
                hair_obs, eye_obs, bg_lab,
                has_hetero=has_hetero,
                mode_hair_weight=mode_hair_w,
                vibrancy=vibrancy,
                fidelity=fidelity,
                hair_conf=hair_conf,
                eye_conf=eye_conf,
                dark_hair_ratio=dark_hair_ratio,
            ))
            Y_color_list.append(np.array([
                target_p[0] / 100.0, target_p[1] / 128.0, target_p[2] / 128.0,
                target_o[0] / 100.0, target_o[1] / 128.0, target_o[2] / 128.0,
                target_glow[0] / 100.0, target_glow[1] / 128.0, target_glow[2] / 128.0,
                (target_ow - 1.5) / 3.5,
            ], dtype=np.float64))
            Y_strat_list.append(strat)
            W_list.append(max(0.75, min(2.2, sample_w)))
            Hue_bucket_list.append(hue_bucket)

    # 2. High-precision explicit character hair/eye <-> fansub style anchors
    for name, h_hex, e_hex, p_hex, o_hex, ow, hetero in CHARACTER_ANCHORS:
        h_lab_base = rgb_to_lab(*hex_to_rgb(h_hex))
        e_lab_base = rgb_to_lab(*hex_to_rgb(e_hex))
        p_lab_base = rgb_to_lab(*hex_to_rgb(p_hex))
        o_lab_base = rgb_to_lab(*hex_to_rgb(o_hex))
        h_chroma = math.hypot(h_lab_base[1], h_lab_base[2])
        e_chroma = math.hypot(e_lab_base[1], e_lab_base[2])
        is_dark_hair = h_lab_base[0] < 24.0 and h_chroma < 16.0
        dom_hue = math.degrees(math.atan2(p_lab_base[2], p_lab_base[1])) % 360.0
        hue_bucket = int(dom_hue // 30) % 12

        for _ in range(36):
            bg_lab = sample_bg_lab()
            vibrancy = float(rng.uniform(0.45, 0.95))
            fidelity = float(rng.uniform(0.65, 1.0))
            hair_obs = perturb_pigment(h_lab_base, 5.0, 4.0)
            eye_obs = perturb_pigment(e_lab_base, 5.0, 4.0)
            dark_ratio = float(rng.uniform(0.65, 0.95)) if is_dark_hair else 0.0
            mode = rng.choice(["auto", "exact_hair", "exact_eye", "fansub_dual", "blend"], p=[0.30, 0.22, 0.22, 0.16, 0.10])

            if mode == "exact_hair":
                mode_hair_w = 1.0
                target_p = synthesize_stylized_lab(hair_obs, is_dark_source=is_dark_hair, vibrancy=vibrancy, fidelity=fidelity, bg_lab=bg_lab)
                target_o = o_lab_base.copy()
                strat = 0
            elif mode == "exact_eye":
                mode_hair_w = 0.0
                target_p = synthesize_stylized_lab(eye_obs, is_dark_source=(e_lab_base[0] < 32), vibrancy=vibrancy, fidelity=fidelity, bg_lab=bg_lab)
                target_o = np.array([12.0, hair_obs[1] * 0.22, hair_obs[2] * 0.22]) if not is_dark_hair else o_lab_base.copy()
                strat = 1
            elif mode == "fansub_dual":
                mode_hair_w = 0.72
                target_p = p_lab_base.copy()
                target_o = o_lab_base.copy()
                strat = 2 if not is_dark_hair else 3
            elif mode == "blend":
                mode_hair_w = float(rng.uniform(0.3, 0.7))
                mix = mode_hair_w * hair_obs + (1.0 - mode_hair_w) * eye_obs
                target_p = synthesize_stylized_lab(mix, is_dark_source=False, vibrancy=vibrancy, fidelity=fidelity, bg_lab=bg_lab)
                target_o = o_lab_base.copy()
                strat = 2 if mode_hair_w >= 0.5 else 3
            else:
                mode_hair_w = 0.55
                target_p = p_lab_base.copy()
                target_o = o_lab_base.copy()
                strat = 1 if is_dark_hair else (2 if e_chroma >= 24 else 0)

            target_p, target_o = ensure_readable_lab(target_p, target_o, bg_lab, target_l_gap=50.0)
            target_glow = np.array([min(88.0, max(25.0, target_p[0] * 0.85)), target_p[1] * 0.82, target_p[2] * 0.82])
            target_ow = np.clip(ow if bg_lab[0] < 65 else max(ow, 3.6), 2.0, 5.0)

            X_list.append(build_feature_vector(
                hair_obs, eye_obs, bg_lab,
                has_hetero=1.0 if hetero else 0.0,
                mode_hair_weight=mode_hair_w,
                vibrancy=vibrancy,
                fidelity=fidelity,
                hair_conf=float(rng.uniform(0.70, 0.99)),
                eye_conf=float(rng.uniform(0.60, 0.98)),
                dark_hair_ratio=dark_ratio,
            ))
            Y_color_list.append(np.array([
                target_p[0] / 100.0, target_p[1] / 128.0, target_p[2] / 128.0,
                target_o[0] / 100.0, target_o[1] / 128.0, target_o[2] / 128.0,
                target_glow[0] / 100.0, target_glow[1] / 128.0, target_glow[2] / 128.0,
                (target_ow - 1.5) / 3.5,
            ], dtype=np.float64))
            Y_strat_list.append(strat)
            W_list.append(2.5)  # High-precision explicit character anchor weight
            Hue_bucket_list.append(hue_bucket)

    return (
        np.vstack(X_list),
        np.vstack(Y_color_list),
        np.array(Y_strat_list, dtype=np.int32),
        np.array(W_list, dtype=np.float64),
        np.array(Hue_bucket_list, dtype=np.int32),
    )


# ─────────────────────────────────────────────────────────────────────────────
# VelaColorNet: Residual Multi-Task MLP with Perceptual Hue & WCAG Contrast Loss
# ─────────────────────────────────────────────────────────────────────────────

def silu(z: np.ndarray) -> np.ndarray:
    s = 1.0 / (1.0 + np.exp(-np.clip(z, -30.0, 30.0)))
    return z * s


def silu_grad(z: np.ndarray) -> np.ndarray:
    s = 1.0 / (1.0 + np.exp(-np.clip(z, -30.0, 30.0)))
    return s * (1.0 + z * (1.0 - s))


def huber_grad_and_loss(pred: np.ndarray, target: np.ndarray, delta: float = 0.08) -> Tuple[np.ndarray, np.ndarray]:
    err = pred - target
    abs_e = np.abs(err)
    quad = abs_e <= delta
    loss = np.where(quad, 0.5 * err * err, delta * (abs_e - 0.5 * delta))
    grad = np.where(quad, err, delta * np.sign(err))
    return loss, grad


class VelaColorNetNumpy:
    """Architecture:
    StandardScaler(24)
      -> Dense(24 -> 64) + SiLU
      -> ResBlock: h + SiLU(Dense(64->64)(SiLU(Dense(64->64)(h))))
      -> Dense(64 -> 48) + SiLU
      -> ColorHead(48 -> 10)  [primary Lab, outline Lab, glow Lab, outline_w]
      -> StrategyHead(48 -> 4) [4-class logits]
    """

    def __init__(self, seed: int = SEED):
        rng = np.random.default_rng(seed)

        def he(in_d: int, out_d: int) -> np.ndarray:
            return rng.normal(0.0, math.sqrt(2.0 / in_d), size=(in_d, out_d))

        self.params: Dict[str, np.ndarray] = {
            "w1": he(24, 64), "b1": np.zeros(64),
            "wr1": he(64, 64), "br1": np.zeros(64),
            "wr2": he(64, 64) * 0.5, "br2": np.zeros(64),
            "w2": he(64, 48), "b2": np.zeros(48),
            "wc": he(48, 10) * 0.4, "bc": np.zeros(10),
            "ws": he(48, 4) * 0.4, "bs": np.zeros(4),
        }
        self.scaler_mean = np.zeros(24)
        self.scaler_std = np.ones(24)

    def scale(self, X: np.ndarray) -> np.ndarray:
        return (X - self.scaler_mean) / self.scaler_std

    def forward(self, Xs: np.ndarray) -> Tuple[np.ndarray, np.ndarray, dict]:
        p = self.params
        z1 = Xs @ p["w1"] + p["b1"]
        h1 = silu(z1)

        zr1 = h1 @ p["wr1"] + p["br1"]
        hr1 = silu(zr1)
        zr2 = hr1 @ p["wr2"] + p["br2"]
        h_res = h1 + silu(zr2)

        z2 = h_res @ p["w2"] + p["b2"]
        h2 = silu(z2)

        out_c = h2 @ p["wc"] + p["bc"]
        out_s = h2 @ p["ws"] + p["bs"]
        cache = {
            "Xs": Xs, "z1": z1, "h1": h1,
            "zr1": zr1, "hr1": hr1, "zr2": zr2, "h_res": h_res,
            "z2": z2, "h2": h2,
        }
        return out_c, out_s, cache

    def predict(self, X: np.ndarray) -> Tuple[np.ndarray, np.ndarray]:
        out_c, out_s, _ = self.forward(self.scale(X))
        return out_c, out_s

    def fit(
        self,
        X_train: np.ndarray,
        Yc_train: np.ndarray,
        Ys_train: np.ndarray,
        w_train: np.ndarray,
        X_val: np.ndarray,
        Yc_val: np.ndarray,
        Ys_val: np.ndarray,
        *,
        epochs: int = 110,
        batch_size: int = 128,
        lr: float = 3.5e-3,
        weight_decay: float = 1e-4,
        verbose: bool = True,
    ) -> dict:
        self.scaler_mean = X_train.mean(axis=0)
        self.scaler_std = np.where(X_train.std(axis=0) < 1e-6, 1.0, X_train.std(axis=0))

        Xs_tr = self.scale(X_train)
        Xs_va = self.scale(X_val)

        rng = np.random.default_rng(SEED)
        n = Xs_tr.shape[0]
        m = {k: np.zeros_like(v) for k, v in self.params.items()}
        v = {k: np.zeros_like(val) for k, val in self.params.items()}
        beta1, beta2, eps = 0.9, 0.999, 1e-8
        step = 0

        best_val_loss = float("inf")
        best_params = {k: val.copy() for k, val in self.params.items()}
        history = {"train_loss": [], "val_loss": []}

        # Output weights: primary(3), outline(3), glow(3), outline_w(1)
        out_weights = np.array([1.6, 1.5, 1.5, 1.2, 1.1, 1.1, 0.35, 0.35, 0.35, 0.30])
        patience = 26
        no_improve = 0

        for ep in range(1, epochs + 1):
            # Cosine annealing learning rate
            cur_lr = lr * 0.05 + 0.5 * lr * 0.95 * (1.0 + math.cos(math.pi * (ep - 1) / max(1, epochs - 1)))
            perm = rng.permutation(n)
            ep_loss = 0.0
            ep_count = 0

            for start in range(0, n, batch_size):
                idx = perm[start:start + batch_size]
                xb = Xs_tr[idx]
                ycb = Yc_train[idx]
                ysb = Ys_train[idx]
                wb = w_train[idx]
                wb_norm = wb / (wb.mean() + 1e-8)
                bs = xb.shape[0]

                pred_c, pred_s, cache = self.forward(xb)

                # 1. Perceptual Huber loss on colors + outline width
                h_loss, h_grad = huber_grad_and_loss(pred_c, ycb, delta=0.04)
                color_loss = (h_loss * out_weights * wb_norm[:, None]).mean()
                grad_c = (h_grad * out_weights * wb_norm[:, None]) / (bs * 10.0)

                # 2. Hue Fidelity angular cosine loss on primary (a*, b*)
                pa = pred_c[:, 1:3]
                ta = ycb[:, 1:3]
                t_norm = np.linalg.norm(ta, axis=1, keepdims=True)
                p_norm = np.linalg.norm(pa, axis=1, keepdims=True) + 1e-6
                active_hue = (t_norm[:, 0] > 0.08).astype(np.float64)  # chroma > ~10
                if np.any(active_hue > 0):
                    tu = ta / (t_norm + 1e-6)
                    pu = pa / p_norm
                    cos_sim = np.sum(pu * tu, axis=1)
                    hue_l = ((1.0 - cos_sim) * active_hue * wb_norm).mean()
                    d_pa = -((tu - cos_sim[:, None] * pu) / p_norm) * (active_hue * wb_norm)[:, None]
                    grad_c[:, 1:3] += 0.06 * d_pa / bs
                else:
                    hue_l = 0.0

                # 3. Readability Luminance Contrast hinge penalty: |L_p - L_o| >= 0.48
                dl = pred_c[:, 0] - pred_c[:, 3]
                abs_dl = np.abs(dl)
                hinge = np.maximum(0.0, 0.48 - abs_dl)
                contrast_l = (hinge * hinge * wb_norm).mean()
                d_hinge = -2.0 * hinge * np.sign(dl + 1e-6) * wb_norm / bs
                grad_c[:, 0] += 0.04 * d_hinge
                grad_c[:, 3] -= 0.04 * d_hinge

                # 4. Strategy classification cross-entropy loss
                shifted = pred_s - pred_s.max(axis=1, keepdims=True)
                exp_s = np.exp(shifted)
                probs = exp_s / exp_s.sum(axis=1, keepdims=True)
                ce_l = (-np.log(np.clip(probs[np.arange(bs), ysb], 1e-7, 1.0)) * wb_norm).mean()
                grad_s = probs.copy()
                grad_s[np.arange(bs), ysb] -= 1.0
                grad_s *= (0.12 * wb_norm)[:, None] / bs

                batch_loss = color_loss + 0.06 * hue_l + 0.04 * contrast_l + 0.12 * ce_l
                ep_loss += batch_loss * bs
                ep_count += bs

                # Analytical backpropagation
                p = self.params
                grads: Dict[str, np.ndarray] = {}
                h2 = cache["h2"]
                grads["wc"] = h2.T @ grad_c
                grads["bc"] = grad_c.sum(axis=0)
                grads["ws"] = h2.T @ grad_s
                grads["bs"] = grad_s.sum(axis=0)

                dh2 = grad_c @ p["wc"].T + grad_s @ p["ws"].T
                dz2 = dh2 * silu_grad(cache["z2"])
                h_res = cache["h_res"]
                grads["w2"] = h_res.T @ dz2
                grads["b2"] = dz2.sum(axis=0)

                dh_res = dz2 @ p["w2"].T
                dzr2 = dh_res * silu_grad(cache["zr2"])
                hr1 = cache["hr1"]
                grads["wr2"] = hr1.T @ dzr2
                grads["br2"] = dzr2.sum(axis=0)

                dhr1 = dzr2 @ p["wr2"].T
                dzr1 = dhr1 * silu_grad(cache["zr1"])
                h1 = cache["h1"]
                grads["wr1"] = h1.T @ dzr1
                grads["br1"] = dzr1.sum(axis=0)

                dh1 = dh_res + (dzr1 @ p["wr1"].T)
                dz1 = dh1 * silu_grad(cache["z1"])
                grads["w1"] = xb.T @ dz1
                grads["b1"] = dz1.sum(axis=0)

                # AdamW update with gradient clipping
                step += 1
                bc1 = 1.0 - (beta1 ** step)
                bc2 = 1.0 - (beta2 ** step)
                for k in p:
                    g = np.clip(grads[k], -5.0, 5.0)
                    if k.startswith("w"):
                        g = g + weight_decay * p[k]
                    m[k] = beta1 * m[k] + (1.0 - beta1) * g
                    v[k] = beta2 * v[k] + (1.0 - beta2) * (g * g)
                    m_hat = m[k] / bc1
                    v_hat = v[k] / bc2
                    p[k] -= cur_lr * m_hat / (np.sqrt(v_hat) + eps)

            # Validation loss
            val_c, val_s, _ = self.forward(Xs_va)
            v_hloss, _ = huber_grad_and_loss(val_c, Yc_val, delta=0.06)
            v_color = (v_hloss * out_weights).mean()
            v_shift = val_s - val_s.max(axis=1, keepdims=True)
            v_probs = np.exp(v_shift) / np.exp(v_shift).sum(axis=1, keepdims=True)
            v_ce = -np.log(np.clip(v_probs[np.arange(len(Ys_val)), Ys_val], 1e-7, 1.0)).mean()
            val_loss = float(v_color + 0.18 * v_ce)

            history["train_loss"].append(round(float(ep_loss / ep_count), 6))
            history["val_loss"].append(round(val_loss, 6))

            if val_loss < best_val_loss - 1e-5:
                best_val_loss = val_loss
                best_params = {k: val.copy() for k, val in self.params.items()}
                no_improve = 0
            else:
                no_improve += 1

            if verbose and (ep == 1 or ep % 20 == 0 or ep == epochs):
                print(f"  [Epoch {ep:3d}/{epochs}] train_loss={ep_loss/ep_count:.5f}  val_loss={val_loss:.5f}  lr={cur_lr:.5f}")

            if no_improve >= patience:
                if verbose:
                    print(f"  Early stopping at epoch {ep} (best val_loss={best_val_loss:.5f})")
                break

        self.params = best_params
        return {"best_val_loss": round(best_val_loss, 6), "epochs_run": len(history["train_loss"]), "history": history}


# ─────────────────────────────────────────────────────────────────────────────
# Evaluation Helpers
# ─────────────────────────────────────────────────────────────────────────────

def evaluate_predictions(name: str, X_test: np.ndarray, Yc_test: np.ndarray, pred_c: np.ndarray, Ys_test: np.ndarray | None = None, pred_s: np.ndarray | None = None) -> dict:
    # Unscale Lab
    p_pred = np.stack([pred_c[:, 0] * 100.0, pred_c[:, 1] * 128.0, pred_c[:, 2] * 128.0], axis=-1)
    p_true = np.stack([Yc_test[:, 0] * 100.0, Yc_test[:, 1] * 128.0, Yc_test[:, 2] * 128.0], axis=-1)
    o_pred = np.stack([pred_c[:, 3] * 100.0, pred_c[:, 4] * 128.0, pred_c[:, 5] * 128.0], axis=-1)
    o_true = np.stack([Yc_test[:, 3] * 100.0, Yc_test[:, 4] * 128.0, Yc_test[:, 5] * 128.0], axis=-1)

    p_de = float(np.linalg.norm(p_pred - p_true, axis=1).mean())
    o_de = float(np.linalg.norm(o_pred - o_true, axis=1).mean())
    he = hue_error_deg(p_pred[:, 1:3], p_true[:, 1:3])
    mean_hue_err = float(he.mean()) if len(he) else 0.0

    p_rgb = lab_to_rgb_batch(p_pred)
    o_rgb = lab_to_rgb_batch(o_pred)
    contrast_po = wcag_contrast_batch(p_rgb, o_rgb)
    aa_rate = float((contrast_po >= 4.5).mean() * 100.0)
    aaa_rate = float((contrast_po >= 7.0).mean() * 100.0)

    strat_acc = None
    if Ys_test is not None and pred_s is not None:
        strat_acc = round(float((pred_s.argmax(axis=1) == Ys_test).mean() * 100.0), 2)

    res = {
        "model": name,
        "primary_delta_e": round(p_de, 3),
        "outline_delta_e": round(o_de, 3),
        "hue_error_deg": round(mean_hue_err, 2),
        "wcag_aa_pct": round(aa_rate, 2),
        "wcag_aaa_pct": round(aaa_rate, 2),
        "strategy_acc_pct": strat_acc,
    }
    print(
        f"  {name:24s} | ΔE_p={p_de:5.2f} | ΔE_o={o_de:5.2f} | "
        f"HueErr={mean_hue_err:5.2f}° | AA={aa_rate:6.2f}% | AAA={aaa_rate:6.2f}% | "
        f"StratAcc={f'{strat_acc:.2f}%' if strat_acc is not None else '  N/A '}"
    )
    return res


def heuristic_baseline_predict(X: np.ndarray) -> np.ndarray:
    """Naive baseline: pick hair or eye directly from mode weight, black outline."""
    n = X.shape[0]
    out = np.zeros((n, 10), dtype=np.float64)
    w_hair = X[:, 18]
    use_hair = w_hair >= 0.5
    out[:, 0:3] = np.where(use_hair[:, None], X[:, 0:3], X[:, 6:9])
    # Outline = pure dark black (L=5)
    out[:, 3] = 0.05
    out[:, 4:6] = 0.0
    out[:, 6:9] = out[:, 0:3] * 0.8
    out[:, 9] = 0.35
    return out


# ─────────────────────────────────────────────────────────────────────────────
# Export Helpers (JSON + Dart Generated Weights + Model Card)
# ─────────────────────────────────────────────────────────────────────────────

def fmt_list(arr: np.ndarray, indent: str = "    ") -> str:
    flat = np.round(arr.astype(np.float64).ravel(), 6).tolist()
    lines = []
    chunk = 10
    for i in range(0, len(flat), chunk):
        lines.append(indent + ", ".join(f"{v}" for v in flat[i:i + chunk]) + ",")
    return "\n".join(lines)


def export_dart_weights(model: VelaColorNetNumpy, corpus_count: int, sample_count: int, metrics: dict) -> None:
    DART_WEIGHTS_PATH.parent.mkdir(parents=True, exist_ok=True)
    p = model.params
    parts = [
        "// GENERATED FILE — DO NOT EDIT MANUALLY.",
        "// Produced by ml/train_subtitle_color_model.py from real colored ASS/SSA subtitles.",
        "",
        "/// Embedded trained weights for VelaColorNet v" + MODEL_VERSION + ".",
        "class VelaColorNetWeights {",
        "  VelaColorNetWeights._();",
        "",
        f"  static const String modelVersion = '{MODEL_VERSION}';",
        f"  static const int inputDim = 24;",
        f"  static const int hidden1Dim = 64;",
        f"  static const int hidden2Dim = 48;",
        f"  static const int colorOutputDim = 10;",
        f"  static const int strategyOutputDim = 4;",
        f"  static const int coloredCorpusCount = {corpus_count};",
        f"  static const int trainingSampleCount = {sample_count};",
        f"  static const double heldOutPrimaryDeltaE = {metrics['primary_delta_e']};",
        f"  static const double heldOutWcagAaPct = {metrics['wcag_aa_pct']};",
        f"  static const double heldOutHueErrorDeg = {metrics['hue_error_deg']};",
        "",
        "  static const List<double> scalerMean = [",
        fmt_list(model.scaler_mean),
        "  ];",
        "",
        "  static const List<double> scalerStd = [",
        fmt_list(model.scaler_std),
        "  ];",
        "",
    ]
    for name in ["w1", "b1", "wr1", "br1", "wr2", "br2", "w2", "b2", "wc", "bc", "ws", "bs"]:
        parts.append(f"  static const List<double> {name} = [")
        parts.append(fmt_list(p[name]))
        parts.append("  ];")
        parts.append("")
    parts.append("}")
    parts.append("")
    DART_WEIGHTS_PATH.write_text("\n".join(parts), encoding="utf-8")


def export_json_model(model: VelaColorNetNumpy, corpus_stats: dict, benchmarks: List[dict], cv_metrics: dict, train_info: dict) -> None:
    MODEL_JSON_PATH.parent.mkdir(parents=True, exist_ok=True)
    payload = {
        "name": "VelaColorNet",
        "version": MODEL_VERSION,
        "trained_at": datetime.now(timezone.utc).isoformat(),
        "architecture": {
            "input_dim": 24,
            "hidden1_dim": 64,
            "resblock_dim": 64,
            "hidden2_dim": 48,
            "color_output_dim": 10,
            "strategy_output_dim": 4,
            "activation": "silu",
        },
        "corpus_stats": corpus_stats,
        "training": {
            "best_val_loss": train_info["best_val_loss"],
            "epochs_run": train_info["epochs_run"],
            "cv_5fold": cv_metrics,
        },
        "benchmarks": benchmarks,
        "scaler_mean": np.round(model.scaler_mean, 6).tolist(),
        "scaler_std": np.round(model.scaler_std, 6).tolist(),
        "weights": {k: np.round(v, 6).tolist() for k, v in model.params.items()},
    }
    MODEL_JSON_PATH.write_text(json.dumps(payload, separators=(",", ":")), encoding="utf-8")


def write_model_card(corpus_stats: dict, benchmarks: List[dict], cv_metrics: dict, train_info: dict) -> None:
    row_list = []
    for b in benchmarks:
        strat = f"{b['strategy_acc_pct']:.2f}%" if b["strategy_acc_pct"] is not None else "N/A"
        row_list.append(
            f"| `{b['model']}` | {b['primary_delta_e']:.3f} | {b['outline_delta_e']:.3f} | "
            f"{b['hue_error_deg']:.2f}° | {b['wcag_aa_pct']:.2f}% | {b['wcag_aaa_pct']:.2f}% | "
            f"{strat} |"
        )
    rows = "\n".join(row_list)
    repo_lines = "\n".join(f"- `{k}`: {v} unique colored styles" for k, v in sorted(corpus_stats["per_repo_unique"].items(), key=lambda x: -x[1]))
    md = f"""# VelaColorNet v{MODEL_VERSION} — Model Card

Real-time perceptual neural network powering Vela Player's automatic speaking-character subtitle coloring from exact hair & eye pigments.

## Training Corpus (Strictly Colored ASS/SSA Fansub Styles)
- **Total unique perceptually deduplicated colored styles**: `{corpus_stats['unique_styles']}`
- **Total raw colored style/inline entries scanned**: `{corpus_stats['raw_entries']}`
- **Strict filtering**: monochrome white/gray/black discarded (`max(primary_chroma, outline_chroma) >= 14.0` in CIE-L*a*b*, `alpha < 128`, `outline >= 0.5`, `WCAG contrast >= 2.8`).
- **Training paired examples**: `{corpus_stats['total_paired_samples']}` (`{corpus_stats['train_samples']}` train / `{corpus_stats['test_samples']}` held-out test, stratified by 12 hue sectors).
- **Character anchors**: `{len(CHARACTER_ANCHORS)}` explicit anime/live-action & Tidal-Fansub character hair/eye ↔ subtitle style pairs.

### Source Repositories
{repo_lines}

### Color Role Distribution
- `dual_colored`: {corpus_stats['color_roles'].get('dual_colored', 0)}
- `primary_colored`: {corpus_stats['color_roles'].get('primary_colored', 0)}
- `outline_colored`: {corpus_stats['color_roles'].get('outline_colored', 0)}

## Architecture
- **Input (24 features)**: Hair CIE-L*a*b* + polar chroma/sin/cos hue (6), Eye CIE-L*a*b* + polar chroma/sin/cos hue (6), Hair↔Eye ΔE + heterochromia flag (2), Live subtitle-zone scene background L*a*b*C* (4), Mode hair weight + vibrancy + fidelity (3), Hair/Eye confidence + dark-hair ratio (3).
- **Backbone**: `StandardScaler(24) → Dense(24→64) + SiLU → ResidualBlock(64→64→64) + SiLU → Dense(64→48) + SiLU`
- **Multi-Task Heads**:
  - `ColorHead(48→10)`: Primary `L*a*b*`, Outline `L*a*b*`, Glow `L*a*b*`, Outline Width
  - `StrategyHead(48→4)`: Softmax over `hair_primary`, `eye_primary`, `hair_fill_eye_outline`, `eye_fill_hair_outline`
- **Composite Perceptual Loss**: Huber color loss + angular cosine **Hue Fidelity Loss** + **Readability Luminance Contrast Hinge Penalty** (`|L_p - L_o| >= 42`) + Strategy Cross-Entropy.
- **Optimization**: AdamW, Cosine Annealing LR, L2 weight decay (`1e-4`), gradient clipping, early stopping (ran `{train_info['epochs_run']}` epochs, best val loss `{train_info['best_val_loss']}`).

## 5-Fold Cross-Validation (`VelaColorNet`)
- Mean Primary ΔE76: **{cv_metrics['mean_primary_delta_e']:.3f} ± {cv_metrics['std_primary_delta_e']:.3f}**
- Mean Hue Error: **{cv_metrics['mean_hue_error_deg']:.2f}° ± {cv_metrics['std_hue_error_deg']:.2f}°**
- Mean WCAG AA (≥4.5:1) Pass Rate: **{cv_metrics['mean_wcag_aa_pct']:.2f}%**
- Mean Strategy Accuracy: **{cv_metrics['mean_strategy_acc_pct']:.2f}%**

## Held-Out Stratified Test Set Benchmark
| Model | Primary ΔE76 ↓ | Outline ΔE76 ↓ | Hue Error ↓ | WCAG AA ↑ | WCAG AAA ↑ | Strategy Acc ↑ |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: |
{rows}
"""
    MODEL_CARD_PATH.write_text(md, encoding="utf-8")


def main() -> None:
    if not CORPUS_PATH.exists():
        raise SystemExit(f"Corpus not found at {CORPUS_PATH}. Run ml/collect_colored_subtitles.py first.")

    corpus: List[dict] = []
    with CORPUS_PATH.open("r", encoding="utf-8") as fh:
        for line in fh:
            line = line.strip()
            if line:
                corpus.append(json.loads(line))

    raw_total = sum(int(r.get("count", 1)) for r in corpus)
    role_counts = Counter(r["color_role"] for r in corpus)
    repo_unique = Counter(r["source_repo"] for r in corpus)

    print(f"Loaded {len(corpus)} unique colored ASS/SSA styles ({raw_total} raw occurrences)")
    rng = np.random.default_rng(SEED)
    X, Yc, Ys, W, hue_buckets = build_dataset(corpus, rng)
    print(f"Built paired supervised dataset: X={X.shape}, Y_color={Yc.shape}, Y_strat={Ys.shape}")

    # Stratified 80/20 split by 12 hue sectors
    skf_split = StratifiedKFold(n_splits=5, shuffle=True, random_state=SEED)
    train_idx, test_idx = next(skf_split.split(X, hue_buckets))

    X_tr_all, X_test = X[train_idx], X[test_idx]
    Yc_tr_all, Yc_test = Yc[train_idx], Yc[test_idx]
    Ys_tr_all, Ys_test = Ys[train_idx], Ys[test_idx]
    W_tr_all = W[train_idx]
    hb_tr_all = hue_buckets[train_idx]

    # 5-fold Cross-Validation for VelaColorNet on train split
    print("\nRunning 5-fold Stratified Cross-Validation for VelaColorNet...")
    cv_de, cv_he, cv_aa, cv_sa = [], [], [], []
    skf_cv = StratifiedKFold(n_splits=5, shuffle=True, random_state=SEED + 1)
    for fold, (fi_tr, fi_va) in enumerate(skf_cv.split(X_tr_all, hb_tr_all), start=1):
        net_cv = VelaColorNetNumpy(seed=SEED + fold)
        net_cv.fit(
            X_tr_all[fi_tr], Yc_tr_all[fi_tr], Ys_tr_all[fi_tr], W_tr_all[fi_tr],
            X_tr_all[fi_va], Yc_tr_all[fi_va], Ys_tr_all[fi_va],
            epochs=45, batch_size=128, lr=4e-3, verbose=False,
        )
        pc, ps = net_cv.predict(X_tr_all[fi_va])
        res = evaluate_predictions(f"CV Fold {fold}", X_tr_all[fi_va], Yc_tr_all[fi_va], pc, Ys_tr_all[fi_va], ps)
        cv_de.append(res["primary_delta_e"])
        cv_he.append(res["hue_error_deg"])
        cv_aa.append(res["wcag_aa_pct"])
        cv_sa.append(res["strategy_acc_pct"])

    cv_metrics = {
        "mean_primary_delta_e": round(float(np.mean(cv_de)), 3),
        "std_primary_delta_e": round(float(np.std(cv_de)), 3),
        "mean_hue_error_deg": round(float(np.mean(cv_he)), 2),
        "std_hue_error_deg": round(float(np.std(cv_he)), 2),
        "mean_wcag_aa_pct": round(float(np.mean(cv_aa)), 2),
        "mean_strategy_acc_pct": round(float(np.mean(cv_sa)), 2),
    }
    print(f"5-Fold CV Summary: ΔE={cv_metrics['mean_primary_delta_e']:.3f}±{cv_metrics['std_primary_delta_e']:.3f}, "
          f"HueErr={cv_metrics['mean_hue_error_deg']:.2f}°, AA={cv_metrics['mean_wcag_aa_pct']:.2f}%, "
          f"StratAcc={cv_metrics['mean_strategy_acc_pct']:.2f}%")

    # Hold out 10% of train split for early stopping of final model
    val_cut = int(len(X_tr_all) * 0.90)
    perm_tr = rng.permutation(len(X_tr_all))
    tr_sub, va_sub = perm_tr[:val_cut], perm_tr[val_cut:]

    print("\nTraining final VelaColorNet...")
    t0 = time.time()
    final_net = VelaColorNetNumpy(seed=SEED)
    train_info = final_net.fit(
        X_tr_all[tr_sub], Yc_tr_all[tr_sub], Ys_tr_all[tr_sub], W_tr_all[tr_sub],
        X_tr_all[va_sub], Yc_tr_all[va_sub], Ys_tr_all[va_sub],
        epochs=160, batch_size=128, lr=2.5e-3, verbose=True,
    )
    print(f"Final VelaColorNet trained in {time.time() - t0:.2f}s")

    # Benchmark all 4 models on held-out test set
    print("\nHeld-Out Stratified Test Set Benchmarks:")
    benchmarks = []
    # 1. HeuristicBaseline
    benchmarks.append(evaluate_predictions("HeuristicBaseline", X_test, Yc_test, heuristic_baseline_predict(X_test)))

    # 2. RidgeRegression
    ridge = Ridge(alpha=1.0)
    ridge.fit(X_tr_all, Yc_tr_all, sample_weight=W_tr_all)
    benchmarks.append(evaluate_predictions("RidgeRegression", X_test, Yc_test, ridge.predict(X_test)))

    # 3. HistGradientBoostingRegressor (per output)
    hgbr_preds = np.zeros_like(Yc_test)
    for col in range(Yc_test.shape[1]):
        reg = HistGradientBoostingRegressor(max_iter=120, max_depth=6, random_state=SEED)
        reg.fit(X_tr_all, Yc_tr_all[:, col], sample_weight=W_tr_all)
        hgbr_preds[:, col] = reg.predict(X_test)
    benchmarks.append(evaluate_predictions("HistGradientBoosting", X_test, Yc_test, hgbr_preds))

    # 4. VelaColorNet
    net_pc, net_ps = final_net.predict(X_test)
    vela_metrics = evaluate_predictions("VelaColorNet", X_test, Yc_test, net_pc, Ys_test, net_ps)
    benchmarks.append(vela_metrics)

    corpus_stats = {
        "unique_styles": len(corpus),
        "raw_entries": raw_total,
        "total_paired_samples": int(len(X)),
        "train_samples": int(len(X_tr_all)),
        "test_samples": int(len(X_test)),
        "color_roles": dict(role_counts),
        "per_repo_unique": dict(repo_unique),
    }

    export_json_model(final_net, corpus_stats, benchmarks, cv_metrics, train_info)
    export_dart_weights(final_net, len(corpus), int(len(X)), vela_metrics)
    write_model_card(corpus_stats, benchmarks, cv_metrics, train_info)

    # Save 3 exact numerical parity vectors for Python-vs-Dart verification
    sample_inputs = X_test[:3]
    sample_pc, sample_ps = final_net.predict(sample_inputs)
    parity = [
        {
            "input": np.round(sample_inputs[i], 6).tolist(),
            "color_out": np.round(sample_pc[i], 6).tolist(),
            "strategy_logits": np.round(sample_ps[i], 6).tolist(),
        }
        for i in range(3)
    ]
    (REPO_ROOT / "ml" / "dataset" / "parity_vectors.json").write_text(json.dumps(parity, indent=2), encoding="utf-8")

    print(f"\nExported JSON model:  {MODEL_JSON_PATH} ({MODEL_JSON_PATH.stat().st_size} bytes)")
    print(f"Exported Dart weights: {DART_WEIGHTS_PATH} ({DART_WEIGHTS_PATH.stat().st_size} bytes)")
    print(f"Exported Model Card:  {MODEL_CARD_PATH}")


if __name__ == "__main__":
    main()
