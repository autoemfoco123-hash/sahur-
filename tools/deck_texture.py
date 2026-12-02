"""Sector 4's deck: steel tread plate (the diamond pattern), welded in panels with rivets along
the seams, a little grime in the corners and orange dust from the clouds. Tileable.
  textures/deck_plate.png   512 px = 3 m (two panels each way)
usage: python3 tools/deck_texture.py
"""
import os

import numpy as np
from PIL import Image, ImageFilter

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "textures")
N = 512
rng = np.random.default_rng(2011)


def tile_noise(scale, octaves=4):
    """Smooth tileable noise in 0..1 (summed, wrapped, blurred white noise)."""
    acc = np.zeros((N, N))
    amp = 1.0
    tot = 0.0
    for o in range(octaves):
        s = max(2, int(scale * 2 ** o))
        small = rng.random((s, s))
        big = np.array(Image.fromarray((small * 255).astype(np.uint8)).resize((N, N), Image.BICUBIC), float) / 255.0
        acc += big * amp
        tot += amp
        amp *= 0.5
    return acc / tot


def main():
    y, x = np.mgrid[0:N, 0:N].astype(float)
    # the tread: raised lozenges in a diamond lattice, alternating 45 degree orientations
    cell = 32.0
    u = (x % cell) / cell - 0.5
    v = (y % cell) / cell - 0.5
    flip = ((x // cell + y // cell) % 2) * 2 - 1          # +1 / -1: the lozenges lean both ways
    a = (u + v * flip) / np.sqrt(2)
    b = (u - v * flip) / np.sqrt(2)
    loz = np.clip(1.0 - ((a / 0.34) ** 2 + (b / 0.085) ** 2), 0, 1)
    # light from the upper left: a bright edge on one side of each bump, a shadow on the other
    gx = np.roll(loz, -1, 1) - np.roll(loz, 1, 1)
    gy = np.roll(loz, -1, 0) - np.roll(loz, 1, 0)
    shade = 0.5 + (-gx - gy) * 1.6
    base = 0.53 + 0.05 * (tile_noise(3) - 0.5)
    lum = base + (shade - 0.5) * 0.22 * (loz > 0.02) + loz * 0.05
    # the panels: welded seams every 256 px, dark and a touch rusty
    seam = np.minimum(np.minimum(x % 256, 256 - x % 256), np.minimum(y % 256, 256 - y % 256))
    seam_k = np.clip(1.0 - seam / 3.0, 0, 1)
    lum = lum * (1.0 - 0.55 * seam_k)
    # rivets along the seams, every 32 px, 9 px in from the edge
    riv = np.zeros((N, N))
    for c in range(16, N, 32):
        for e in (9, 256 - 9, 256 + 9, N - 9):
            for (cx, cy) in ((c, e), (e, c)):
                d = np.sqrt((x - cx) ** 2 + (y - cy) ** 2)
                riv = np.maximum(riv, np.clip(1.0 - d / 3.2, 0, 1))
    lum = lum + riv * 0.16 - np.clip(riv * 3 - 2.4, 0, 1) * 0.1
    # wear: grime gathers in the seams and at random, footpaths polish it
    grime = tile_noise(4, 5)
    lum *= 1.0 - 0.22 * np.clip((grime - 0.55) * 3.0, 0, 1)
    polish = tile_noise(2, 3)
    lum += 0.06 * np.clip((polish - 0.6) * 3.0, 0, 1) * (loz > 0.02)
    # colour: cool steel, warmed by the orange dust of the clouds in the low spots
    dust = np.clip((tile_noise(5, 4) - 0.45) * 2.5, 0, 1) * (1.0 - loz) * 0.55
    r = lum * (1.0 + 0.10 * dust) + 0.03 * dust
    g = lum * (1.0 - 0.02 * dust)
    bch = lum * (1.04 - 0.16 * dust)
    img = np.stack([r, g, bch], -1)
    img += rng.normal(0, 0.012, img.shape)
    out = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8), "RGB").filter(ImageFilter.GaussianBlur(0.4))
    out.save(os.path.join(OUT, "deck_plate.png"))
    print("deck_plate.png", out.size)


if __name__ == "__main__":
    main()
