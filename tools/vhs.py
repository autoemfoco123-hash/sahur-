"""Turn a clean render into a still from a recovered VHS tape.

python vhs.py IN.png OUT.png [--top "PLAY >"] [--bottom "OCT.17 1996 02:13 AM"] [--caption "..."]
       [--seed N] [--crop x,y,w,h] [--red]
"""
import argparse

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

MONO = "/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf"


def box_blur_h(a, r):
    if r <= 0:
        return a
    k = np.ones(2 * r + 1) / (2 * r + 1)
    out = np.empty_like(a)
    for y in range(a.shape[0]):
        out[y] = np.convolve(np.pad(a[y], (r, r), mode="edge"), k, mode="valid")
    return out


def vhs(img, top="", bottom="", caption="", seed=0, red=False, size=(960, 720), low=(352, 264), grain=1.0):
    rng = np.random.default_rng(seed)
    W, H = size
    img = img.convert("RGB")
    # fit to 4:3
    iw, ih = img.size
    tw = int(ih * W / H)
    if tw <= iw:
        x0 = (iw - tw) // 2
        img = img.crop((x0, 0, x0 + tw, ih))
    small = img.resize(low, Image.BILINEAR)
    a = np.asarray(small).astype(np.float64) / 255.0

    # grade: washed out, cold, crushed blacks, hot highlights
    lum = a @ np.array([0.299, 0.587, 0.114])
    sat = 0.5
    a = lum[..., None] * (1 - sat) + a * sat
    a = a * (np.array([1.04, 0.96, 0.86]) if red else np.array([0.93, 1.0, 0.95]))
    a = np.clip((a - 0.035) * 1.3, 0, 1) ** 1.08
    if red:
        a[..., 0] = np.clip(a[..., 0] * 1.25 + 0.03, 0, 1)

    # chroma bleed: blur colour horizontally, keep luma sharp-ish
    Y = a @ np.array([0.299, 0.587, 0.114])
    I = a @ np.array([0.596, -0.274, -0.322])
    Q = a @ np.array([0.211, -0.523, 0.312])
    I = np.roll(box_blur_h(I, 5), 2, axis=1)
    Q = np.roll(box_blur_h(Q, 7), -1, axis=1)
    Y = 0.75 * Y + 0.25 * box_blur_h(Y, 1)
    a = np.stack([Y + 0.956 * I + 0.621 * Q, Y - 0.272 * I - 0.647 * Q, Y - 1.106 * I + 1.703 * Q], -1)
    a = np.clip(a, 0, 1)

    big = Image.fromarray((a * 255).astype(np.uint8)).resize((W, H), Image.BILINEAR)
    b = np.asarray(big).astype(np.float64) / 255.0

    # line jitter, stronger near the bottom (head switching)
    out = np.empty_like(b)
    for y in range(H):
        j = rng.normal(0, 0.8)
        if y > H - 34:
            j += (y - (H - 34)) * 0.9 + rng.normal(0, 4)
        out[y] = np.roll(b[y], int(round(j)), axis=0)
    b = out

    # bloom
    bright = np.clip(b - 0.6, 0, 1)
    bl = Image.fromarray((bright * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(9))
    b = np.clip(b + np.asarray(bl) / 255.0 * 0.9, 0, 1)

    # grain, chroma noise, dropouts
    n = rng.normal(0, 0.05 * grain, (H, W, 1)) + rng.normal(0, 0.02 * grain, (H, W, 3))
    b = b + n
    for _ in range(int(14 * grain)):
        y = rng.integers(0, H)
        x = rng.integers(0, W - 60)
        ln = rng.integers(10, 120)
        b[y : y + 1, x : x + ln] += rng.uniform(0.3, 0.8)
    # tracking band
    by = rng.integers(int(H * 0.15), int(H * 0.85))
    bh = rng.integers(3, 9)
    b[by : by + bh] = np.roll(b[by : by + bh], rng.integers(8, 30), axis=1) * 0.8 + rng.uniform(0.05, 0.2)
    # bottom noise bar
    b[H - 14 :] = b[H - 14 :] * 0.4 + rng.uniform(0, 0.6, (14, W, 1))

    # scanlines and vignette
    b[::2] *= 0.86
    yy, xx = np.mgrid[0:H, 0:W]
    v = ((xx - W / 2) / (W / 2)) ** 2 + ((yy - H / 2) / (H / 2)) ** 2
    b *= np.clip(1.15 - 0.42 * v, 0, 1)[..., None]
    b = np.clip(b, 0, 1)

    im = Image.fromarray((b * 255).astype(np.uint8))
    d = ImageDraw.Draw(im)
    f = ImageFont.truetype(MONO, 34)
    fs = ImageFont.truetype(MONO, 28)

    def osd(xy, text, font):
        x, y = xy
        for dx, dy in ((2, 2), (-1, 0), (1, 0)):
            d.text((x + dx, y + dy), text, font=font, fill=(0, 0, 0))
        d.text((x, y), text, font=font, fill=(236, 236, 230))

    if top:
        osd((48, 40), top, f)
    if bottom:
        osd((48, H - 78), bottom, fs)
    if caption:
        lines = caption.split("\n")
        fc = ImageFont.truetype(MONO, 30)
        hh = 44 * len(lines) + 26
        y0 = H - 140 - hh
        d.rectangle((40, y0, W - 40, y0 + hh), fill=(8, 8, 10))
        for i, ln in enumerate(lines):
            w = d.textlength(ln, font=fc)
            d.text(((W - w) / 2, y0 + 16 + i * 44), ln, font=fc, fill=(235, 235, 235))
    return im


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("inp")
    ap.add_argument("out")
    ap.add_argument("--top", default="")
    ap.add_argument("--bottom", default="")
    ap.add_argument("--caption", default="")
    ap.add_argument("--seed", type=int, default=0)
    ap.add_argument("--crop", default="")
    ap.add_argument("--red", action="store_true")
    ap.add_argument("--grain", type=float, default=1.0)
    a = ap.parse_args()
    img = Image.open(a.inp)
    if a.crop:
        x, y, w, h = map(int, a.crop.split(","))
        img = img.crop((x, y, x + w, y + h))
    vhs(img, a.top, a.bottom, a.caption.replace("\\n", "\n"), a.seed, a.red, grain=a.grain).save(a.out)


if __name__ == "__main__":
    main()
