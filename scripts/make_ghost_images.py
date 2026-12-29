#!/usr/bin/env python3
"""Procedural horror ghost sprites (no licensed art).

ghost_face   elongated pale face: black sunken sockets, blood tears,
             torn vertical mouth, cracked skin, hair curtain
ghost_figure tall thin figure, tilted head, long claw arms, tattered robe
ghost_corpse hanging head, white eyes, neck wound, dangling arms
Drawn with PIL + numpy noise/blur; alpha fades at the edges so the
sprites melt into the dark room instead of looking pasted on.
"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

rng = np.random.default_rng(666)
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "images")


def add_noise(img, amount=14):
    a = np.asarray(img).astype(np.int16)
    noise = rng.integers(-amount, amount + 1, a.shape[:2])[..., None]
    a[..., :3] = np.clip(a[..., :3] + noise, 0, 255)
    return Image.fromarray(a.astype(np.uint8), "RGBA")


def vignette_alpha(img, power=1.6):
    w, h = img.size
    y, x = np.mgrid[0:h, 0:w]
    d = np.sqrt(((x - w / 2) / (w / 2)) ** 2 + ((y - h / 2) / (h / 2)) ** 2)
    fade = np.clip(1.15 - d ** power, 0, 1)
    a = np.asarray(img).astype(np.float32)
    a[..., 3] *= fade
    return Image.fromarray(a.astype(np.uint8), "RGBA")


def skin_gradient(w, h, cx, cy, rx, ry, base=(196, 188, 172), edge=(52, 48, 52)):
    y, x = np.mgrid[0:h, 0:w]
    d = np.sqrt(((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2)
    t = np.clip(d, 0, 1)[..., None]
    rgb = (np.array(base) * (1 - t) + np.array(edge) * t).astype(np.uint8)
    alpha = np.where(d < 1.0, 255, 0).astype(np.uint8)
    # corpse-grey mottling
    blotch = rng.normal(0, 1, (h // 24 + 1, w // 24 + 1))
    blotch = np.asarray(Image.fromarray(
        ((blotch - blotch.min()) / (blotch.ptp() + 1e-9) * 255).astype(np.uint8)
    ).resize((w, h), Image.BILINEAR)).astype(np.float32) / 255.0
    rgb = np.clip(rgb.astype(np.float32) * (0.72 + 0.45 * blotch[..., None]), 0, 255)
    return Image.fromarray(np.dstack([rgb, alpha]).astype(np.uint8), "RGBA")


def draw_face(w=800, h=1100):
    cx, cy, rx, ry = w / 2, h * 0.47, w * 0.34, h * 0.44
    img = skin_gradient(w, h, cx, cy, rx, ry)
    d = ImageDraw.Draw(img, "RGBA")
    # sunken eye sockets: deep black pits, tiny off-centre pupils
    for side in (-1, 1):
        ex, ey = cx + side * rx * 0.42, cy - ry * 0.22
        for r, alpha in [(rx * 0.27, 90), (rx * 0.205, 170), (rx * 0.145, 255)]:
            d.ellipse([ex - r, ey - r * 1.55, ex + r, ey + r * 1.55],
                      fill=(4, 3, 6, alpha))
        px, py = ex + side * rx * 0.05, ey + ry * 0.03
        d.ellipse([px - 7, py - 9, px + 7, py + 9], fill=(225, 228, 220, 255))
        # blood tears: dark red streaks running down the cheeks
        for i in range(26):
            tx = ex + rng.normal(0, rx * 0.10)
            length = ry * rng.uniform(0.35, 0.85)
            width = rng.uniform(2, 9)
            d.line([tx, ey + ry * 0.08, tx + rng.normal(0, 14), ey + length],
                   fill=(92, 8, 14, int(rng.uniform(120, 235))), width=int(width))
    # nose: two dark slits + shadow
    d.polygon([(cx - 16, cy + ry * 0.16), (cx + 16, cy + ry * 0.16),
               (cx, cy - ry * 0.05)], fill=(30, 26, 30, 150))
    # torn vertical mouth: black gash far too tall, jagged teeth
    mx, my, mw, mh = cx, cy + ry * 0.52, rx * 0.27, ry * 0.40
    pts = []
    for i in range(25):
        ang = i / 24 * 2 * np.pi
        wob = 1 + 0.22 * np.sin(ang * 5 + 1.3)
        pts.append((mx + np.cos(ang) * mw * wob, my + np.sin(ang) * mh))
    d.polygon(pts, fill=(2, 1, 3, 255))
    for i in range(11):  # upper teeth
        tx = mx - mw * 0.8 + i * mw * 0.16
        tl = rng.uniform(26, 64)
        d.polygon([(tx - 11, my - mh * 0.92), (tx + 11, my - mh * 0.92),
                   (tx + rng.normal(0, 5), my - mh * 0.92 + tl)],
                  fill=(172, 164, 146, 255))
    for i in range(9):  # lower teeth, broken
        tx = mx - mw * 0.7 + i * mw * 0.17
        tl = rng.uniform(16, 44)
        d.polygon([(tx - 10, my + mh * 0.94), (tx + 10, my + mh * 0.94),
                   (tx + rng.normal(0, 5), my + mh * 0.94 - tl)],
                  fill=(188, 180, 160, 255))
    # blood from mouth corners
    for side in (-1, 1):
        for i in range(14):
            tx = mx + side * mw * rng.uniform(0.7, 1.0)
            d.line([tx, my + mh * 0.5, tx + rng.normal(0, 10),
                    my + mh * rng.uniform(1.1, 1.6)],
                   fill=(80, 6, 12, int(rng.uniform(110, 220))),
                   width=int(rng.uniform(2, 7)))
    # cracked skin: thin dark branching lines
    for _ in range(46):
        x0 = cx + rng.normal(0, rx * 0.55)
        y0 = cy + rng.normal(0, ry * 0.55)
        x1, y1 = x0, y0
        for _ in range(int(rng.integers(3, 8))):
            x2 = x1 + rng.normal(0, 34); y2 = y1 + rng.normal(6, 34)
            d.line([x1, y1, x2, y2], fill=(28, 24, 28, 170), width=2)
            x1, y1 = x2, y2
    # hair curtain: hundreds of dark strands framing the face
    hair = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    hd = ImageDraw.Draw(hair)
    for _ in range(900):
        side = rng.choice([-1, 1])
        x0 = cx + side * rx * rng.uniform(0.55, 1.25)
        y0 = cy - ry * rng.uniform(0.55, 1.05)
        x1 = x0 + side * rng.normal(18, 30)
        y1 = y0 + rng.uniform(h * 0.35, h * 0.75)
        hd.line([x0, y0, (x0 + x1) / 2 + rng.normal(0, 16), (y0 + y1) / 2, x1, y1],
                fill=(8, 7, 10, int(rng.uniform(120, 255))),
                width=int(rng.uniform(1, 4)))
    img.alpha_composite(hair.filter(ImageFilter.GaussianBlur(1.2)))
    img = img.filter(ImageFilter.GaussianBlur(0.8))
    return vignette_alpha(add_noise(img, 12))


def draw_figure(w=640, h=1200, corpse=False):
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img, "RGBA")
    cx = w / 2
    # tattered robe: dark gradient trapezoid with torn hem
    robe = skin_gradient(w, h, cx, h * 0.55, w * 0.30, h * 0.52,
                         base=(74, 72, 82) if not corpse else (58, 56, 62),
                         edge=(10, 10, 14))
    mask = Image.new("L", (w, h), 0)
    md = ImageDraw.Draw(mask)
    hem = [(cx - w * 0.30 + i * w * 0.06,
            h * (0.97 - (0.05 if i % 2 else 0.0) - rng.uniform(0, 0.03)))
           for i in range(11)]
    md.polygon([(cx - w * 0.13, h * 0.20), (cx + w * 0.13, h * 0.20)] + hem[::-1],
               fill=255)
    robe.putalpha(mask)
    img.alpha_composite(robe)
    d = ImageDraw.Draw(img, "RGBA")
    # long arms ending in claws (corpse: dangling straight, figure: reaching)
    for side in (-1, 1):
        sx, sy = cx + side * w * 0.12, h * 0.24
        if corpse:
            ex, ey = cx + side * w * 0.20, h * 0.66
        else:
            ex, ey = cx + side * w * 0.38, h * 0.58
        mxp, myp = (sx + ex) / 2 + side * w * 0.05, (sy + ey) / 2
        d.line([sx, sy, mxp, myp, ex, ey], fill=(168, 160, 148, 235), width=30)
        d.line([sx, sy, mxp, myp, ex, ey], fill=(40, 38, 44, 120), width=38)
        for f in range(5):  # claw fingers, too long
            ang = np.pi / 2 + (f - 2) * 0.34 + side * 0.15
            fl = rng.uniform(52, 92)
            d.line([ex, ey, ex + np.cos(ang) * fl * 0.6,
                    ey + np.sin(ang) * fl], fill=(176, 168, 154, 245), width=6)
    # head: pale, tilted (corpse hangs forward/down)
    tilt = 0.30 if corpse else 0.30
    head = draw_face(430, 590)
    head = head.rotate(np.degrees(tilt) * (1 if corpse else -1),
                       resample=Image.BICUBIC, expand=True)
    hy = int(h * (0.045 if corpse else 0.0))
    img.alpha_composite(head, (int(cx - head.width / 2 + (26 if corpse else -18)), hy))
    if corpse:  # neck wound + blood down the robe
        d = ImageDraw.Draw(img, "RGBA")
        for i in range(30):
            tx = cx + rng.normal(0, 22)
            d.line([tx, h * 0.235, tx + rng.normal(0, 18),
                    h * rng.uniform(0.34, 0.55)],
                   fill=(84, 7, 13, int(rng.uniform(120, 235))),
                   width=int(rng.uniform(2, 8)))
    img = img.filter(ImageFilter.GaussianBlur(0.7))
    return vignette_alpha(add_noise(img, 10), power=1.3)


if __name__ == "__main__":
    for name, img in [("ghost_face", draw_face()),
                      ("ghost_figure", draw_figure()),
                      ("ghost_corpse", draw_figure(corpse=True))]:
        path = os.path.join(OUT, name + ".png")
        img.quantize(colors=256, method=Image.FASTOCTREE).save(path, optimize=True)
        print(name, img.size, os.path.getsize(path) // 1024, "KB")
