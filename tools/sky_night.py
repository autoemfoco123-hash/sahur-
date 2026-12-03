"""The skies with the light gone: textures/sky_bliss_night.png (from sky_bliss.png) and
textures/sky_jupiter_night.png (from sky_jupiter.png: the night side, the sun gone under the
cloud tops, the clouds a dim brown you can barely tell from the black).

The Bliss field at night:

The same sky with the light gone out of it: deep navy, the clouds only a paler grey-blue where a
moon you never see catches them, a faint band of glow along the horizon so the hills stand out as a
black line, and a few stars between the clouds.

usage: python3 tools/sky_night.py
"""
import os

import numpy as np
from PIL import Image, ImageFilter

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
W, H = 2048, 1024


def main():
    src = Image.open(os.path.join(ROOT, "textures", "sky_bliss.png")).convert("RGB").resize((W, H), Image.LANCZOS)
    a = np.asarray(src).astype(float) / 255.0
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    # cloud: bright and unsaturated; clear sky: blue
    sat = (np.max(a, -1) - np.min(a, -1)) / (np.max(a, -1) + 1e-4)
    cloud = np.clip((1.0 - sat * 1.6) * (r + g + b) / 3.0 * 1.3, 0, 1) ** 1.3
    ys = (np.arange(H) + 0.5) / H                       # 0 top .. 0.5 horizon .. 1 bottom
    el = np.clip((0.5 - ys) / 0.5, -1, 1)[:, None] * np.ones((1, W))   # elevation 1 up .. 0 horizon
    base = np.array([0.006, 0.009, 0.024])
    horizon = np.array([0.03, 0.035, 0.05])
    hz = np.exp(-np.clip(el, 0, 1) / 0.08)[..., None]
    col = base * (1 - hz) + horizon * hz
    moon = np.array([0.04, 0.046, 0.062])
    col = col * (1 - cloud[..., None] * 0.85) + moon * cloud[..., None]
    # stars where the sky is clear, more of them higher up
    rng = np.random.default_rng(67)
    st = np.zeros((H, W))
    n = 2600
    ys_ = (rng.random(n) ** 1.6) * H * 0.5
    xs_ = rng.random(n) * W
    mag = rng.random(n) ** 6
    for x, y, m in zip(xs_.astype(int), ys_.astype(int), mag):
        st[y, x] = max(st[y, x], 0.15 + 0.85 * m)
    st = np.asarray(Image.fromarray((st * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.55))).astype(float) / 255.0 * 2.2
    clear = np.clip(1.0 - cloud * 2.2, 0, 1) * np.clip(el * 6.0, 0, 1)
    col += (np.array([0.75, 0.8, 0.95]) * (st * clear)[..., None]) * 0.5
    # below the horizon: black ground
    col *= np.clip(1.0 + el * 30.0, 0.0, 1.0)[..., None] * 0.97 + 0.03
    col = np.clip(col, 0, 1)
    out = Image.fromarray((col ** (1 / 1.0) * 255).astype(np.uint8), "RGB")
    path = os.path.join(ROOT, "textures", "sky_bliss_night.png")
    out.save(path)
    print("wrote", path, out.size)


def jupiter():
    src = Image.open(os.path.join(ROOT, "textures", "sky_jupiter.png")).convert("RGB").resize((W, H), Image.LANCZOS)
    a = np.asarray(src).astype(float) / 255.0
    lum = a @ np.array([0.3, 0.55, 0.15])
    # the sun and the little moon: gone (filled from the sky around them)
    ys0 = (np.arange(H) + 0.5) / H
    hot = (lum > 0.6) & (ys0[:, None] < 0.42)        # (only up in the sky: not the bright cloud tops)
    hot = np.asarray(Image.fromarray((hot * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(31))).astype(float) / 255.0
    bl = np.stack([np.asarray(Image.fromarray((a[..., i] * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(40))).astype(float) / 255.0 for i in range(3)], -1)
    a = a * (1 - hot[..., None]) + np.minimum(bl, 0.12) * hot[..., None]
    ys = (np.arange(H) + 0.5) / H
    el = np.clip((0.5 - ys) / 0.5, -1, 1)[:, None] * np.ones((1, W))
    # the cloud tops below the horizon: a dim brown, darker the further down you look
    below = np.clip(-el * 4.0, 0, 1)[..., None]
    col = a * (0.07 * (1 - below) + 0.045 * below)
    # the sky above: black, a faint dusty glow along the horizon where the sun went down
    sky = np.clip(el * 8.0, 0, 1)[..., None]
    col = col * (1 - sky) + (np.array([0.012, 0.008, 0.005]) + np.array([0.05, 0.03, 0.015]) * np.exp(-np.clip(el, 0, 1) / 0.06)[..., None]) * sky
    rng = np.random.default_rng(76)
    st = np.zeros((H, W))
    for _ in range(3200):
        y = int((rng.random() ** 1.4) * H * 0.47)
        x = int(rng.random() * W)
        st[y, x] = max(st[y, x], 0.2 + 0.8 * rng.random() ** 6)
    st = np.asarray(Image.fromarray((st * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.55))).astype(float) / 255.0 * 2.0
    col += np.array([0.8, 0.8, 0.9]) * st[..., None] * 0.55 * sky
    out = Image.fromarray((np.clip(col, 0, 1) * 255).astype(np.uint8), "RGB")
    path = os.path.join(ROOT, "textures", "sky_jupiter_night.png")
    out.save(path)
    print("wrote", path, out.size)


if __name__ == "__main__":
    main()
    jupiter()
