"""Tung's jumpscare, from a recorded scream (the source file is not part of the repo).

The scream becomes a choir: the scream itself a little heavier, a demon a fifth down, a monster an
octave down torn by a fast growl (the roughness that makes a scream frightening), and a shriek
on top that flies left and right. Under it: the log hitting you (a wooden crack and a sub drop),
his "sahur" pitched into the floor, and bowed metal screeching in a dissonant cluster. Then the
tape fails: it stutters, drops out for a blink and comes back louder, and at the end it machine-
guns and cuts. Everything blown past the speakers, a brick wall, full scale. No fade at the end.

  sounds/scare_tung.wav

usage: python3 tools/tung_scare.py SOURCE.(mp3|wav)
"""
import os
import subprocess
import sys
import tempfile
import wave

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import dsp  # noqa: E402
from dsp import SR, bp, crush, hp, kick, lp, osc, sat, secs, white  # noqa: E402

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
D = 2.75                      # the scare lasts 2.6 s in game (world.gd), then black and silence


def load(path):
    if not path.endswith(".wav"):
        tmp = tempfile.NamedTemporaryFile(suffix=".wav", delete=False).name
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", path, "-ac", "2", "-ar", str(SR), tmp], check=True)
        path = tmp
    w = wave.open(path)
    x = np.frombuffer(w.readframes(w.getnframes()), "<i2").astype(float).reshape(-1, w.getnchannels()) / 32768
    if x.shape[1] == 1:
        x = np.hstack([x, x])
    return x.T.copy()


def trim(x):
    """From the first sound to the end of the scream (the silence after it goes)."""
    env = lp(np.abs(x).max(axis=0), 30)
    loud = np.where(env > 10 ** (-30 / 20) * env.max())[0]
    return x[:, max(0, loud[0] - secs(0.004)):loud[-1]]


def pitch(x, semis):
    """Varispeed: down is slower and heavier."""
    r = 2 ** (semis / 12.0)
    n = int(x.shape[-1] / r)
    src = np.arange(n) * r
    return np.vstack([np.interp(src, np.arange(x.shape[-1]), c) for c in np.atleast_2d(x)])


def fit(x, n, at=0):
    out = np.zeros((2, n))
    x = np.atleast_2d(x)
    if x.shape[0] == 1:
        x = np.vstack([x, x])
    m = min(x.shape[1], n - at)
    if m > 0:
        out[:, at:at + m] = x[:, :m]
    return out


def stutter(x, at, slice_s, times):
    """The tape catches: one slice repeated, everything after it pushed later."""
    a, b = secs(at), secs(at) + secs(slice_s)
    rep = np.tile(x[:, a:b], times)
    y = np.concatenate([x[:, :a], rep, x[:, a:]], axis=1)
    return y[:, :x.shape[1]]


def dropout(x, at, dur):
    a, b = secs(at), secs(at + dur)
    x[:, a:b] *= 0.03
    return x


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(1)
    dsp.rng = np.random.default_rng(666)
    n = secs(D)
    t = np.arange(n) / SR
    sc = trim(load(sys.argv[1]))
    sc = sc / (np.abs(sc).max() + 1e-9)
    # ---- the choir of screams
    a = fit(pitch(sc, -2), n)                                       # the scream, heavier
    b = fit(pitch(sc, -7), n, secs(0.018))                          # a demon a fifth down
    c = fit(pitch(sc, -13), n, secs(0.03))                          # a monster an octave down
    rough = 1.0 + 0.95 * np.sin(2 * np.pi * 63 * t + 2.0 * np.sin(2 * np.pi * 5.3 * t))
    c = lp(c, 2400) * rough
    d = fit(pitch(sc, 5), n, secs(0.05))                            # a shriek on top
    d = hp(d, 1800)
    swing = np.sin(2 * np.pi * 7.0 * t)                             # flying left and right
    d = np.vstack([d[0] * (0.55 + 0.45 * swing), d[1] * (0.55 - 0.45 * swing)])
    # the scream ends near 2.1 s: a second, deeper wave of it carries on to the cut
    e = fit(pitch(sc[:, secs(0.25):], -4), n, secs(1.45))
    choir = a * 1.0 + b * 0.75 + c * 0.6 + d * 0.4 + e * 0.7
    # ---- the log hitting you
    hit = np.zeros(n)
    k = kick(f_hi=180, f_lo=28, dur=1.4, click=1.6)
    hit[:len(k)] += k * 2.0
    for f, at, g in [(105, 0.0, 1.0), (152, 0.011, 0.7), (78, 0.024, 0.8)]:
        tt = np.arange(secs(0.9)) / SR
        w = sum(amp * np.sin(2 * np.pi * f * m * tt) * np.exp(-tt * dk) for m, dk, amp in
                [(1.0, 7, 1.0), (2.32, 15, 0.6), (4.25, 24, 0.4), (6.63, 36, 0.25)])
        w += hp(white(0.9), 2500) * np.exp(-tt * 260) * 1.2
        s0 = secs(at)
        hit[s0:s0 + len(w)] += w[:n - s0] * g
    burst = hp(white(D), 700) * np.exp(-t * 9.0) * 1.2
    # ---- "sahur", pitched into the floor
    sv = load(os.path.join(ROOT, "sounds", "sahur_low.wav"))
    sv = pitch(sv, -6)
    sv = sat(sv / (np.abs(sv).max() + 1e-9) * 2.5, 3.0)
    sahur = fit(sv, n, secs(0.55))
    # ---- bowed metal: a dissonant cluster that rises and screams
    m = np.zeros(n)
    for f0, g in [(2350, 1.0), (2489, 0.8), (3322, 0.6), (1661, 0.5)]:
        f = f0 * (1 + 0.012 * np.sin(2 * np.pi * (11 + f0 % 7) * t)) * (1 + 0.06 * t / D)
        m += g * osc(f, kind="saw")
    m = bp(m, 1400, 6000) * np.clip((t - 0.15) / 1.4, 0, 1) ** 1.5 * 0.16
    mix = choir + np.vstack([hit, hit]) * 1.1 + np.vstack([burst, burst]) * 0.5 + sahur * 0.45 + np.vstack([m, np.roll(m, 40)])
    # ---- the tape fails
    mix = mix / (np.abs(mix).max() + 1e-9)
    mix = stutter(mix, 0.92, 0.055, 4)
    mix = dropout(mix, 1.52, 0.045)
    mix = stutter(mix, 1.6, 0.03, 3)
    mix = stutter(mix, 2.32, 0.028, 9)                              # machine-gun into the cut
    # ---- blown past the speakers
    mix = sat(mix * 3.6, 5.0)
    mix = 0.78 * mix + 0.22 * np.vstack([crush(ch, bits=6, down=2)[:mix.shape[1]] for ch in mix])
    mix = np.clip(mix * 1.5, -1.0, 1.0)
    mix *= np.minimum(1.0, t / 0.002)
    mix = mix / (np.abs(mix).max() + 1e-9) * 0.999
    out = os.path.join(ROOT, "sounds", "scare_tung.wav")
    dsp.write(out, mix, peak=0.999)
    rms = 20 * np.log10(np.sqrt(np.mean(mix ** 2)))
    print("scare_tung.wav  %.2f s  rms %.1f dBFS  peak 0 dBFS" % (n / SR, rms))


if __name__ == "__main__":
    main()
