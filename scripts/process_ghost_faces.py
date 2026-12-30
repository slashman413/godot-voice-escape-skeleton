#!/usr/bin/env python3
"""Post-process the 18 dedicated ghost-face photos (6 packs x 3) into
jump-scare textures: width 768, slight darken/desaturate, feather edges
to black + vignette so the photo melts into the scare overlay's black
backdrop instead of showing a rectangle, JPEG quality 78 (~60-90 KB
each, so the whole set adds well under 1.5 MB to the web .pck).

Source framing is already face-centred portrait (864x1152), so no crop:
the full frame is kept to preserve the realistic detail.

Usage: process_ghost_faces.py <src_dir> <out_dir>
  src_dir holds ghost_face_<taiwan|hospital|manor|school|metro|onsen>_<1|2|3>.jpg
  outputs the same 18 filenames in out_dir (assets/images/).
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageEnhance

PACKS = ["taiwan", "hospital", "manor", "school", "metro", "onsen"]
WIDTH = 768
QUALITY = 78


def smoothstep(x: np.ndarray) -> np.ndarray:
    x = np.clip(x, 0.0, 1.0)
    return x * x * (3.0 - 2.0 * x)


def process(src: Path, out_dir: Path) -> Path:
    img = Image.open(src).convert("RGB")
    img = img.resize((WIDTH, round(img.height * WIDTH / img.width)),
                     Image.LANCZOS)
    img = ImageEnhance.Brightness(img).enhance(0.90)   # slight darken
    img = ImageEnhance.Contrast(img).enhance(1.05)
    img = ImageEnhance.Color(img).enhance(0.90)

    a = np.asarray(img).astype(np.float32)

    # feather edges to black + radial vignette (centre of interest sits
    # a little above middle, where the faces are)
    hh, ww = a.shape[:2]
    yy, xx = np.mgrid[0:hh, 0:ww].astype(np.float32)
    fx = smoothstep(np.minimum(xx, ww - 1 - xx) / (ww * 0.16))
    fy = smoothstep(np.minimum(yy, hh - 1 - yy) / (hh * 0.12))
    dx = (xx / ww - 0.5) * 2.0
    dy = (yy / hh - 0.44) * 2.0
    vignette = 1.0 - 0.40 * smoothstep((dx * dx + dy * dy - 0.40) / 1.1)
    a *= (fx * fy * vignette)[..., None]

    out = out_dir / src.name
    Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).save(
        out, quality=QUALITY, optimize=True, progressive=True)
    print(out.name, Image.open(out).size, out.stat().st_size)
    return out


if __name__ == "__main__":
    src_dir, out_dir = Path(sys.argv[1]), Path(sys.argv[2])
    out_dir.mkdir(parents=True, exist_ok=True)
    total = 0
    for pack in PACKS:
        for i in (1, 2, 3):
            src = src_dir / f"ghost_face_{pack}_{i}.jpg"
            if not src.exists():
                sys.exit(f"missing source: {src}")
            total += process(src, out_dir).stat().st_size
    print(f"18 faces, total {total} bytes ({total / 1048576:.2f} MiB)")
