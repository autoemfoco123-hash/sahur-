"""The analog-horror keys: their jumpscare (from a recorded scream) and the sounds of the dummy.

  sounds/scare_keys.wav     the jumpscare: the scream as a choir (a shriek on top, a demon under,
                            one voice backwards), the jaw clacking shut on you over and over,
                            an avalanche of keys, a lock slamming, metal screaming; the tape
                            stutters, drops out, machine-guns into the cut. Blown out. 2.45 s.
  sounds/key_freeze_0..2    the instant it is seen and goes still: a lock's tumblers clacking
                            shut, and the ring of small keys still jingling
  sounds/key_jaw_0..1       the dummy's jaw snapping shut (hollow wood, teeth on teeth)

usage: python3 tools/keys_scare.py SCREAM_SOURCE.(mp3|wav)
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import dsp  # noqa: E402
from dsp import SR, bp, crush, hp, lp, osc, sat, secs, white  # noqa: E402
from tung_scare import dropout, fit, load, pitch, stutter, trim  # noqa: E402

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "sounds")
D = 2.45                      # world.gd holds the keys' scare 2.3 s, then black and silence
rng = np.random.default_rng(2024)


def clink(f0, d=0.4, bright=1.0):
    """Metal on metal: inharmonic partials, a tick."""
    t = np.arange(secs(d)) / SR
    x = np.zeros(len(t))
    for ratio, amp, dec in [(1.0, 1.0, 9), (1.47, 0.7, 12), (2.09, 0.55, 15), (2.76, 0.4, 19), (3.52, 0.28, 24), (4.61, 0.2, 30)]:
        x += amp * np.sin(2 * np.pi * f0 * ratio * rng.uniform(0.985, 1.015) * t + rng.uniform(0, 6)) * np.exp(-t * dec * rng.uniform(0.8, 1.2))
    tick = hp(white(0.01), 3000) * np.exp(-np.arange(secs(0.01)) / SR * 500) * 0.6 * bright
    x[:len(tick)] += tick
    return x


def jingle(n, span, f_lo=1800, f_hi=5000, d=0.5):
    x = np.zeros(secs(d + span))
    for _ in range(n):
        c = clink(rng.uniform(f_lo, f_hi), d * rng.uniform(0.4, 1.0), 0.6) * rng.uniform(0.2, 0.7)
        i = secs(rng.uniform(0, span))
        x[i:i + len(c)] += c[:len(x) - i]
    return x


def clack(d=0.18, f=420.0):
    """A wooden dummy's jaw snapping shut: a hollow knock, and teeth hitting teeth."""
    t = np.arange(secs(d)) / SR
    knock = sum(a * np.sin(2 * np.pi * f * m * t + rng.uniform(0, 6)) * np.exp(-t * k) for m, k, a in [(1.0, 38, 1.0), (2.3, 60, 0.5), (3.9, 90, 0.3)])
    knock += lp(white(d), 900) * np.exp(-t * 70) * 0.8
    teeth = hp(white(d), 2500) * np.exp(-t * 260) * 0.9
    teeth[secs(0.006):] += hp(white(d), 3000)[:len(t) - secs(0.006)] * np.exp(-t[:len(t) - secs(0.006)] * 300) * 0.6
    return knock + teeth


def tumbler():
    """A lock turning: a heavy chunk, then the pins clicking home."""
    d = 0.45
    t = np.arange(secs(d)) / SR
    chunk = clink(rng.uniform(380, 520), d, 1.4) * 0.9 + lp(white(d), 700) * np.exp(-t * 55) * 0.7
    x = chunk.copy()
    at = 0.05
    for _ in range(rng.integers(2, 4)):
        c = clink(rng.uniform(2600, 4200), 0.12, 1.0) * rng.uniform(0.35, 0.6)
        i = secs(at)
        x[i:i + len(c)] += c[:len(x) - i]
        at += rng.uniform(0.025, 0.05)
    return x


def freeze_sounds():
    for v in range(3):
        d = 1.3
        x = np.zeros(secs(d))
        tb = tumbler()
        x[:len(tb)] += tb
        # the ring of small keys, still swinging: a jingle that thins out
        for k in range(5):
            j = jingle(3, 0.05, 3000, 6500, 0.35) * (0.5 * 0.65 ** k)
            i = secs(0.08 + k * rng.uniform(0.15, 0.22))
            x[i:i + len(j)] += j[:len(x) - i]
        y = dsp.verb(x, "small", wet=0.3, dry=1.0)[:, :len(x)]
        dsp.write(os.path.join(OUT, "key_freeze_%d.wav" % v), y, peak=0.8)
    print("key_freeze_0..2.wav")


def jaw_sounds():
    for v in range(2):
        x = clack(0.22, rng.uniform(360, 480))
        x2 = clack(0.18, rng.uniform(380, 500)) * 0.6
        i = secs(rng.uniform(0.06, 0.09))
        x = np.concatenate([x, np.zeros(secs(0.1))])
        x[i:i + len(x2)] += x2[:len(x) - i]
        y = dsp.verb(x, "small", wet=0.2, dry=1.0)[:, :len(x)]
        dsp.write(os.path.join(OUT, "key_jaw_%d.wav" % v), y, peak=0.8)
    print("key_jaw_0..1.wav")


def scare(src):
    n = secs(D)
    t = np.arange(n) / SR
    sc = trim(load(src))
    sc = sc / (np.abs(sc).max() + 1e-9)
    # ---- the choir: a shriek on top, the scream, a demon under it, one voice backwards
    a = fit(pitch(sc, 4), n)
    a = hp(a, 900)
    swing = np.sin(2 * np.pi * 9.0 * t)
    a = np.vstack([a[0] * (0.55 + 0.45 * swing), a[1] * (0.55 - 0.45 * swing)])
    b = fit(pitch(sc, -1), n, secs(0.012))
    c = fit(pitch(sc, -9), n, secs(0.028))
    rough = 1.0 + 0.9 * np.sin(2 * np.pi * 71 * t + 1.6 * np.sin(2 * np.pi * 4.1 * t))
    c = lp(c, 2600) * rough
    r = fit(pitch(sc[:, ::-1], -5), n, secs(0.2))
    e = fit(pitch(sc[:, secs(0.3):], -3), n, secs(1.4))        # a second wave carries to the cut
    choir = a * 0.55 + b * 1.0 + c * 0.7 + r * 0.35 + e * 0.6
    # metal: the scream ring-modulated into the keys' own voice
    ring = np.vstack([ch * np.sin(2 * np.pi * 1210 * t) for ch in fit(pitch(sc, -2), n)]) * 0.35
    # ---- the jaw: it clacks shut on you, faster and faster
    jaw = np.zeros(n)
    at = 0.0
    gap = 0.16
    while at < D - 0.1:
        k = clack(0.2, rng.uniform(330, 470)) * rng.uniform(0.8, 1.2)
        i = secs(at)
        jaw[i:i + len(k)] += k[:n - i]
        at += gap
        gap = max(0.045, gap * 0.9)
    # ---- the avalanche of keys, a lock slamming, metal screaming
    keys = jingle(60, 0.9, 1500, 7000, 0.8) * 1.2
    keys2 = jingle(40, 0.7, 2000, 7500, 0.7) * 0.9
    slam = clink(310.0, 1.6, 2.0) * 2.2
    kk0 = dsp.kick(f_hi=160, f_lo=30, dur=1.2, click=1.6) * 2.0
    slam[:len(kk0)] += kk0[:len(slam)]
    hits = np.zeros(n)
    hits[:len(slam)] += slam[:n]
    for kk, at in [(keys, 0.0), (keys2, 1.0)]:
        i = secs(at)
        hits[i:i + len(kk)] += kk[:n - i]
    m = np.zeros(n)
    for f0, g in [(2960, 1.0), (3140, 0.8), (4180, 0.55), (1980, 0.45)]:
        f = f0 * (1 + 0.015 * np.sin(2 * np.pi * (9 + f0 % 5) * t)) * (1 + 0.08 * t / D)
        m += g * osc(f, kind="saw")
    m = bp(m, 1500, 6500) * np.clip((t - 0.1) / 1.2, 0, 1) ** 1.4 * 0.15
    mix = choir + ring + np.vstack([jaw, jaw]) * 1.1 + np.vstack([hits, np.roll(hits, 60)]) * 0.9 + np.vstack([m, np.roll(m, 35)])
    # ---- the tape fails
    mix = mix / (np.abs(mix).max() + 1e-9)
    mix = stutter(mix, 0.71, 0.045, 5)
    mix = dropout(mix, 1.3, 0.05)
    mix = stutter(mix, 1.42, 0.03, 4)
    mix = stutter(mix, 2.08, 0.025, 11)
    # ---- blown past the speakers
    mix = sat(mix * 3.4, 5.0)
    mix = 0.8 * mix + 0.2 * np.vstack([crush(ch, bits=6, down=2)[:mix.shape[1]] for ch in mix])
    mix = np.clip(mix * 1.5, -1.0, 1.0)
    mix *= np.minimum(1.0, t / 0.002)
    mix = mix / (np.abs(mix).max() + 1e-9) * 0.999
    dsp.write(os.path.join(OUT, "scare_keys.wav"), mix, peak=0.999)
    print("scare_keys.wav  %.2f s  rms %.1f dBFS" % (n / SR, 20 * np.log10(np.sqrt(np.mean(mix ** 2)))))


if __name__ == "__main__":
    freeze_sounds()
    jaw_sounds()
    if len(sys.argv) > 1:
        scare(sys.argv[1])
