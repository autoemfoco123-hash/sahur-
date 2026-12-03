"""The app icon, every platform's, from one render of Tung's face (tools/icon_render.gd).

Tung, the analog-horror cut: a charred log caught in the goggle torch, the black all round it,
two pinpricks deep in the eye holes and the splinter grin. The big sizes are on tape (chroma
smear, scanlines, grain); the small ones are clean so they still read.

  icon.png                        256, the project icon (the game window's icon)
  icons/android_192.png           the legacy launcher icon
  icons/android_fg_432.png        adaptive icon: the face, inside the launcher's safe circle
  icons/android_bg_432.png        adaptive icon: black
  icons/mac_1024.png              macOS: the rounded tile on Apple's 1024 grid, with its shadow
  icons/sahur.ico                 Windows: 16..256 (tools/win_icon.py puts it in the .exe)
  EXTRA/icone-512.png             the Play Store listing icon           (with --extra EXTRA)
  EXTRA/favicon.png, EXTRA/apple-touch-icon.png    the site

usage: python3 tools/app_icon.py RENDER.png [--extra DIR]
"""
import io
import os
import struct
import sys

import numpy as np
from PIL import Image, ImageFilter

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
M = 1024
rng = np.random.default_rng(67)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def to_img(a, mode="RGB"):
    return Image.fromarray(np.clip(a * 255 + 0.5, 0, 255).astype(np.uint8), mode)


def blur(a, r):
    return np.stack([np.asarray(to_img(a[..., i], "L").filter(ImageFilter.GaussianBlur(r))).astype(float) / 255 for i in range(a.shape[2])], -1)


def shift(a, dx):
    return np.roll(a, dx, axis=1)


def grade(src):
    """The render, toned: blacks crushed, the wood warm, the pinpricks blooming."""
    x = np.asarray(src.convert("RGB").resize((M, M), Image.LANCZOS)).astype(float) / 255
    x = np.clip((x - 0.012) / 0.96, 0, 1)
    x = x * 0.7 + x * x * (3 - 2 * x) * 0.3
    x *= np.array([1.02, 0.95, 0.88])
    lum = x @ np.array([0.3, 0.59, 0.11])
    # the pinpricks are pure white: bloom only them (the teeth stay crisp)
    hot = np.clip((lum - 0.96) / 0.04, 0, 1)[..., None] * np.ones(3)
    glow = blur(hot, 5) * 0.9 + blur(hot, 18) * 0.6 + blur(hot, 50) * 0.35
    x = x + glow * np.array([1.0, 0.95, 0.82])
    # the torch's circle: it dies into black before the corners
    yy, xx = np.mgrid[0:M, 0:M] / (M - 1.0)
    r = np.hypot(xx - 0.5, (yy - 0.48) * 1.05)
    x *= (1.0 - smooth(0.34, 0.72, r) * 0.95)[..., None]
    return np.clip(x, 0, 1)


def tape(x):
    """On tape: the colour smears sideways, scanlines, grain."""
    y = x.copy()
    y[..., 0] = shift(x, 3)[..., 0] * 0.8 + x[..., 0] * 0.2
    y[..., 2] = shift(x, -3)[..., 2] * 0.8 + x[..., 2] * 0.2
    rows = np.arange(M)
    y *= np.where(rows % 4 == 0, 0.88, 1.0)[:, None, None]
    y += rng.normal(0, 0.028, (M, M, 1))
    return np.clip(y, 0, 1)


def sharpen(im):
    return im.filter(ImageFilter.UnsharpMask(radius=0.8, percent=70, threshold=1))


def rounded(im, size, inset, radius, shadow=False):
    """The square on a transparent tile with rounded corners (drawn 4x and scaled down)."""
    k = 4
    big = size * k
    yy, xx = np.mgrid[0:big, 0:big] + 0.5
    a, b = inset * k, (size - inset) * k
    rr = radius * k
    cx = np.clip(xx, a + rr, b - rr)
    cy = np.clip(yy, a + rr, b - rr)
    inside = (np.hypot(xx - cx, yy - cy) <= rr) & (xx >= a) & (xx <= b) & (yy >= a) & (yy <= b)
    mask = Image.fromarray((inside * 255).astype(np.uint8)).resize((size, size), Image.LANCZOS)
    tile = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    if shadow:
        sh = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        dark = Image.new("RGBA", (size, size), (0, 0, 0, 120))
        m2 = Image.new("L", (size, size), 0)
        m2.paste(mask, (0, int(size * 0.012)))
        sh.paste(dark, (0, 0), m2.filter(ImageFilter.GaussianBlur(size * 0.014)))
        tile = Image.alpha_composite(tile, sh)
    body = im.resize((size - 2 * inset, size - 2 * inset), Image.LANCZOS).convert("RGBA")
    face = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    face.paste(body, (inset, inset))
    face.putalpha(mask)
    return Image.alpha_composite(tile, face)


def write_ico(path, images):
    """An .ico of PNG entries (Vista and later read PNG at every size)."""
    blobs = []
    for im in images:
        b = io.BytesIO()
        im.save(b, "PNG", optimize=True)
        blobs.append((im.size[0], b.getvalue()))
    out = struct.pack("<HHH", 0, 1, len(blobs))
    off = 6 + 16 * len(blobs)
    for s, data in blobs:
        out += struct.pack("<BBBBHHII", s % 256, s % 256, 0, 0, 1, 32, len(data), off)
        off += len(data)
    out += b"".join(d for _, d in blobs)
    open(path, "wb").write(out)


def main():
    src = Image.open(sys.argv[1])
    extra = sys.argv[sys.argv.index("--extra") + 1] if "--extra" in sys.argv else None
    clean = grade(src)
    taped = tape(clean)
    big = to_img(taped)                       # 128 px and up: on tape
    small = to_img(clean)                     # below: clean, sharpened after scaling

    def full(size):
        if size >= 128:
            return big.resize((size, size), Image.LANCZOS)
        return sharpen(small.resize((size, size), Image.LANCZOS))

    icons = os.path.join(ROOT, "icons")
    os.makedirs(icons, exist_ok=True)
    open(os.path.join(icons, ".gdignore"), "w").close()
    full(256).save(os.path.join(ROOT, "icon.png"), optimize=True)
    full(192).save(os.path.join(icons, "android_192.png"), optimize=True)
    # adaptive: the launcher shows the middle 66% of the 432 layer, cut to a circle or squircle.
    # The face sits at 360 px so the grin's corners stay inside the circle
    fg = Image.new("RGBA", (432, 432), (0, 0, 0, 0))
    f = big.resize((360, 360), Image.LANCZOS).convert("RGBA")
    yy, xx = np.mgrid[0:360, 0:360] / 359.0
    fade = 1.0 - smooth(0.4, 0.5, np.maximum(np.abs(xx - 0.5), np.abs(yy - 0.5)))
    f.putalpha(Image.fromarray((fade * 255).astype(np.uint8)))
    fg.paste(f, (36, 36), f)
    fg.save(os.path.join(icons, "android_fg_432.png"), optimize=True)
    Image.new("RGB", (432, 432), (3, 2, 2)).save(os.path.join(icons, "android_bg_432.png"))
    # macOS: Apple's grid, an 824 tile with 185 corners on a 1024 canvas, a soft shadow under it
    rounded(big, 1024, 100, 185, shadow=True).save(os.path.join(icons, "mac_1024.png"), optimize=True)
    # Windows: a rounded tile, almost edge to edge
    ico = [rounded(full(s) if s >= 128 else full(s), s, 0 if s < 48 else max(1, s // 32), max(2, round(s * 0.16))) for s in (16, 32, 48, 64, 128, 256)]
    write_ico(os.path.join(icons, "sahur.ico"), ico)
    if extra:
        os.makedirs(extra, exist_ok=True)
        full(512).save(os.path.join(extra, "icone-512.png"), optimize=True)
        rounded(full(64), 64, 0, 12).save(os.path.join(extra, "favicon.png"), optimize=True)
        full(180).save(os.path.join(extra, "apple-touch-icon.png"), optimize=True)
    print("icons written")


if __name__ == "__main__":
    main()
