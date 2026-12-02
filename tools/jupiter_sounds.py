"""Sector 4 sounds (Jupiter). All synthesized.

  amb_jupiter.wav      loop: the wind in the upper clouds (a huge low roar, gusts), the platform
                       groaning under it, far storms
  teleport.wav         the mechanism sending you (or taking you back): a rising whine, a rush,
                       the thump of arriving
  blackbox_ping.wav    a crash recorder's locator ping (it plays from every black box left)
  radio_static.wav     static, and a voice that is almost there (a black box being read)
  jupiter_thunder.wav  lightning somewhere in the clouds: a crack, then a long rumble

usage: python3 tools/jupiter_sounds.py
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import dsp  # noqa: E402
from dsp import SR, bp, env_exp, hp, lp, secs, tt, white  # noqa: E402

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "sounds")
rng = np.random.default_rng(2011)


def write(name, x, peak=0.9, verb=None, wet=0.3, loop=False):
	if verb:
		x = dsp.verb(x, verb, wet=wet, dry=1.0)[:, :x.shape[-1]]
	dsp.write(os.path.join(OUT, name), x, peak=peak, loop=loop)
	print(name)


def ambience():
	D = 24.0
	n = secs(D)
	t = tt(D)
	# the roar: brown noise, slowly breathing
	roar = lp(dsp.brown(D), 180) * 3.0 * (0.75 + 0.25 * np.sin(2 * np.pi * t / D * 3))
	# gusts: band noise swelling and falling (whole number of cycles: it loops)
	g = np.zeros(n)
	for k, (f0, f1, cyc, ph) in enumerate([(300, 900, 4, 0.0), (500, 1600, 6, 1.3), (200, 600, 5, 2.1)]):
		env = np.clip(np.sin(2 * np.pi * t / D * cyc + ph), 0, 1) ** 2
		g += bp(white(D), f0, f1) * env * (0.35 - k * 0.07)
	# the platform groaning: low creaks
	creak = np.zeros(n)
	for k in range(7):
		d = rng.uniform(0.8, 1.6)
		tk = tt(d)
		f = rng.uniform(60, 110) * (1 + 0.3 * np.sin(2 * np.pi * rng.uniform(1, 3) * tk))
		s = np.sign(np.sin(2 * np.pi * np.cumsum(f) / SR)) * np.sin(np.pi * tk / d) ** 2
		dsp.place(creak, bp(s, 80, 900) * 0.12, rng.uniform(0.5, D - 2.0))
	# far storms: soft thunder rolls
	storm = np.zeros(n)
	for k in range(3):
		d = rng.uniform(3, 5)
		r = lp(dsp.brown(d), 120) * env_exp(secs(d), 1.2) * 2.0
		dsp.place(storm, r, rng.uniform(1.0, D - d - 0.5))
	x = roar + g + creak + storm
	st = np.vstack([x, np.roll(x, secs(0.021))])
	# seamless: cross-fade the end into the start
	k = secs(1.5)
	ramp = np.linspace(0, 1, k)
	st[:, :k] = st[:, :k] * ramp + st[:, -k:] * (1 - ramp)
	st = st[:, :-k]
	write("amb_jupiter.wav", st, peak=0.75, loop=True)


def teleport():
	D = 2.6
	t = tt(D)
	f = 120 + 1800 * (t / D) ** 2.2
	whine = np.sin(2 * np.pi * np.cumsum(f) / SR) * (t / D) ** 1.5 * 0.4
	rush = bp(white(D), 400, 5000) * np.exp(-((t - 1.9) / 0.35) ** 2)
	x = whine + rush
	tb = tt(0.6)
	thump = np.sin(2 * np.pi * (45 + 90 * np.exp(-tb * 18)) * tb) * np.exp(-tb * 7) * 0.9
	dsp.place(x, thump, 2.0)
	write("teleport.wav", x, peak=0.9, verb="far", wet=0.3)


def ping():
	D = 0.9
	t = tt(D)
	x = np.sin(2 * np.pi * 1760 * t) * env_exp(secs(D), 9) * 0.5 + np.sin(2 * np.pi * 2640 * t) * env_exp(secs(D), 14) * 0.2
	write("blackbox_ping.wav", x, peak=0.7, verb="far", wet=0.25)


def static():
	D = 2.4
	t = tt(D)
	s = bp(white(D), 800, 6000) * (0.6 + 0.4 * np.sign(np.sin(2 * np.pi * 7.3 * t)) * 0.3)
	# a voice that is almost there: formant-ish tones, chopped
	v = np.zeros(secs(D))
	for k in range(9):
		d = rng.uniform(0.12, 0.3)
		tk = tt(d)
		f0 = rng.uniform(110, 180)
		src = dsp.glottal(np.full(len(tk), f0), jitter=0.05, breath=0.3)
		vv = dsp.vowel(src, rng.choice(["a", "o", "i", "e"])) * np.sin(np.pi * tk / d)
		dsp.place(v, bp(vv / (np.max(np.abs(vv)) + 1e-9), 300, 3000) * 0.35, rng.uniform(0.2, D - 0.4))
	x = s * 0.5 + v
	x = np.round(x * 24) / 24
	write("radio_static.wav", x, peak=0.7)


def thunder():
	D = 6.0
	t = tt(D)
	crack = hp(white(0.25), 1500) * env_exp(secs(0.25), 25) * 0.8
	x = np.zeros(secs(D))
	dsp.place(x, crack, 0.0)
	roll = lp(dsp.brown(D), 160) * 3.0 * np.exp(-t * 0.6) * (0.7 + 0.3 * np.sin(2 * np.pi * 1.7 * t))
	x = x + roll
	write("jupiter_thunder.wav", x, peak=0.9, verb="far", wet=0.5)


if __name__ == "__main__":
	ambience()
	teleport()
	ping()
	static()
	thunder()
