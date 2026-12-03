"""Tung, the analog-horror cut: the sounds of the rush, the tape and the new jumpscare.

  sounds/chase_stampede.wav  loop: hundreds of wooden steps a second, a herd of him running
  sounds/tung_rush.wav       he starts running: a torn, sped-up "SAHUR" shriek
  sounds/tung_skip.wav       a cut in the tape (he is somewhere else now)
  sounds/scare_tung.wav      his jumpscare: louder, longer, a broadcast tearing apart

usage: python3 tools/tung_sounds.py
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import dsp  # noqa: E402
from dsp import (SR, bp, crush, env_exp, formants, glottal, hp, kick, loopify, lp, osc, sat, secs,  # noqa: E402
                 tt, verb, vowel, white)

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "sounds")


def smooth(a, b, t):
    x = np.clip((t - a) / (b - a), 0.0, 1.0)
    return x * x * (3 - 2 * x)


def wood(f0, dur, bright=1.0, hollow=0.6, decay=1.0):
    """A dry hit on a log (modal: a few inharmonic ringing modes and a click)."""
    t = tt(dur)
    r = dsp.rng
    modes = [(1.0, 9, 1.0), (2.32, 18, 0.55), (4.25, 28, 0.35), (6.63, 40, 0.2)]
    y = sum(a * np.sin(2 * np.pi * f0 * m * t + r.uniform(0, 6)) * np.exp(-t * d * decay) for m, d, a in modes)
    y += hollow * np.sin(2 * np.pi * f0 * 0.5 * t) * np.exp(-t * 7 * decay)
    y += hp(white(dur), 2500) * np.exp(-t * 400) * 0.9 * bright
    return y


def place_st(buf, x, at, gain, p):
    """Mix mono x into stereo buf at sample `at`, panned p in -1..1."""
    n = min(len(x), buf.shape[1] - at)
    if n <= 0 or at < 0:
        return
    a = (p + 1) * np.pi / 4
    buf[0, at:at + n] += x[:n] * gain * np.cos(a)
    buf[1, at:at + n] += x[:n] * gain * np.sin(a)


# ------------------------------------------------------------------ the stampede
def stampede():
    """Far too many feet: ~260 small knocks a second over ~22 heavy ones, galloping, in stereo."""
    dsp.rng = np.random.default_rng(67)
    r = dsp.rng
    L = 4.0
    n = secs(L + 0.8)
    buf = np.zeros((2, n))
    # the patter: hundreds of little wooden feet on carpet and boards
    rate = 260.0
    t = 0.0
    smalls = [wood(f, 0.09, 1.2, 0.2, 2.2) for f in np.linspace(320, 980, 24)]
    while t < L + 0.6:
        t += r.exponential(1.0 / rate)
        # the gallop: the patter swells four times a second
        g = 0.45 + 0.55 * (0.5 + 0.5 * np.sin(2 * np.pi * 4.0 * t)) ** 2
        place_st(buf, smalls[r.integers(len(smalls))], secs(t), r.uniform(0.15, 0.45) * g, r.uniform(-0.9, 0.9))
    # the heavy ones: his own two legs, too many times a second, and the herd behind them
    t = 0.0
    heavies = [wood(f, 0.32, 0.8, 1.2, 1.0) + kick(f_hi=140, f_lo=50, dur=0.32, click=0.4) * 0.8
               for f in np.linspace(95, 170, 10)]
    while t < L + 0.6:
        t += 1.0 / 22.0 + r.uniform(-0.012, 0.012)
        place_st(buf, heavies[r.integers(len(heavies))], secs(t), r.uniform(0.6, 1.0), r.uniform(-0.35, 0.35))
    # dragging: the bat on the floor, a scrape under it all
    tl = tt(L + 0.8)
    scrape = bp(white(L + 0.8), 900, 4200) * (0.35 + 0.25 * np.sin(2 * np.pi * 0.7 * tl)) * 0.12
    buf += np.vstack([scrape, np.roll(scrape, 300)])
    # a low rumble of the floor itself
    buf += lp(white(L + 0.8), 120)[None, :] * 0.25
    buf = np.vstack([verb(buf[0], "wood_hall", 0.22, out_stereo=False), verb(buf[1], "wood_hall", 0.22, out_stereo=False)])
    buf = sat(buf * 1.6, 1.8)
    return np.vstack([loopify(buf[0][:secs(L + 0.8)], 0.8), loopify(buf[1][:secs(L + 0.8)], 0.8)])


# ------------------------------------------------------------------ voices
def sahur(f0, dur, seed, bend=0.35):
    """'SAAH-HUUR' on a rough glottis, the pitch climbing as he runs."""
    dsp.rng = np.random.default_rng(seed)
    t = tt(dur)
    f = f0 * (1 + bend * smooth(0.0, dur, t)) * (1 + 0.06 * np.sin(2 * np.pi * 9 * t))
    src = glottal(f, jitter=0.07, breath=0.25) + 0.7 * glottal(f * 0.5, jitter=0.08, breath=0.0)
    y = np.zeros(len(t))
    segs = [("s", 0.0, 0.12), ("a", 0.1, 0.48), ("h", 0.46, 0.56), ("u", 0.54, 0.8), ("o", 0.78, 1.0)]
    for v, a, b in segs:
        m = lp(((t >= a * dur) & (t < b * dur)).astype(float), 25)
        if v == "s":
            y += hp(white(dur), 3500) * m * 0.8
        elif v == "h":
            y += bp(white(dur), 500, 2500) * m
        else:
            y += vowel(src, v) * m
    return y


def tape_wow(x, depth=0.02, rate=5.0):
    """Unsteady tape: the speed wobbles."""
    t = np.arange(len(x)) / SR
    sp = 1.0 + depth * np.sin(2 * np.pi * rate * t) + depth * 0.6 * lp(dsp.rng.standard_normal(len(x)), 8) * 6
    idx = np.clip(np.cumsum(sp), 0, len(x) - 1)
    return np.interp(idx, np.arange(len(x)), x)


def dropouts(x, n, seed, lo=0.015, hi=0.06):
    r = np.random.default_rng(seed)
    y = x.copy()
    for _ in range(n):
        a = r.integers(0, max(1, len(y) - secs(hi)))
        b = a + secs(r.uniform(lo, hi))
        y[a:b] = y[a:b] * 0.05 + hp(white((b - a) / SR), 1500)[:b - a] * 0.4
    return y


def rush():
    """He starts running: a knock, then a shrieking 'sahur' torn by the tape, and a scrape."""
    d = 1.7
    t = tt(d)
    v = sahur(260, d, 3, 0.6) * 1.0
    v += sahur(520, d, 4, 0.8) * 0.45
    sh = bp(osc(1700 * (1 + 0.5 * smooth(0.0, d, t)) + 300 * np.sin(2 * np.pi * 17 * t), kind="saw"), 1500, 7000)
    v += sh * 0.2 * smooth(0.05, 0.3, t)
    v = tape_wow(v, 0.03, 7.0)
    v = dropouts(v, 5, 9)
    hit = np.zeros(len(t))
    k = wood(120, 0.6, 1.3, 1.0) * 1.4 + kick(f_hi=170, f_lo=40, dur=0.6, click=1.0)[:secs(0.6)]
    hit[:len(k)] += k
    y = sat((v * 1.4 + hit) * 1.5, 3.0)
    y = 0.8 * y + 0.2 * crush(y, bits=6, down=3)
    y *= np.minimum(1.0, t / 0.003) * (1 - smooth(d - 0.25, d, t))
    return verb(y, "concrete", 0.25)[:, :secs(2.3)]


def skip():
    """A cut in the tape: a click, a burst of snow, a voice played backwards for a blink."""
    dsp.rng = np.random.default_rng(31)
    d = 0.42
    t = tt(d)
    snow = hp(white(d), 900) * (smooth(0.0, 0.01, t) - smooth(0.16, 0.3, t))
    hum = osc(60, d, "saw") * 0.25 * (1 - smooth(0.2, 0.4, t))
    v = sahur(180, 0.5, 7)[::-1][:len(t)] * 0.6 * (smooth(0.08, 0.12, t) - smooth(0.24, 0.32, t))
    v = np.interp(np.arange(len(t)) * 1.6, np.arange(len(v)), v, right=0.0)
    click = np.zeros(len(t))
    click[:secs(0.002)] = 1.0
    y = snow * 0.5 + hum + v + click
    y = crush(sat(y * 1.5, 2.0), bits=7, down=3)
    return np.vstack([y, np.roll(y, 90)])


# ------------------------------------------------------------------ the jumpscare
def scream(seed, dur):
    dsp.rng = np.random.default_rng(seed)
    t = tt(dur)
    f0 = 380 + 300 * (1 - np.exp(-t * 16)) + 160 * smooth(1.6, 2.4, t)
    f0 = f0 * (1 + 0.07 * np.sin(2 * np.pi * 8.1 * t) + 0.04 * lp(dsp.rng.standard_normal(len(t)), 6) * 9)
    m = smooth(0.1, 1.4, t)
    v1 = formants(glottal(f0, jitter=0.07, breath=0.1), [(900 - 260 * m, 6, 1.0), (1200 + 800 * m, 8, 0.8), (3000, 10, 0.5), (4300, 6, 0.25)])
    g = glottal(f0 * 0.5, jitter=0.1, breath=0.1)
    v2 = formants(g, [(700, 5, 1.0), (1100, 7, 0.6), (2500, 8, 0.3)]) * (1 + 0.9 * np.sin(2 * np.pi * 41 * t))
    v3 = glottal(f0 * 0.25, jitter=0.12, breath=0.2)          # a sub growl from the log itself
    v3 = lp(v3, 500) * 1.2
    sh = bp(osc(f0 * 4.1 + 300 * np.sin(2 * np.pi * 15 * t), kind="saw"), 1800, 8000) * (0.6 + 0.4 * np.sin(2 * np.pi * 23 * t))
    return v1 + v2 * 0.7 + v3 * 0.6 + sh * 0.3


def scare():
    """The broadcast is cut by his face: TUNG, a scream with 'sahur' in it, the tape shredding."""
    d = 2.9
    t = tt(d)
    out = []
    for ch, seed in enumerate((11, 29)):
        x = scream(seed, d)
        sa = sahur(300, 1.3, 40 + ch, 0.9)
        x[secs(0.05):secs(0.05) + len(sa)] += sa * 1.3
        x = tape_wow(x, 0.035, 6.0 + ch)
        x = dropouts(x, 7, 50 + ch, 0.01, 0.04)
        # the hit: three TUNGs on top of each other, a sub drop, a burst of snow
        hit = np.zeros(len(t))
        for k, (f, at) in enumerate([(110, 0.0), (150, 0.012), (82, 0.025)]):
            w = wood(f, 1.0, 1.4, 1.2, 0.6) * 1.2
            hit[secs(at):secs(at) + len(w)] += w[:len(hit) - secs(at)]
        kk = kick(f_hi=200, f_lo=30, dur=1.6, click=1.5)
        hit[:len(kk)] += kk * 2.2
        snow = hp(white(d), 700) * (env_exp(len(t), 5) * 0.9 + 0.12)
        x = x + hit * 1.1 + snow * 0.6
        # blown out: past the speakers, then a brick wall
        x = x / (np.max(np.abs(x)) + 1e-9)
        x = sat(x * 3.4, 5.0)
        x = 0.8 * x + 0.2 * crush(x, bits=6, down=2)
        x = np.clip(x * 1.5, -1.0, 1.0)
        x *= np.minimum(1.0, t / 0.002)
        out.append(x)
    st = np.vstack(out)
    return st / (np.max(np.abs(st)) + 1e-9) * 0.999


def main():
    os.makedirs(OUT, exist_ok=True)
    jobs = [
        ("chase_stampede.wav", stampede, True, 0.85),
        ("tung_rush.wav", rush, False, 0.97),
        ("tung_skip.wav", skip, False, 0.8),
        ("scare_tung.wav", scare, False, 0.999),
    ]
    for name, fn, loop, peak in jobs:
        x = fn()
        dsp.write(os.path.join(OUT, name), x, loop=loop, peak=peak)
        x = np.atleast_2d(x)
        print("%-20s %.2f s  rms %.1f dBFS" % (name, x.shape[1] / SR, 20 * np.log10(np.sqrt(np.mean(x ** 2)) * peak / np.max(np.abs(x)))))


if __name__ == "__main__":
    main()
