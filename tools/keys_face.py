"""The face on the keys, as an old tape remembers it: textures/keys_face.png (from key_front.png).

The photo's face, pressed into tarnished brass: the gold gone brown and green, grime in every
crease, pitting, scratches. The eyes are gone: two black holes (the model sinks them deep and puts
a pinprick at the bottom). Rust has run out of them, down the cheeks, like tears that dried. The
mouth is a ventriloquist dummy's: a seam along the lips and two seams straight down to the chin,
where the jaw drops. The texture covers the bow's ellipse (its bounding box); the model maps it.

usage: python3 tools/keys_face.py
"""
import os

import numpy as np
from PIL import Image, ImageFilter

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
TW, TH = 512, 640

# the bow in the photo (px): centre and radii. Face features in the bow's -1..1 space (x right,
# y down, as seen from the front)
PC = (188.0, 210.0)
PR = (178.0, 180.0)
EYES = [(-0.27, -0.31), (0.28, -0.31)]
EYE_R = (0.135, 0.085)
MOUTH_Y = 0.44
MOUTH_HW = 0.38           # the jaw's half width (the seams run straight down: keys_model.gd JAW_HW)
CHIN_HW = 0.38
CHIN_Y = 0.9

rng = np.random.default_rng(1406)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def blur(a, r):
    im = Image.fromarray(np.clip(a * 255, 0, 255).astype(np.uint8))
    return np.asarray(im.filter(ImageFilter.GaussianBlur(r))).astype(float) / 255.0


def fbm(h, w, scale, octaves=5, seed=0):
    r = np.random.default_rng(seed)
    out = np.zeros((h, w))
    amp = 1.0
    tot = 0.0
    for o in range(octaves):
        s = max(2, int(scale * 2 ** o))
        g = r.random((s + 1, s + 1))
        im = Image.fromarray((g * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
        out += np.asarray(im).astype(float) / 255.0 * amp
        tot += amp
        amp *= 0.5
    return out / tot


def main():
    src = Image.open(os.path.join(ROOT, "textures", "key_front.png")).convert("RGBA")
    sa = np.asarray(src).astype(float) / 255.0
    ys, xs = np.mgrid[0:TH, 0:TW]
    nx = (xs + 0.5) / TW * 2 - 1
    ny = (ys + 0.5) / TH * 2 - 1
    # sample the photo (bilinear)
    px = PC[0] + nx * PR[0]
    py = PC[1] + ny * PR[1]
    x0 = np.clip(np.floor(px).astype(int), 0, src.width - 2)
    y0 = np.clip(np.floor(py).astype(int), 0, src.height - 2)
    fx = np.clip(px - x0, 0, 1)[..., None]
    fy = np.clip(py - y0, 0, 1)[..., None]
    c = (sa[y0, x0] * (1 - fx) * (1 - fy) + sa[y0, x0 + 1] * fx * (1 - fy)
         + sa[y0 + 1, x0] * (1 - fx) * fy + sa[y0 + 1, x0 + 1] * fx * fy)
    rgb = c[..., :3]
    alpha = c[..., 3]
    # the ring hole at the top of the photo and everything outside it: fill from around (inpaint)
    alpha = np.where(np.hypot(nx - 0.0, (ny + 0.8) / 0.75) < 0.2, 0.0, alpha)
    known = alpha > 0.6
    fill = rgb * known[..., None]
    wsum = known.astype(float)
    for r in [3, 6, 12, 24, 48, 96]:
        f = np.stack([blur(fill[..., i], r) for i in range(3)], -1)
        w = blur(wsum, r)[..., None]
        est = f / np.maximum(w, 1e-4)
        rgb = np.where(known[..., None], rgb, np.where(w > 0.02, est, rgb))
        known2 = (w[..., 0] > 0.05) | known
        fill = rgb * known2[..., None]
        wsum = known2.astype(float)
        known = known2
    lum = rgb @ np.array([0.3, 0.55, 0.15])
    # creases and bumps (the photo's own shading, high-passed)
    hp = lum - blur(lum, 9)
    # ---- tarnished brass
    dark = np.array([0.11, 0.085, 0.045])
    brass = np.array([0.5, 0.38, 0.17])
    bright = np.array([0.74, 0.6, 0.3])
    t = smooth(0.25, 0.95, lum)[..., None]
    col = dark * (1 - t) + brass * t
    col = col + (bright - brass) * smooth(0.82, 1.0, lum)[..., None] * 0.5
    # a little of the skin left under the metal (the uncanny part)
    skin = rgb * np.array([0.62, 0.5, 0.36])
    col = col * 0.72 + skin * 0.28
    # grime in every crease, polish on every bump
    col *= (1.0 + np.clip(hp, -0.2, 0.2)[..., None] * 3.2)
    big = fbm(TH, TW, 3, 5, 11)
    mid = fbm(TH, TW, 12, 4, 12)
    fine = fbm(TH, TW, 48, 3, 13)
    # verdigris: green-blue crust in the hollows and in patches
    verd = smooth(0.62, 0.82, big * 0.7 + mid * 0.5 - np.clip(hp, -0.1, 0.1) * 2.5)
    verd = np.maximum(verd, smooth(0.04, 0.1, -hp) * 0.6)          # and in the creases
    col = col * (1 - verd[..., None] * 0.55) + np.array([0.15, 0.24, 0.19]) * verd[..., None] * 0.55
    # black grime blooms
    grime = smooth(0.5, 0.8, mid * 0.6 + fine * 0.5)
    col *= (1 - grime[..., None] * 0.45)
    # pitting
    pits = (rng.random((TH, TW)) < 0.0012).astype(float) * rng.uniform(0.2, 1.0, (TH, TW))
    pits = blur(pits, 1.1) * 5
    col *= (1 - np.clip(pits, 0, 0.45)[..., None])
    # scratches: thin bright lines, mostly diagonal
    sc = np.zeros((TH, TW))
    for _ in range(140):
        x, y = rng.uniform(0, TW), rng.uniform(0, TH)
        a = rng.normal(0.6, 0.5)
        ln = rng.uniform(8, 70)
        for s in np.linspace(0, ln, int(ln)):
            xi, yi = int(x + np.cos(a) * s), int(y + np.sin(a) * s)
            if 0 <= xi < TW and 0 <= yi < TH:
                sc[yi, xi] = max(sc[yi, xi], rng.uniform(0.3, 1.0))
    sc = blur(sc, 0.6)
    col += np.array([0.5, 0.42, 0.26]) * np.clip(sc, 0, 1)[..., None] * 0.35
    # ---- the eyes: gone. Black holes, a ring of crust round each
    for ex, ey in EYES:
        d = np.hypot((nx - ex) / EYE_R[0], (ny - ey) / EYE_R[1])
        hole = 1.0 - smooth(0.6, 1.05, d)
        rim = np.exp(-((d - 1.15) / 0.2) ** 2)
        col *= (1 - hole[..., None] * 0.985)
        col = col * (1 - rim[..., None] * 0.5) + np.array([0.22, 0.08, 0.03]) * rim[..., None] * 0.5
        # rust ran out of it and dried: a few streaks down the cheek
        for k in range(rng.integers(4, 7)):
            sx = ex + rng.uniform(-0.09, 0.09)
            top = ey + EYE_R[1] * 0.6
            ln = rng.uniform(0.25, 0.75)
            wdt = rng.uniform(0.008, 0.022)
            wob = rng.uniform(0, 6)
            xx = sx + 0.012 * np.sin(ny * 18 + wob)
            m = np.exp(-((nx - xx) / wdt) ** 2) * (ny > top) * (1 - smooth(top + ln * 0.6, top + ln, ny))
            m *= 0.55 + 0.45 * mid
            col = col * (1 - m[..., None] * 0.8) + np.array([0.2, 0.05, 0.02]) * m[..., None] * 0.8
    # ---- the mouth: a dummy's. The seam between the lips, and two seams down to the chin
    lips = np.exp(-((ny - MOUTH_Y) / 0.012) ** 2) * (np.abs(nx) < MOUTH_HW + 0.02)
    hw = MOUTH_HW + (CHIN_HW - MOUTH_HW) * np.clip((ny - MOUTH_Y) / (CHIN_Y - MOUTH_Y), 0, 1)
    side = sum(np.exp(-((nx - s * hw) / 0.007) ** 2) for s in (-1, 1)) * (ny > MOUTH_Y) * (ny < CHIN_Y + 0.05)
    bottom = np.exp(-((ny - CHIN_Y) / 0.008) ** 2) * (np.abs(nx) < CHIN_HW)
    seam = np.clip(lips + side + bottom, 0, 1)
    col *= (1 - seam[..., None] * 0.9)
    # stains running from the corners of the mouth down the seams
    for s in (-1, 1):
        m = np.exp(-((nx - s * hw) / 0.03) ** 2) * (ny > MOUTH_Y) * (ny < CHIN_Y) * (0.5 + 0.5 * fine)
        col = col * (1 - m[..., None] * 0.5) + np.array([0.12, 0.03, 0.015]) * m[..., None] * 0.5
    # the edge of the plate, under the rim: darker
    r = np.hypot(nx, ny)
    col *= (1 - smooth(0.78, 1.0, r)[..., None] * 0.6)
    col = np.clip(col, 0, 1)
    out = Image.fromarray((col * 255).astype(np.uint8), "RGB")
    path = os.path.join(ROOT, "textures", "keys_face.png")
    out.save(path)
    print("wrote", path, out.size)


if __name__ == "__main__":
    main()
