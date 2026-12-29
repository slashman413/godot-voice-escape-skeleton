#!/usr/bin/env python3
"""Post-process Chang's three ghost-face photos into per-pack jump-scare
textures: crop to the face, darken, per-pack colour grade, feather edges
to black (blends into the scare overlay's black), light grain, width 800.

Usage: process_ghost_faces.py <taiwan.jpg> <hospital.jpg> <manor.jpg> <out_dir>
Outputs ghost_face_taiwan.jpg / ghost_face_hospital.jpg / ghost_face_manor.jpg
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageEnhance

# crop box as fractions (l, t, r, b), tint multiplier per pack
SPECS = {
    "taiwan":   ((0.04, 0.00, 0.96, 0.86), (0.92, 0.97, 1.08)),  # cold blue
    "hospital": ((0.06, 0.04, 0.94, 0.82), (0.90, 1.04, 0.98)),  # sickly teal
    "manor":    ((0.04, 0.00, 0.96, 0.84), (1.06, 0.96, 0.86)),  # candle amber
}
WIDTH = 800


def smoothstep(x: np.ndarray) -> np.ndarray:
    x = np.clip(x, 0.0, 1.0)
    return x * x * (3.0 - 2.0 * x)


def process(src: Path, pack: str, out_dir: Path) -> Path:
    (l, t, r, b), tint = SPECS[pack]
    img = Image.open(src).convert("RGB")
    w, h = img.size
    img = img.crop((int(w * l), int(h * t), int(w * r), int(h * b)))
    img = img.resize((WIDTH, round(img.height * WIDTH / img.width)),
                     Image.LANCZOS)
    img = ImageEnhance.Brightness(img).enhance(0.86)
    img = ImageEnhance.Contrast(img).enhance(1.07)
    img = ImageEnhance.Color(img).enhance(0.82)

    a = np.asarray(img).astype(np.float32)
    a *= np.array(tint, dtype=np.float32)

    # feather edges to black + radial vignette so the photo melts into
    # the dark room / black scare backdrop instead of showing a rectangle
    hh, ww = a.shape[:2]
    yy, xx = np.mgrid[0:hh, 0:ww].astype(np.float32)
    fx = smoothstep(np.minimum(xx, ww - 1 - xx) / (ww * 0.18))
    fy = smoothstep(np.minimum(yy, hh - 1 - yy) / (hh * 0.14))
    dx = (xx / ww - 0.5) * 2.0
    dy = (yy / hh - 0.46) * 2.0
    vignette = 1.0 - 0.45 * smoothstep((dx * dx + dy * dy - 0.35) / 1.1)
    a *= (fx * fy * vignette)[..., None]

    rng = np.random.default_rng(413)
    a += rng.normal(0.0, 4.0, a.shape[:2])[..., None]

    out = out_dir / f"ghost_face_{pack}.jpg"
    Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).save(
        out, quality=84, optimize=True, progressive=True)
    print(out, out.stat().st_size)
    return out


if __name__ == "__main__":
    taiwan, hospital, manor, out_dir = sys.argv[1:5]
    out = Path(out_dir)
    out.mkdir(parents=True, exist_ok=True)
    process(Path(taiwan), "taiwan", out)
    process(Path(hospital), "hospital", out)
    process(Path(manor), "manor", out)
