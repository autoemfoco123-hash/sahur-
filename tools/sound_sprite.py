"""Builds the one audio file SKIN uploads (sounds/skin_sounds.ogg) and the offsets table
src/shared/SoundMap.luau. Every clip is placed one after another with a short silence between,
and the game plays each one with Sound.PlaybackRegion / LoopRegion.

Most clips are reused from the Sahur sound set (../rot3/sounds, all synthesized by us); the house
sounds (door, breaker) are synthesized here.

usage: python3 tools/sound_sprite.py [path/to/rot3/sounds]
"""
import os
import subprocess
import sys
import wave

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..")
SRC = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "..", "rot3", "sounds")
sys.path.insert(0, os.path.join(SRC, "..", "tools"))
import dsp  # noqa: E402
from dsp import SR, bp, env_exp, hp, lp, osc, reson, sat, tt, tvf, white  # noqa: E402

GAP = 0.25


def load(name, start=0.0, dur=None):
    w = wave.open(os.path.join(SRC, name + ".wav"))
    n = w.getnframes()
    ch = w.getnchannels()
    a = np.frombuffer(w.readframes(n), "<i2").astype(np.float64) / 32768.0
    a = a.reshape(-1, ch).mean(axis=1)
    i0 = int(start * SR)
    i1 = len(a) if dur is None else min(len(a), i0 + int(dur * SR))
    return a[i0:i1]


def fade(x, fi=0.004, fo=0.03):
    x = x.copy()
    a, b = int(fi * SR), int(fo * SR)
    if a:
        x[:a] *= np.linspace(0, 1, a)
    if b:
        x[-b:] *= np.linspace(1, 0, b)
    return x


def peak(x, p=0.9):
    m = np.max(np.abs(x)) or 1.0
    return x / m * p


def rms(x, r):
    return x / (np.sqrt(np.mean(x * x)) + 1e-9) * r


def creak(d=1.4, seed=3):
    """Old wooden door swinging open: stick-slip friction ringing the panel."""
    rng = np.random.default_rng(seed)
    t = tt(d)
    rate = 18 + 55 * np.abs(np.sin(np.pi * t / d * 1.3)) + 8 * np.sin(t * 9)
    ph = np.cumsum(rate) / SR
    pulses = np.zeros(len(t))
    idx = np.nonzero(np.diff(np.floor(ph)) > 0)[0]
    pulses[idx] = 0.6 + 0.4 * rng.random(len(idx))
    body = reson(pulses, 420, 18) * 1.0 + reson(pulses, 930, 22) * 0.7 + reson(pulses, 1750, 30) * 0.35
    body += reson(pulses, 2600, 40) * 0.15
    env = np.minimum(1, t / 0.08) * np.minimum(1, (d - t) / 0.25)
    latch = hp(white(0.05), 2000) * env_exp(int(0.05 * SR), 120)
    y = body * env
    y[: len(latch)] += latch * 0.8
    return sat(y * 2, 1.5)


def latch_thud(gain=1.0):
    t = tt(0.8)
    th = osc(70 * (1 + 0.6 * np.exp(-t * 30)), kind="sin") * env_exp(len(t), 9)
    knock = lp(white(0.8), 900) * env_exp(len(t), 40)
    click = hp(white(0.8), 3000) * env_exp(len(t), 200)
    return sat((th + knock * 0.8 + click * 0.5) * gain, 1.6)


def clunk():
    t = tt(0.5)
    m = osc(180 * (1 + np.exp(-t * 40)), kind="sin") * env_exp(len(t), 25)
    s = bp(white(0.5), 1500, 6000) * env_exp(len(t), 70)
    return sat(m + s * 0.7, 2.0)


def hum(d, f0, f1):
    t = tt(d)
    f = f0 + (f1 - f0) * (t / d)
    h = sum(osc(f * k, kind="sin") / k for k in (1, 2, 3, 5))
    return lp(h, 900) * 0.5


def power_down():
    d = 2.2
    t = tt(d)
    y = np.zeros(len(t))
    c = clunk()
    y[: len(c)] += c
    h = hum(d, 60, 8) * np.exp(-t * 1.4)
    return y + h * 0.7


def power_up():
    d = 1.8
    t = tt(d)
    y = np.zeros(len(t))
    c = clunk()
    y[: len(c)] += c
    h = hum(d, 20, 60) * np.minimum(1, t / 0.9) * np.exp(-np.maximum(0, t - 1.2) * 4)
    buzz = bp(white(d), 3000, 7000) * (np.random.default_rng(5).random(len(t)) > 0.995) * 3
    return y + h * 0.6 + lp(buzz, 8000) * 0.4


def knock_wrong():
    """Too many knocks, a beat too slow, then one too fast."""
    k = load("knock", 0.0, 0.32)
    times = [0.0, 0.55, 1.1, 1.65, 2.2, 2.75, 3.3, 3.42]
    y = np.zeros(int(4.0 * SR))
    for i, at in enumerate(times):
        a = int(at * SR)
        g = 0.75 + 0.25 * np.sin(i * 1.7)
        y[a : a + len(k)] += k[: len(y) - a] * g
    return y


# ------------------------------------------------------------------ being torn in half
# (each has its own random generator, so adding these never changes the clips above)


def drops(d, n, seed, lo=500, hi=1500):
    """Wet drops: tiny pitched blips that rise like a bubble closing."""
    rng = np.random.default_rng(seed)
    y = np.zeros(int(d * SR))
    for _ in range(n):
        L = int(rng.uniform(0.015, 0.05) * SR)
        at = int(rng.random() * max(1, len(y) - L))
        t = np.arange(L) / SR
        f = rng.uniform(lo, hi) * (1 + rng.uniform(0.8, 2.5) * t / t[-1])
        b = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * rng.uniform(60, 140)) * np.minimum(1, t / 0.002)
        y[at : at + L] += b * rng.uniform(0.3, 1.0)
    return y


def strain(d, seed):
    """Flesh stretching: a slow stick-slip groan that rises, wet underneath."""
    rng = np.random.default_rng(seed)
    t = np.arange(int(d * SR)) / SR
    rate = 14 + 70 * (t / d) ** 1.5
    ph = np.cumsum(rate) / SR
    pulses = np.zeros(len(t))
    idx = np.nonzero(np.diff(np.floor(ph)) > 0)[0]
    pulses[idx] = 0.5 + 0.5 * rng.random(len(idx))
    body = reson(pulses, 160, 6) + reson(pulses, 380, 9) * 0.8 + reson(pulses, 820, 12) * 0.4
    wob = np.abs(np.sin(2 * np.pi * 7 * t + 3 * np.sin(2 * np.pi * 2.3 * t)))
    wet = lp(rng.standard_normal(len(t)), 500) * (0.4 + 0.6 * wob)
    env = np.minimum(1, t / 0.12) * (0.4 + 0.6 * t / d)
    return (peak(body, 1.0) + peak(wet, 0.45)) * env


def rip(d, seed):
    """The tear itself: a dense crackle of fibres giving way."""
    rng = np.random.default_rng(seed)
    n = int(d * SR)
    t = np.arange(n) / SR
    env = np.minimum(1, t / 0.01) * np.exp(-t * 3.2)
    imp = (rng.random(n) < 0.09 * env) * rng.standard_normal(n)
    grains = np.convolve(imp, np.exp(-np.arange(int(0.004 * SR)) / SR * 900), mode="same")
    noise = rng.standard_normal(n)
    am = np.abs(lp(rng.standard_normal(n), 60))
    am = am / (np.max(am) + 1e-9)
    hiss = bp(noise, 900, 6500) * env * (0.35 + 0.65 * am)
    low = lp(noise, 380) * env
    return peak(bp(grains, 500, 7000), 1.0) + peak(hiss, 0.5) + peak(low, 0.45)


def snap(seed, f=(700, 1900, 3600)):
    """A bone giving: a sharp click with a short woody ring."""
    rng = np.random.default_rng(seed)
    n = int(0.14 * SR)
    x = rng.standard_normal(n) * env_exp(n, 70)
    y = reson(x, f[0], 5) * 0.8 + reson(x, f[1], 7) * 0.6 + reson(x, f[2], 9) * 0.35
    click = hp(rng.standard_normal(n), 2500) * env_exp(n, 450)
    return sat(peak(y, 0.8) + peak(click, 0.9), 2.5)


def gush(d, seed):
    """Blood letting go: a wet gurgling pour that thins out, with drops."""
    rng = np.random.default_rng(seed)
    n = int(d * SR)
    t = np.arange(n) / SR
    f = 260 + 180 * np.sin(2 * np.pi * 5.5 * t) + 120 * np.sin(2 * np.pi * 13 * t + 1)
    pour = tvf(rng.standard_normal(n), f, kind="bp", q=5) * np.exp(-t * 2.2) * np.minimum(1, t / 0.02)
    return peak(pour, 0.8) + peak(drops(d, int(30 * d), seed + 1), 0.5) * np.exp(-t * 1.2)


def thump(d=0.5, f=90, rate=10):
    t = np.arange(int(d * SR)) / SR
    return np.sin(2 * np.pi * np.cumsum(f * (1 + 0.8 * np.exp(-t * 25))) / SR) * np.exp(-t * rate)


def mixat(y, x, at, g=1.0):
    i = int(at * SR)
    j = min(len(y), i + len(x))
    y[i:j] += x[: j - i] * g


def tear():
    """Stretching (0-0.5 s), the rip with bones snapping (0.5 s), then the pour."""
    y = np.zeros(int(2.0 * SR))
    mixat(y, strain(0.56, 11), 0.0, 0.9)
    mixat(y, drops(0.5, 6, 12), 0.1, 0.3)
    mixat(y, rip(0.5, 13), 0.47, 1.0)
    mixat(y, snap(14), 0.5, 1.0)
    mixat(y, snap(15, (600, 1500, 3000)), 0.56, 0.8)
    mixat(y, snap(16, (900, 2300, 4200)), 0.64, 0.55)
    mixat(y, thump(), 0.5, 0.9)
    mixat(y, gush(1.4, 17), 0.55, 0.9)
    return sat(y * 1.3, 1.6)


def splat():
    """Half a body hitting the floor."""
    rng = np.random.default_rng(21)
    y = np.zeros(int(1.0 * SR))
    n = int(0.35 * SR)
    t = np.arange(n) / SR
    mixat(y, peak(lp(rng.standard_normal(n), 700) * np.exp(-t * 22), 1.0), 0.0)
    mixat(y, thump(0.4, 70, 14), 0.0, 0.9)
    mixat(y, drops(0.8, 22, 22), 0.03, 0.4)
    mixat(y, gush(0.7, 23), 0.02, 0.4)
    return sat(y, 1.5)


# ------------------------------------------------------------------ first person: your own body and the house


def breathing(cycles, seed, fast):
    """Your own breath: nose in, mouth out; calm, or panting with a little voice in it."""
    rng = np.random.default_rng(seed)
    out = []
    for _ in range(cycles):
        if fast:
            inh, exh, gap = rng.uniform(0.26, 0.34), rng.uniform(0.36, 0.46), rng.uniform(0.04, 0.1)
        else:
            inh, exh, gap = rng.uniform(1.0, 1.25), rng.uniform(1.4, 1.8), rng.uniform(0.6, 0.9)
        for d, lo, hi, up in ((inh, 1000, 4200, True), (exh, 260, 1700, False)):
            n = int(d * SR)
            t = np.arange(n) / SR
            x = rng.standard_normal(n)
            if fast:
                lo, hi = lo * 0.7, hi * 0.9
            y = bp(x, lo, hi, order=4) + reson(x, lo * 1.7, 3) * 0.15
            env = np.sin(np.pi * t / d) ** (1.4 if up else 0.9)
            env *= (t / d) ** 0.4 if up else (1 - t / d) ** 0.6 + 0.2
            seg = y * env * (0.75 if up else 1.0)
            if fast and not up:
                f0 = rng.uniform(105, 135)
                v = lp(osc(f0 * (1 - 0.08 * t / d), kind="saw"), 700) * env
                seg = seg + v * 0.05 * np.max(np.abs(seg)) / (np.max(np.abs(v)) + 1e-9) * 3
            out.append(seg)
        out.append(np.zeros(int(gap * SR)))
    return np.concatenate(out)


def cloth(seed, d=0.35):
    """Clothes moving: a grainy rustle."""
    rng = np.random.default_rng(seed)
    n = int(d * SR)
    t = np.arange(n) / SR
    dens = np.sin(np.pi * t / d) ** 0.7
    grains = (rng.random(n) < 0.025 * dens) * rng.standard_normal(n)
    g = np.convolve(grains, np.exp(-np.arange(int(0.006 * SR)) / SR * 600), mode="same")
    hiss = bp(rng.standard_normal(n), 1800, 9000) * dens
    return peak(bp(g, 900, 8000), 1.0) + peak(hiss, 0.25)


def floor_creak(seed, d, f0, f1, res):
    """A floorboard giving under a foot: stick-slip through the wood's resonances."""
    rng = np.random.default_rng(seed)
    n = int(d * SR)
    t = np.arange(n) / SR
    rate = np.linspace(f0, f1, n) * (1 + 0.15 * np.sin(2 * np.pi * 3 * t))
    ph = np.cumsum(rate) / SR
    pulses = np.zeros(n)
    idx = np.nonzero(np.diff(np.floor(ph)) > 0)[0]
    pulses[idx] = 0.5 + 0.5 * rng.random(len(idx))
    body = sum(reson(pulses, f, q) * g for f, q, g in res)
    env = np.minimum(1, t / 0.03) * np.minimum(1, (d - t) / 0.08)
    return sat(peak(body, 1.0) * env * 2, 1.4)


def settle(seed, kind):
    """The house settling at night: a long slow creak, or a pipe ticking as it cools."""
    rng = np.random.default_rng(seed)
    if kind == "pipe":
        y = np.zeros(int(1.6 * SR))
        for at, g in ((0.0, 1.0), (0.42, 0.5), (0.61, 0.3)):
            n = int(1.0 * SR)
            x = rng.standard_normal(n) * env_exp(n, 300)
            ping = reson(x, 820, 60) + reson(x, 1930, 80) * 0.6 + reson(x, 3150, 90) * 0.3
            mixat(y, peak(ping, 1.0) * env_exp(n, 6), at, g)
            mixat(y, peak(thump(0.3, 70, 30), 0.4), at, g)
        return y
    d = 1.8
    y = floor_creak(seed, d * 0.8, 6 if kind == "a" else 10, 22 if kind == "a" else 14, ((180, 7, 1.0), (420, 10, 0.7), (900, 14, 0.3)))
    out = np.zeros(int(d * SR))
    mixat(out, y, 0.0, 0.9)
    n = int(0.12 * SR)
    tick = reson(rng.standard_normal(n) * env_exp(n, 200), 1200, 12)
    mixat(out, peak(tick, 0.6), d * 0.8 - 0.1)
    return out


def fridge():
    """The kitchen fridge: mains hum and the compressor's buzz (a seamless 6 s loop)."""
    rng = np.random.default_rng(31)
    d = 7.0
    t = np.arange(int(d * SR)) / SR
    hum = sum(np.sin(2 * np.pi * 60 * k * t) / k ** 1.3 for k in (1, 2, 3, 4, 6))
    buzz = bp(rng.standard_normal(len(t)), 150, 900) * (0.6 + 0.4 * np.sin(2 * np.pi * 120 * t))
    wob = 1 + 0.12 * np.sin(2 * np.pi * 0.5 * t)
    y = (peak(hum, 1.0) + peak(buzz, 0.35)) * wob
    return dsp.loopify(y, 1.0)


def wind_gust(seed=41):
    """A gust against the walls and windows."""
    rng = np.random.default_rng(seed)
    d = 4.0
    n = int(d * SR)
    t = np.arange(n) / SR
    swell = np.sin(np.pi * t / d) ** 1.5
    cut = 300 + 1100 * swell
    body = tvf(rng.standard_normal(n), cut, kind="lp")
    whistle = tvf(rng.standard_normal(n), 600 + 300 * swell, kind="bp", q=18)
    return (peak(body, 1.0) + peak(whistle, 0.35)) * swell


CLIPS = [
    # name, builder, loop, level ("peak" or rms target)
    ("amb_inside", lambda: load("amb_hall"), True, ("rms", 0.12)),
    ("amb_outside", lambda: load("amb_cold"), True, ("rms", 0.14)),
    ("drone", lambda: load("death_drone"), True, ("rms", 0.12)),
    ("tv_static", lambda: load("static"), True, ("rms", 0.2)),
    ("heartbeat", lambda: load("heartbeat"), True, ("peak", 0.9)),
    ("knock", lambda: load("knock"), False, ("peak", 0.95)),
    ("knock_wrong", knock_wrong, False, ("peak", 0.95)),
    ("door_open", creak, False, ("peak", 0.8)),
    ("door_close", lambda: latch_thud(0.8), False, ("peak", 0.85)),
    ("door_slam", lambda: load("ev_slam", 0.0, 2.2), False, ("peak", 0.98)),
    ("scream", lambda: load("scare_scream"), False, ("peak", 1.0)),
    ("reveal", lambda: load("reveal"), False, ("peak", 0.95)),
    ("groan", lambda: load("ev_groan", 0.0, 4.0), False, ("peak", 0.9)),
    ("whisper", lambda: load("whisper"), False, ("peak", 0.8)),
    ("breath", lambda: load("breath", 0.0, 4.0), False, ("peak", 0.8)),
    ("tv_tone", lambda: load("eas_alert", 0.0, 3.2), False, ("peak", 0.8)),
    ("tv_on", lambda: load("static_burst"), False, ("peak", 0.8)),
    ("blip", lambda: load("radio_blip"), False, ("peak", 0.7)),
    ("power_down", power_down, False, ("peak", 0.9)),
    ("power_up", power_up, False, ("peak", 0.85)),
    ("glass", lambda: load("crack_break"), False, ("peak", 0.95)),
    ("giant_step", lambda: load("stomp"), False, ("peak", 1.0)),
    ("flicker", lambda: load("glitch"), False, ("peak", 0.7)),
    ("grab", lambda: load("pickup"), False, ("peak", 0.8)),
    ("thud", lambda: load("land_thud"), False, ("peak", 0.9)),
    ("teeth", lambda: load("teeth_fall"), False, ("peak", 0.85)),
    ("chime", lambda: load("ding", 0.0, 5.0), False, ("peak", 0.8)),
    ("rewind", lambda: load("rewind", 0.0, 3.0), False, ("peak", 0.8)),
    ("stinger", lambda: load("stinger", 0.0, 5.0), False, ("peak", 0.95)),
    ("tinnitus", lambda: load("tinnitus", 0.0, 4.0), False, ("peak", 0.5)),
    ("click", lambda: load("ui_click", 0.0, 0.3), False, ("peak", 0.6)),
    ("tick", lambda: load("tick"), False, ("peak", 0.6)),
    ("step_wood_0", lambda: load("step_wood_0"), False, ("peak", 0.7)),
    ("step_wood_1", lambda: load("step_wood_1"), False, ("peak", 0.7)),
    ("step_wood_2", lambda: load("step_wood_2"), False, ("peak", 0.7)),
    ("step_wood_3", lambda: load("step_wood_3"), False, ("peak", 0.7)),
    ("step_grass_0", lambda: load("step_grass_0"), False, ("peak", 0.7)),
    ("step_grass_1", lambda: load("step_grass_1"), False, ("peak", 0.7)),
    # new clips go at the end, so the offsets above never move
    ("tear", tear, False, ("peak", 1.0)),
    ("splat", splat, False, ("peak", 0.9)),
    ("breath_calm", lambda: breathing(3, 51, False), True, ("peak", 0.5)),
    ("breath_fast", lambda: breathing(7, 52, True), True, ("peak", 0.7)),
    ("cloth_0", lambda: cloth(61, 0.32), False, ("peak", 0.5)),
    ("cloth_1", lambda: cloth(62, 0.4), False, ("peak", 0.5)),
    ("cloth_2", lambda: cloth(63, 0.28), False, ("peak", 0.5)),
    ("creak_floor_0", lambda: floor_creak(71, 0.45, 90, 60, ((320, 10, 1.0), (760, 14, 0.6), (1500, 20, 0.3))), False, ("peak", 0.8)),
    ("creak_floor_1", lambda: floor_creak(72, 0.7, 40, 110, ((250, 9, 1.0), (610, 12, 0.7), (1320, 18, 0.25))), False, ("peak", 0.8)),
    ("creak_floor_2", lambda: floor_creak(73, 0.35, 120, 80, ((410, 12, 1.0), (980, 16, 0.5), (2100, 25, 0.25))), False, ("peak", 0.8)),
    ("settle_0", lambda: settle(81, "a"), False, ("peak", 0.85)),
    ("settle_1", lambda: settle(82, "b"), False, ("peak", 0.85)),
    ("settle_2", lambda: settle(83, "pipe"), False, ("peak", 0.7)),
    ("fridge", fridge, True, ("rms", 0.15)),
    ("wind_gust", wind_gust, False, ("peak", 0.8)),
]


def main():
    parts, table = [], []
    pos = 0.0
    silence = np.zeros(int(GAP * SR))
    for name, build, loop, (mode, lvl) in CLIPS:
        x = np.asarray(build(), dtype=np.float64)
        x = x - np.mean(x)
        x = peak(x, lvl) if mode == "peak" else np.clip(rms(x, lvl), -0.95, 0.95)
        if not loop:
            x = fade(x)
        n = len(x)
        table.append((name, pos, n / SR, loop))
        parts += [x, silence]
        pos += (n + len(silence)) / SR
    y = np.concatenate(parts)
    pcm = (np.clip(y, -1, 1) * 32767).astype("<i2")
    os.makedirs(os.path.join(ROOT, "sounds"), exist_ok=True)
    wav = os.path.join(ROOT, "sounds", "skin_sounds.wav")
    with wave.open(wav, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    ogg = os.path.join(ROOT, "sounds", "skin_sounds.ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "5", ogg], check=True)
    os.remove(wav)
    lines = [
        "--!strict",
        "-- Generated by tools/sound_sprite.py: where each sound sits inside sounds/skin_sounds.ogg (seconds).",
        "-- Upload that one file to Roblox and paste its id in Config.SOUND_ID.",
        "return {",
    ]
    for name, start, length, loop in table:
        lines.append(f"\t{name} = {{ start = {start:.4f}, length = {length:.4f}, loop = {'true' if loop else 'false'} }},")
    lines.append("}")
    with open(os.path.join(ROOT, "src", "shared", "SoundMap.luau"), "w") as f:
        f.write("\n".join(lines) + "\n")
    print(f"{len(table)} clips, {pos:.1f} s, {os.path.getsize(ogg) / 1e6:.2f} MB")


if __name__ == "__main__":
    main()
