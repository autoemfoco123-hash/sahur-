"""Sector 4, the end: caseoh's stand and the Jupiter Keyscient (analog horror). All generated.

  textures/keyscient_face.png   the face in the bow of the key: too long, too pale, two black
                                sockets too far apart, no nose (two slits), a keyhole for a mouth,
                                tally marks scratched into the skin; low-res, smeared, taped over
  textures/rust_iron.png        tileable: black iron, rust blooms, pitting, scratches
  textures/eas_card.png         the emergency card that interrupts everything (white on black)
  sounds/rifle_shot.wav         caseoh's emergency rifle: a crack, a boom, the echo across the deck
  sounds/eas_alert.wav          three data bursts, then the two-tone attention signal
  sounds/static_burst.wav       the picture breaking up
  sounds/keyscient_rise.wav     it comes up out of the clouds: a metal groan the size of a building
  sounds/keyscient_turn.wav     a key turning in a lock the size of a planet
  sounds/keyscient_scream.wav   what it does when it dies
  sounds/keyscient_see.wav      the tone you hear when it looks at you
  sounds/amb_keyscient.wav      loop: a warped tape of a drone, almost-voices, hiss, dropouts
  sounds/teeth_fall.wav         its teeth coming down on the deck

usage: python3 tools/jupiter_boss.py
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import dsp  # noqa: E402
from dsp import SR, bp, env_exp, hp, lp, secs, tt, white  # noqa: E402
from ultra_textures import Noise, smoothstep  # noqa: E402

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
TEX = os.path.join(ROOT, "textures")
SND = os.path.join(ROOT, "sounds")
MONO = os.path.join(ROOT, "fonts", "Inter-Medium.ttf")
rng = np.random.default_rng(4011)

# where the face's features sit (uv, 0..1): the game puts the pupils and lids there
EYE_L = (0.335, 0.39)
EYE_R = (0.675, 0.405)
EYE_R_SIZE = (0.105, 0.13)


# ------------------------------------------------------------------ textures
def face():
	S = 512
	n = Noise(77, 256)
	v, u = np.mgrid[0:S, 0:S] / float(S)
	# an elongated oval, a little lopsided
	cx, cy = 0.5 + 0.015 * np.sin(v * 7.0), 0.52
	d = np.sqrt(((u - cx) / (0.33 + 0.05 * (1 - v))) ** 2 + ((v - cy) / 0.5) ** 2)
	mask = smoothstep(1.0, 0.965, d)
	# skin: grey-white, blotched, cheeks sunken
	blot = n.at(u * 6, v * 6) * 0.6 + n.at(u * 22, v * 22) * 0.4
	skin = 0.66 + 0.16 * blot
	for sx in (0.27, 0.73):
		skin -= 0.2 * np.exp(-(((u - sx) / 0.08) ** 2 + ((v - 0.62) / 0.14) ** 2))
	skin -= 0.12 * np.exp(-(((u - 0.5) / 0.3) ** 2 + ((v - 0.18) / 0.1) ** 2))       # the brow, dark
	skin *= 0.75 + 0.25 * smoothstep(1.0, 0.55, d)                                  # grime toward the edges
	col = np.stack([skin * 1.0, skin * 0.98, skin * 0.93], -1)
	# the sockets: black, deep, ragged edges, a little uneven
	for (ex, ey), (rx, ry) in [(EYE_L, (0.1, 0.12)), (EYE_R, EYE_R_SIZE)]:
		ed = np.sqrt(((u - ex) / rx) ** 2 + ((v - ey) / ry) ** 2) + 0.08 * (n.at(u * 40, v * 40) - 0.5)
		col *= (smoothstep(0.75, 1.35, ed) * 0.97 + 0.03)[..., None]
		col *= (1.0 - 0.35 * np.exp(-((ed - 1.4) / 0.35) ** 2))[..., None]          # bruised rim
		# black running down from them, in streaks
		for k in range(5):
			sx = ex + rx * rng.uniform(-0.7, 0.7)
			ln = rng.uniform(0.12, 0.32)
			w = rng.uniform(0.004, 0.009)
			drip = np.exp(-((u - sx - 0.01 * np.sin(v * 40 + k)) / w) ** 2) * smoothstep(ey, ey + 0.05, v) * smoothstep(ey + ln, ey + ln * 0.6, v)
			col *= (1.0 - 0.85 * drip)[..., None]
	# no nose: two slits
	for sx in (0.475, 0.525):
		sl = np.exp(-(((u - sx) / 0.006) ** 2 + ((v - 0.56) / 0.03) ** 2))
		col *= (1.0 - 0.9 * sl)[..., None]
	# the mouth: a keyhole, too far down, with small teeth round the edge of the circle
	kh_c = (0.5, 0.71)
	r_c = np.sqrt((u - kh_c[0]) ** 2 + (v - kh_c[1]) ** 2)
	hole = (r_c < 0.05) | ((v > kh_c[1]) & (v < 0.86) & (np.abs(u - 0.5) < 0.018 + (v - kh_c[1]) * 0.22))
	edge = np.abs(r_c - 0.05) < 0.008
	teeth = edge & (np.sin(np.arctan2(v - kh_c[1], u - kh_c[0]) * 18.0) > 0.2) & (v < kh_c[1] + 0.02)
	col[hole] = 0.02
	col[teeth] = [0.86, 0.84, 0.74]
	# the corners of a smile that is not there, carved thin out to the cheeks
	for sgn in (-1, 1):
		x0 = 0.5 + sgn * 0.06
		xs = np.linspace(0, 0.24, 300)
		for x in xs:
			px, py = x0 + sgn * x, 0.7 - 0.25 * x * x * 4 + 0.02 * x
			iy, ix = int(py * S), int(px * S)
			if 0 <= iy < S and 0 <= ix < S:
				col[max(0, iy - 1):iy + 1, ix] *= 0.45
	# tally marks scratched into the forehead and cheeks
	img = Image.fromarray((np.clip(col, 0, 1) * 255).astype(np.uint8))
	d2 = ImageDraw.Draw(img)
	for (bx, by) in [(150, 120), (300, 110), (110, 300), (360, 300)]:
		for k in range(5):
			x = bx + k * 9
			d2.line([(x, by), (x + rng.integers(-3, 3), by + 30)], fill=(88, 40, 36), width=2)
		d2.line([(bx - 4, by + 24), (bx + 42, by + 6)], fill=(88, 40, 36), width=2)
	a = np.asarray(img).astype(float) / 255.0
	# a strip of tape across the forehead, "2011" written on it
	img = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8))
	tape = Image.new("RGBA", (190, 46), (214, 206, 170, 220))
	td = ImageDraw.Draw(tape)
	td.text((40, 4), "2011", font=ImageFont.truetype(os.path.join(ROOT, "fonts", "NothingYouCouldDo.ttf"), 34), fill=(30, 30, 40, 255))
	tape = tape.rotate(-8, expand=True)
	img.paste(tape, (150, 52), tape)
	a = np.asarray(img).astype(float) / 255.0
	# old tape: low-res, smeared sideways, noise, colour bleed
	small = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).resize((160, 160), Image.BILINEAR).resize((S, S), Image.BILINEAR)
	a = np.asarray(small).astype(float) / 255.0
	a[..., 0] = np.roll(a[..., 0], 3, axis=1)
	a += rng.normal(0, 0.05, a.shape)
	for y in rng.integers(0, S, 14):
		a[y:y + 2] = np.roll(a[y:y + 2], rng.integers(-12, 12), axis=1)
	a = np.clip(a, 0, 1)
	rgba = np.concatenate([a, mask[..., None]], -1)
	Image.fromarray((rgba * 255).astype(np.uint8), "RGBA").save(os.path.join(TEX, "keyscient_face.png"))
	print("keyscient_face.png")


def rust():
	S = 512
	n = Noise(31)
	b = n.tile_fbm(S, 4, 5, 1)
	f = n.tile_fbm(S, 18, 3, 2)
	pit = n.tile_fbm(S, 60, 2, 3)
	iron = np.array([0.06, 0.057, 0.054])
	rst = np.array([0.24, 0.11, 0.05])
	k = smoothstep(0.45, 0.75, b + 0.25 * f)[..., None]
	col = iron * (1 - k) + rst * k
	col *= (0.8 + 0.4 * f)[..., None]
	col *= (1.0 - 0.5 * smoothstep(0.7, 0.85, pit))[..., None]
	img = Image.fromarray((np.clip(col, 0, 1) * 255).astype(np.uint8))
	d = ImageDraw.Draw(img)
	for _ in range(60):
		x, y = rng.integers(0, S, 2)
		ln = rng.integers(10, 60)
		ang = rng.uniform(-0.4, 0.4)
		d.line([(x, y), (x + ln * np.cos(ang), y + ln * np.sin(ang))], fill=(70, 66, 60), width=1)
	img.save(os.path.join(TEX, "rust_iron.png"))
	print("rust_iron.png")


def eas_card():
	W, H = 1024, 512
	img = Image.new("RGB", (W, H), (6, 6, 8))
	d = ImageDraw.Draw(img)
	big = ImageFont.truetype(MONO, 46)
	mid = ImageFont.truetype(MONO, 25)
	d.rectangle([150, 60, W - 150, 118], fill=(200, 16, 16))
	d.text((180, 66), "EMERGENCY BROADCAST", font=big, fill=(255, 255, 255))
	lines = ["JUPITER RELAY  ·  2011  ·  CHANNEL 0", "", "THIS IS NOT A TEST.", "THE KEYSCIENT IS AWAKE.", "IT KNOWS THE DOOR YOU CAME THROUGH.", "DO NOT LET IT LEARN YOUR FACE."]
	for i, t in enumerate(lines):
		d.text((180, 140 + i * 37), t, font=mid, fill=(236, 236, 236))
	a = np.asarray(img).astype(float) / 255.0
	a += rng.normal(0, 0.03, a.shape)
	a[::3] *= 0.85
	Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).save(os.path.join(TEX, "eas_card.png"))
	print("eas_card.png")


# ------------------------------------------------------------------ sounds
def write(name, x, peak=0.9, verb=None, wet=0.3, loop=False):
	if verb:
		x = dsp.verb(x, verb, wet=wet, dry=1.0)[:, :x.shape[-1]]
	dsp.write(os.path.join(SND, name), x, peak=peak, loop=loop)
	print(name)


def rifle():
	D = 2.8
	x = np.zeros(secs(D))
	crack = hp(white(0.03), 1800) * env_exp(secs(0.03), 90) * 1.0
	t = tt(0.25)
	boom = np.sin(2 * np.pi * (90 * np.exp(-t * 12) + 40) * t) * np.exp(-t * 14) * 1.2
	body = lp(white(0.25), 1200) * np.exp(-t * 18) * 0.7
	dsp.place(x, crack, 0.0)
	dsp.place(x, boom + body, 0.0)
	# the echo off the deck and the clouds: two slaps and a roll
	for at, g in [(0.18, 0.25), (0.41, 0.14)]:
		dsp.place(x, lp(boom + body, 900) * g, at)
	roll = lp(dsp.brown(2.2), 260) * np.exp(-tt(2.2) * 1.8) * 0.6
	dsp.place(x, roll, 0.12)
	clk = bp(white(0.02), 2000, 6000) * env_exp(secs(0.02), 120) * 0.25
	dsp.place(x, clk, 0.55)
	write("rifle_shot.wav", x, peak=0.95, verb="far", wet=0.25)


def eas():
	D = 7.2
	x = np.zeros(secs(D))
	baud = 520.83
	for k in range(3):
		bits = rng.integers(0, 2, int(0.52 * baud))
		f = np.repeat(np.where(bits > 0, 2083.3, 1562.5), int(SR / baud))
		s = np.sin(2 * np.pi * np.cumsum(f) / SR) * 0.5
		dsp.place(x, s, 0.2 + k * 1.0)
	t = tt(3.4)
	tone = (np.sin(2 * np.pi * 853 * t) + np.sin(2 * np.pi * 960 * t)) * 0.45
	tone = np.tanh(tone * 1.6) * 0.8
	dsp.place(x, tone, 3.5)
	hiss = bp(white(D), 1000, 7000) * 0.03
	x = x + hiss
	x = lp(x, 3800)                       # a cheap speaker, an old tv
	write("eas_alert.wav", x, peak=0.85)


def static_burst():
	D = 1.4
	t = tt(D)
	s = bp(white(D), 600, 8000) * (0.5 + 0.5 * (np.sin(2 * np.pi * 37 * t) > 0))
	s += np.sin(2 * np.pi * 15734 * t) * 0.05 + np.sin(2 * np.pi * 60 * t) * 0.15
	s *= np.clip(t / 0.01, 0, 1) * np.clip((D - t) / 0.3, 0, 1)
	s = np.round(s * 18) / 18
	write("static_burst.wav", s, peak=0.8)


def metal_groan(D, f0, f1, cluster=6):
	t = tt(D)
	out = np.zeros(len(t))
	for k in range(cluster):
		det = rng.uniform(-0.05, 0.05)
		f = np.geomspace(f0, f1, len(t)) * (1 + det) * (1 + 0.01 * np.sin(2 * np.pi * rng.uniform(0.2, 0.7) * t))
		ph = np.cumsum(f) / SR
		saw = 2 * (ph % 1.0) - 1
		out += saw
	out = bp(out / cluster, 60, 1400)
	out = dsp.tvf(out, 300 + 900 * np.abs(np.sin(2 * np.pi * 0.4 * t)), "bp", q=3.0)
	return out


def rise():
	D = 9.5
	t = tt(D)
	g = metal_groan(D, 70, 38) * np.clip(t / 2.0, 0, 1) * 1.2
	sub = np.sin(2 * np.pi * 28 * t) * 0.6 * np.clip(t / 4.0, 0, 1)
	creak = np.zeros(len(t))
	for k in range(9):
		d = rng.uniform(0.3, 0.9)
		tk = tt(d)
		f = rng.uniform(140, 420) * (1 + 0.6 * tk / d)
		c = np.sign(np.sin(2 * np.pi * np.cumsum(f) / SR)) * np.sin(np.pi * tk / d) ** 2
		dsp.place(creak, bp(c, 200, 2500) * 0.18, rng.uniform(0.5, D - 1.5))
	x = g + sub + creak
	# the end: a lock opening, one huge clunk
	tb = tt(1.6)
	clunk = np.sin(2 * np.pi * (55 + 120 * np.exp(-tb * 30)) * tb) * np.exp(-tb * 4) * 1.4 + lp(white(1.6), 500) * np.exp(-tb * 9) * 0.8
	dsp.place(x, clunk, D - 1.8)
	write("keyscient_rise.wav", x, peak=0.95, verb="space", wet=0.35)


def turn():
	D = 2.8
	t = tt(D)
	x = metal_groan(D, 110, 60, 4) * 0.7
	for k in range(14):
		at = 0.1 + k * 0.15 * (1 - k * 0.025)
		c = hp(white(0.03), 900) * env_exp(secs(0.03), 70) * 0.6
		dsp.place(x, c, at)
	tb = tt(1.0)
	clack = lp(white(1.0), 1500) * np.exp(-tb * 10) * 1.3 + np.sin(2 * np.pi * 70 * tb) * np.exp(-tb * 6)
	dsp.place(x, clack, 2.15)
	write("keyscient_turn.wav", x, peak=0.95, verb="space", wet=0.3)


def scream():
	D = 3.6
	t = tt(D)
	out = np.zeros(len(t))
	for k, (f0, v) in enumerate([(160, "a"), (190, "o"), (230, "e"), (120, "a")]):
		f = f0 * (1 + 0.3 * np.sin(2 * np.pi * 0.6 * t + k)) * np.geomspace(1.4, 0.35, len(t))
		src = dsp.glottal(f, jitter=0.08, breath=0.4)
		vv = dsp.vowel(src, v)
		out += vv / (np.max(np.abs(vv)) + 1e-9)
	out *= 1.0 + 0.8 * np.sin(2 * np.pi * 47 * t)             # ring
	out = np.tanh(out * 3.0)
	out = np.round(out * 12) / 12                              # torn, digital
	out *= np.clip(t / 0.05, 0, 1) * np.clip((D - t) / 0.8, 0, 1)
	st = bp(white(D), 800, 7000) * 0.25 * np.clip((t - 2.4) / 0.5, 0, 1)
	write("keyscient_scream.wav", out + st, peak=0.95, verb="space", wet=0.3)


def see():
	D = 1.2
	t = tt(D)
	x = np.sin(2 * np.pi * 1000 * t) * (t < 0.12) * 0.5
	x += np.sin(2 * np.pi * 1000 * t) * ((t > 0.22) & (t < 0.34)) * 0.5
	x += np.sin(2 * np.pi * 61 * t) * np.sin(2 * np.pi * 4200 * t) * np.exp(-((t - 0.7) / 0.25) ** 2) * 0.3
	x = lp(x, 5000)
	write("keyscient_see.wav", x, peak=0.7)


def hum():
	D = 20.0
	t = tt(D)
	wow = 1 + 0.006 * np.sin(2 * np.pi * (1.0 / D) * 3 * t) + 0.002 * np.sin(2 * np.pi * (1.0 / D) * 37 * t)
	x = np.zeros(len(t))
	for f, g in [(41.2, 0.5), (41.9, 0.4), (82.4, 0.18), (61.7, 0.12)]:
		x += np.sin(2 * np.pi * np.cumsum(np.full(len(t), f) * wow) / SR) * g
	# almost-voices, far under the hiss
	for k in range(8):
		d = rng.uniform(0.6, 1.6)
		tk = tt(d)
		f0 = rng.uniform(90, 140)
		src = dsp.glottal(np.full(len(tk), f0), jitter=0.05, breath=0.5)
		vv = dsp.vowel(src, rng.choice(["a", "o", "u"]))
		vv = bp(vv / (np.max(np.abs(vv)) + 1e-9), 300, 2400) * np.sin(np.pi * tk / d) * 0.08
		dsp.place(x, vv, rng.uniform(0.5, D - 2.0))
	x += bp(white(D), 2000, 9000) * 0.02
	# dropouts (the tape is worn)
	for k in range(5):
		a0 = rng.uniform(1, D - 1)
		x[secs(a0):secs(a0 + rng.uniform(0.05, 0.2))] *= 0.1
	st = np.vstack([x, np.roll(x, secs(0.013))])
	k = secs(1.5)
	ramp = np.linspace(0, 1, k)
	st[:, :k] = st[:, :k] * ramp + st[:, -k:] * (1 - ramp)
	st = st[:, :-k]
	write("amb_keyscient.wav", st, peak=0.7, loop=True)


def teeth():
	D = 1.6
	t = tt(D)
	whoosh = bp(white(D), 300, 3000) * np.clip(t / 0.6, 0, 1) ** 2 * (t < 0.62) * 0.6
	tb = tt(1.0)
	hit = np.sin(2 * np.pi * (60 + 160 * np.exp(-tb * 25)) * tb) * np.exp(-tb * 5) * 1.3 + hp(white(1.0), 1500) * np.exp(-tb * 30) * 0.6
	x = whoosh
	dsp.place(x, hit, 0.62)
	write("teeth_fall.wav", x, peak=0.95, verb="far", wet=0.2)


if __name__ == "__main__":
	face()
	rust()
	eas_card()
	rifle()
	eas()
	static_burst()
	rise()
	turn()
	scream()
	see()
	hum()
	teeth()
