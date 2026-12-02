"""Sector 4 cutscene assets (Jupiter). All generated here.

  textures/crew_photo.png    the polaroid mateo kept in his sample case: the five of them in
                             their suits (helmets on, gold visors) in front of the rocket, 2011
  textures/mateo_notes.png   his notebook page: the planets, a key drawn by each one, jupiter
                             circled "1", earth "2 · next"
  sounds/mateo_theme.wav     the scene where mateo is taken: a slow piano in a minor key over a
                             soft pad; it drops to one held note in the dark, then comes back
  sounds/jupiter_arrival.wav the arrival: a deep swell, a choir that is almost there, a far
                             thunderclap, and it opens up into the clouds

usage: python3 tools/jupiter_scenes.py
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import dsp  # noqa: E402
from dsp import SR, bp, env_exp, hp, lp, secs, tt, white  # noqa: E402

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
TEX = os.path.join(ROOT, "textures")
SND = os.path.join(ROOT, "sounds")
HAND = os.path.join(ROOT, "fonts", "NothingYouCouldDo.ttf")
rng = np.random.default_rng(2011)


# ------------------------------------------------------------------ the photo
def astronaut(d, x, y, s, stripe):
	"""A small figure in a white suit, seen from the front: helmet, gold visor, no face."""
	white_ = (236, 234, 226)
	shade = (200, 198, 190)
	# legs, body, arms
	d.rounded_rectangle([x - 9 * s, y + 18 * s, x - 2 * s, y + 46 * s], 3 * s, fill=shade)
	d.rounded_rectangle([x + 2 * s, y + 18 * s, x + 9 * s, y + 46 * s], 3 * s, fill=shade)
	d.rounded_rectangle([x - 12 * s, y - 4 * s, x + 12 * s, y + 24 * s], 5 * s, fill=white_)
	d.rounded_rectangle([x - 17 * s, y - 2 * s, x - 11 * s, y + 20 * s], 3 * s, fill=shade)
	d.rounded_rectangle([x + 11 * s, y - 2 * s, x + 17 * s, y + 20 * s], 3 * s, fill=shade)
	d.rectangle([x - 12 * s, y + 4 * s, x + 12 * s, y + 7 * s], fill=stripe)
	# helmet and visor
	d.ellipse([x - 10 * s, y - 24 * s, x + 10 * s, y - 3 * s], fill=white_)
	d.ellipse([x - 7 * s, y - 20 * s, x + 7 * s, y - 8 * s], fill=(196, 150, 52))
	d.ellipse([x - 4 * s, y - 18 * s, x - 1 * s, y - 15 * s], fill=(250, 226, 160))


def photo():
	W, H = 256, 300
	img = Image.new("RGB", (W, H), (240, 236, 226))
	pic = Image.new("RGB", (224, 216))
	pd = ImageDraw.Draw(pic)
	# a late-afternoon sky, the pad, the rocket
	for yy in range(216):
		k = yy / 216
		pd.line([(0, yy), (224, yy)], fill=(int(120 + 110 * k), int(150 + 70 * k), int(190 - 20 * k)))
	pd.rectangle([0, 160, 224, 216], fill=(120, 116, 108))
	pd.rectangle([184, 20, 206, 160], fill=(232, 230, 224))
	pd.polygon([(184, 20), (195, -6), (206, 20)], fill=(232, 230, 224))
	pd.rectangle([184, 70, 206, 78], fill=(214, 110, 40))
	pd.rectangle([212, 30, 218, 160], fill=(150, 60, 40))
	for yy in range(36, 160, 14):
		pd.line([(206, yy), (212, yy + 6)], fill=(150, 60, 40), width=2)
	# the five of them, arm in arm; their colours on the chest
	stripes = [(250, 200, 64), (90, 200, 250), (140, 250, 128), (250, 115, 100), (216, 150, 250)]
	order = [1, 0, 2, 4, 3]       # caseoh in the middle
	for slot, who in enumerate(order):
		x = [26, 58, 90, 122, 154][slot]
		astronaut(pd, x, 128 + (slot % 2) * 2, 1.0, stripes[who])
	# old film: faded, warm, soft, grain, a light leak
	a = np.asarray(pic).astype(float) / 255.0
	a = a * 0.82 + 0.12
	a[..., 0] *= 1.06
	a[..., 2] *= 0.88
	yy, xx = np.mgrid[0:216, 0:224]
	leak = np.exp(-(((xx - 220) / 70.0) ** 2 + ((yy - 10) / 90.0) ** 2))
	a += leak[..., None] * np.array([0.25, 0.12, 0.0])
	a += rng.normal(0, 0.035, a.shape)
	vig = 1.0 - 0.35 * (((xx - 112) / 112.0) ** 2 + ((yy - 108) / 108.0) ** 2)
	a *= vig[..., None]
	pic = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.7))
	img.paste(pic, (16, 16))
	d = ImageDraw.Draw(img)
	f = ImageFont.truetype(HAND, 25)
	d.text((22, 240), "all five of us. 2011", font=f, fill=(40, 44, 70))
	# the paper yellowed at the edges
	a = np.asarray(img).astype(float) / 255.0
	yy, xx = np.mgrid[0:H, 0:W]
	edge = np.minimum(np.minimum(xx, W - 1 - xx), np.minimum(yy, H - 1 - yy)) / 18.0
	a *= (0.9 + 0.1 * np.clip(edge, 0, 1))[..., None]
	a[..., 2] *= 0.96
	Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).save(os.path.join(TEX, "crew_photo.png"))
	print("crew_photo.png")


# ------------------------------------------------------------------ the notes
def notes():
	W, H = 512, 340
	img = Image.new("RGB", (W, H), (236, 232, 214))
	d = ImageDraw.Draw(img)
	for yy in range(30, H, 22):
		d.line([(0, yy), (W, yy)], fill=(176, 196, 220), width=1)
	d.line([(46, 0), (46, H)], fill=(220, 120, 120), width=2)
	ink = (36, 40, 74)
	f = ImageFont.truetype(HAND, 26)
	fs = ImageFont.truetype(HAND, 20)
	d.text((60, 4), "the keys are a map", font=f, fill=ink)
	# the planets on a curve, a little key under each
	planets = [(90, 150, 14, "mercury"), (150, 120, 16, "venus"), (215, 175, 17, "earth"), (275, 120, 13, "mars"),
	           (360, 160, 34, "jupiter"), (450, 120, 26, "saturn")]
	for i in range(len(planets) - 1):
		a, b = planets[i], planets[i + 1]
		d.line([(a[0], a[1]), (b[0], b[1])], fill=ink, width=1)
	for x, y, r, name in planets:
		d.ellipse([x - r, y - r, x + r, y + r], outline=ink, width=2)
		d.text((x - len(name) * 4, y + r + 2), name, font=fs, fill=ink)
		# a key: a ring and a bit
		kx, ky = x + r * 0.2, y - r - 16
		d.ellipse([kx - 5, ky - 5, kx + 5, ky + 5], outline=ink, width=2)
		d.line([(kx + 5, ky), (kx + 18, ky)], fill=ink, width=2)
		d.line([(kx + 14, ky), (kx + 14, ky + 5)], fill=ink, width=2)
	# jupiter: circled, "1". earth: "2 · next", underlined twice
	d.ellipse([360 - 46, 160 - 46, 360 + 46, 160 + 46], outline=(170, 40, 40), width=3)
	d.text((402, 196), "1", font=f, fill=(170, 40, 40))
	d.text((180, 212), "2 · next", font=f, fill=(170, 40, 40))
	d.line([(180, 244), (268, 244)], fill=(170, 40, 40), width=2)
	d.line([(184, 249), (264, 249)], fill=(170, 40, 40), width=2)
	d.text((60, 262), "earth: under an office.", font=fs, fill=ink)
	d.text((60, 284), "a door that answers when you shout.", font=fs, fill=ink)
	d.text((360, 306), "tell kaseoh. -m", font=fs, fill=ink)
	a = np.asarray(img).astype(float) / 255.0
	a += rng.normal(0, 0.02, a.shape)
	Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.5)).save(os.path.join(TEX, "mateo_notes.png"))
	print("mateo_notes.png")


# ------------------------------------------------------------------ music helpers
def mf(m):
	return 440.0 * 2.0 ** ((m - 69) / 12.0)


def piano(m, dur, vel=0.6):
	"""A soft felt piano note: decaying partials (the high ones go first), a little hammer."""
	f0 = mf(m)
	d = dur + 2.5
	t = tt(d)
	x = np.zeros(len(t))
	for k in range(1, 9):
		fk = f0 * k * (1.0 + 0.0004 * k * k)
		if fk > 9000:
			break
		amp = (1.0 / k ** 1.4) * (1.0 if k == 1 else 0.7)
		dec = 0.55 + 0.4 * k + f0 / 900.0
		x += amp * np.sin(2 * np.pi * fk * t + rng.uniform(0, 6.28)) * np.exp(-t * dec)
	# damper: the note is let go after `dur`
	rel = np.ones(len(t))
	n = secs(dur)
	if n < len(t):
		rel[n:] = np.exp(-(t[n:] - dur) * 3.5)
	att = np.clip(t / 0.006, 0, 1)
	ham = bp(white(0.05), 800, 3000) * env_exp(secs(0.05), 60) * 0.05
	x = x * rel * att
	x[:len(ham)] += ham
	x = lp(x, 2600 + vel * 2400)
	return x * vel


def pad_chord(ms, dur, gain=0.05):
	"""Strings far away: detuned saws, closed filter, slow in and out."""
	t = tt(dur)
	x = np.zeros(len(t))
	for m in ms:
		for det in (-0.06, 0.0, 0.07):
			f = mf(m) * 2 ** (det / 12.0)
			ph = (f * t + rng.uniform()) % 1.0
			x += (2 * ph - 1)
	x = lp(lp(x, 700), 900)
	e = np.minimum(np.clip(t / 1.4, 0, 1), np.clip((dur - t) / 1.2, 0, 1)) ** 1.5
	return x * e * gain / len(ms)


def bass(m, dur, gain=0.22):
	t = tt(dur + 1.5)
	f = mf(m)
	x = np.sin(2 * np.pi * f * t) + 0.25 * np.sin(4 * np.pi * f * t)
	e = np.clip(t / 0.03, 0, 1) * np.exp(-t * 0.5)
	n = secs(dur)
	if n < len(t):
		e[n:] *= np.exp(-(t[n:] - dur) * 4.0)
	return x * e * gain


def mateo_theme():
	beat = 0.9375                     # 64 bpm
	bar = beat * 4
	L = 48.0
	out = np.zeros(secs(L))
	# the first part: eight bars, 0..30 s
	chords = [("Am", 45, [57, 60, 64]), ("F", 41, [53, 57, 60]), ("C", 48, [55, 60, 64]), ("G", 43, [55, 59, 62]),
	          ("Am", 45, [57, 60, 64]), ("F", 41, [53, 57, 60]), ("Dm", 50, [53, 57, 62]), ("E", 40, [52, 56, 59])]
	mel = [[(0, 76, 2), (2, 72, 1), (3, 71, 1)], [(0, 69, 3), (3, 72, 1)], [(0, 67, 2), (2, 76, 2)], [(0, 74, 3), (3, 71, 1)],
	       [(0, 72, 1), (1, 71, 1), (2, 69, 2)], [(0, 77, 2), (2, 76, 1), (3, 72, 1)], [(0, 74, 2), (2, 77, 1), (3, 76, 1)],
	       [(0, 76, 2), (2, 68, 2)]]
	t0 = 0.4
	for b, (name, root, tones) in enumerate(chords):
		at = t0 + b * bar
		dsp.place(out, pad_chord(tones, bar + 0.6), at)
		dsp.place(out, bass(root, bar * 0.95), at)
		for k, m in enumerate(tones):          # the left hand, broken chord
			dsp.place(out, piano(m, beat * 1.6, 0.22 + 0.04 * (k == 0)), at + beat * (k + 1) * 0.98)
		if b >= 1:                             # the tune comes in on the second bar
			for (o, m, du) in mel[b - 1] if b - 1 < len(mel) else []:
				dsp.place(out, piano(m, beat * du * 0.95, 0.5), at + o * beat + rng.uniform(-0.01, 0.02))
	# the dark: one low A, held, and a high fragile E that fades
	dark = t0 + 8 * bar               # 30.4
	dsp.place(out, bass(33, 4.6, 0.25), dark)
	dsp.place(out, pad_chord([57, 64], 5.0, 0.035), dark)
	dsp.place(out, piano(88, 3.0, 0.16), dark + 0.4)
	# the lights come back: F, C, E, Am, slower, almost nothing on top
	slow = 2.9
	at = 35.0
	for (root, tones, top) in [(41, [53, 57, 60], [(0, 69, 2.6)]), (48, [55, 60, 64], [(0, 67, 1.3), (1.4, 64, 1.4)]),
	                           (40, [52, 56, 59], [(0, 68, 1.3), (1.4, 71, 1.4)]), (45, [57, 60, 64], [(0, 69, 4.5)])]:
		dsp.place(out, pad_chord(tones, slow + 0.8, 0.05), at)
		dsp.place(out, bass(root, slow, 0.18), at)
		for (o, m, du) in top:
			dsp.place(out, piano(m, du, 0.42), at + o)
		at += slow
	dsp.place(out, piano(57, 4.0, 0.25), at - slow + 0.2)
	dsp.place(out, piano(64, 4.0, 0.2), at - slow + 0.5)
	x = out
	tail = np.clip((L - tt(L)) / 3.0, 0, 1)
	x = x * tail
	st = dsp.verb(x, "cathedral", wet=0.3, dry=1.0)[:, :len(x)]
	dsp.write(os.path.join(SND, "mateo_theme.wav"), st, peak=0.8)
	print("mateo_theme.wav")


def arrival():
	L = 16.5
	t = tt(L)
	out = np.zeros(len(t))
	swell = np.clip(t / 5.0, 0, 1) ** 1.6 * np.clip((L - t) / 3.5, 0, 1)
	# the deep drone: A1 + E2, a saw that opens up
	for f, g in [(55.0, 0.5), (82.4, 0.32), (110.0, 0.2)]:
		ph = (f * t) % 1.0
		saw = 2 * ph - 1
		out += dsp.tvf(saw, 180 + 1500 * swell ** 1.3, "lp", q=1.2) * g * swell
	# the choir that is almost there: "aah" on a D minor add9, then B flat, then F
	parts = [(0.0, [62, 65, 69, 76]), (5.0, [58, 62, 65, 74]), (8.8, [53, 60, 65, 69, 72])]
	for i, (at, ms) in enumerate(parts):
		end = parts[i + 1][0] + 0.8 if i + 1 < len(parts) else L
		d = end - at
		for m in ms:
			f0 = np.full(secs(d), mf(m - 12) if m > 70 else mf(m)) * (1 + 0.004 * np.sin(2 * np.pi * 5.2 * tt(d) + rng.uniform(0, 6)))
			v = dsp.vowel(dsp.glottal(f0, jitter=0.006, breath=0.25), "a")
			v = v / (np.max(np.abs(v)) + 1e-9)
			e = np.clip(tt(d) / 1.6, 0, 1) * np.clip((d - tt(d)) / 1.0, 0, 1)
			dsp.place(out, v * e * 0.07, at)
	# far thunder at the lightning (2.2 s), and a soft low hit at the reveal of the crew (8.8 s)
	tb = tt(4.0)
	boom = lp(dsp.brown(4.0), 110) * np.exp(-tb * 1.1) * 2.2
	dsp.place(out, boom, 2.2)
	th = tt(2.5)
	hit = np.sin(2 * np.pi * (48 + 40 * np.exp(-th * 8)) * th) * np.exp(-th * 2.2) * 0.45
	dsp.place(out, hit, 8.8)
	st = dsp.verb(out, "space", wet=0.35, dry=1.0)[:, :len(out)]
	dsp.write(os.path.join(SND, "jupiter_arrival.wav"), st, peak=0.85)
	print("jupiter_arrival.wav")


if __name__ == "__main__":
	photo()
	notes()
	mateo_theme()
	arrival()
