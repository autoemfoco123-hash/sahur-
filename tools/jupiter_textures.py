"""Sector 4 textures (Jupiter).

  textures/sky_jupiter.png     equirectangular sky (2048 x 1024) for a platform drifting in
                               Jupiter's upper clouds: below the horizon the cloud bands (cream,
                               ochre, rust, brown), stretched flat toward the horizon, turbulent,
                               with the Great Red Spot; above, a thick amber haze darkening to a
                               brown-black zenith, a few stars, the small far sun, Io
  textures/clouds_jupiter.png  tileable (1024): the cloud deck under the platform (bands along x)

usage: python3 tools/jupiter_textures.py
"""
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ultra_textures import Noise, smoothstep  # noqa: E402

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "textures")

PALETTE = np.array([
	[0.93, 0.86, 0.72],   # cream zone
	[0.80, 0.60, 0.38],   # ochre
	[0.62, 0.38, 0.22],   # rust belt
	[0.42, 0.26, 0.16],   # brown
	[0.88, 0.74, 0.55],   # pale
	[0.70, 0.48, 0.30],
])


def band_color(b):
	"""b in [0, 1): a colour along the palette, smoothly."""
	x = (b % 1.0) * len(PALETTE)
	i = np.floor(x).astype(int) % len(PALETTE)
	j = (i + 1) % len(PALETTE)
	f = (x - np.floor(x))[..., None]
	f = f * f * (3 - 2 * f)
	return PALETTE[i] * (1 - f) + PALETTE[j] * f


def sky():
	W, H = 2048, 1024
	n = Noise(11, 512)
	u = (np.arange(W) + 0.5) / W
	v = (np.arange(H) + 0.5) / H
	U, V = np.meshgrid(u, v)
	el = (0.5 - V) * np.pi                      # elevation
	img = np.zeros((H, W, 3))
	# --- above: the haze
	up = np.clip(el / (np.pi / 2), 0, 1)
	haze = np.array([0.78, 0.56, 0.34])
	zen = np.array([0.05, 0.035, 0.03])
	top = haze * (1 - up[..., None]) ** 2.2 + zen * (1 - (1 - up[..., None]) ** 2.2)
	stars = (n.at(U * 1400, V * 700) > 0.985) * up * 0.6
	top = top + stars[..., None] * np.array([1.0, 0.95, 0.85])
	# the far sun: small, white, a soft halo
	sun = np.exp(-(((U - 0.62) * 16) ** 2 + ((V - 0.28) * 8) ** 2) * 60) * 1.2 + np.exp(-(((U - 0.62) * 16) ** 2 + ((V - 0.28) * 8) ** 2) * 4) * 0.12
	top = top + sun[..., None] * np.array([1.0, 0.92, 0.8])
	# Io: a small mottled disc
	io_d = np.sqrt(((U - 0.2) * 2048) ** 2 + ((V - 0.18) * 1024) ** 2)
	io = (io_d < 9).astype(float)
	top = top * (1 - io[..., None]) + io[..., None] * np.array([0.85, 0.75, 0.42]) * (0.8 + 0.3 * n.at(U * 900, V * 900))[..., None]
	# --- below: the cloud deck seen in perspective (a plane under us): bands run across the
	# view and crowd together toward the horizon
	down = np.clip(-el, 1e-3, None)
	depth = 1.0 / np.tan(down + 0.012)             # how far away that bit of cloud is
	az = U * 2 * np.pi
	px = np.cos(az) * depth
	pz = np.sin(az) * depth
	lat = pz * 0.09 + 0.55 * n.at(px * 0.12 + 50, pz * 0.12 + 50) + 0.2 * n.at(px * 0.5 + 9, pz * 0.5 + 9)
	clouds = band_color(lat * 0.5)
	swirl = n.at(px * 1.2 + 100, pz * 1.2 + 100)
	clouds = clouds * (0.84 + 0.28 * swirl[..., None])
	# the Great Red Spot, out toward the horizon
	sx, sz = np.cos(0.34 * 2 * np.pi) * 16.0, np.sin(0.34 * 2 * np.pi) * 16.0
	gx = (px - sx) / 4.5
	gz = (pz - sz) / 2.6
	gr = np.sqrt(gx ** 2 + gz ** 2)
	spot = smoothstep(1.0, 0.6, gr)
	rings = 0.5 + 0.5 * np.sin(gr * 12 + n.at(px * 2 + 7, pz * 2 + 7) * 3)
	clouds = clouds * (1 - spot[..., None]) + spot[..., None] * (np.array([0.72, 0.28, 0.16]) * (0.8 + 0.25 * rings[..., None]))
	# the far clouds sink into the haze
	far = np.clip(depth / 60.0, 0, 1)[..., None] ** 0.7
	bottom = clouds * (1 - far) + haze * far
	img = np.where((el >= 0)[..., None], top, bottom)
	Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)).save(os.path.join(OUT, "sky_jupiter.png"))
	print("sky_jupiter.png")


def clouds():
	S = 1024
	n = Noise(23)
	b = n.tile_fbm(S, 3, 4, 1)
	t = n.tile_fbm(S, 10, 4, 2)
	U, V = np.meshgrid(np.arange(S) / S, np.arange(S) / S)
	# bands along x (they run "east-west"), wobbling
	lat = V * 4.0 + 0.35 * b + 0.12 * t
	col = band_color(lat * 0.5)
	col = col * (0.8 + 0.35 * n.tile_fbm(S, 24, 3, 3)[..., None])
	Image.fromarray((np.clip(col, 0, 1) * 255).astype(np.uint8)).save(os.path.join(OUT, "clouds_jupiter.png"))
	print("clouds_jupiter.png")


if __name__ == "__main__":
	sky()
	clouds()
