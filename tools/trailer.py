"""The Sahur trailer: edit, score and titles, from clips recorded with tools/run_test.gd (rec=).
Every clip is a folder of frames f_NNNNN.png (30 fps) with an audio.jsonl that tools/mix_log.py
turns into its sound. The score is made here, cut to the edit, out of the game's own sounds (his
knocks are the drums) and a few synthesized parts (drones, braams, a choir, risers).

usage: python3 tools/trailer.py CLIPS_DIR OUT_DIR [audio]     (audio: the soundtrack only)
"""
import json
import os
import subprocess
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import dsp  # noqa: E402
from dsp import SR  # noqa: E402

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
FONTS = os.path.join(ROOT, "fonts")
SOUNDS = os.path.join(ROOT, "sounds")
FPS = 30
W, H = 1280, 720
LEN = 72.0
rng = np.random.default_rng(303)

# ------------------------------------------------------------------ the edit
# (start, end, kind, args) in trailer seconds. kind: black | card | clip | title
# clip args: name, clip-seconds in, extras (overlay text, glitch, flash)
BEAT = 60.0 / 96.0           # the montage's pulse
M0 = 32.4                    # montage downbeat
EDIT = [
    (0.0, 3.5, "card", {"lines": ["03:00 am"], "sub": "hush field feed · operative 03", "size": 34}),
    (3.5, 11.0, "clip", {"name": "s0walk3", "at": 0.0}),
    (11.0, 13.0, "card", {"lines": ["every night, at 3 am,"], "size": 40}),
    (13.0, 18.6, "clip", {"name": "s0walk3", "at": 9.9}),
    (18.6, 21.4, "card", {"lines": ["he calls three times.", "answer him."], "size": 40, "stagger": 1.3}),
    (21.4, 27.0, "clip", {"name": "s0tung", "at": 0.6}),
    (27.0, 28.0, "card", {"lines": ["stay quiet,"], "size": 44, "flash": True}),
    (28.0, 30.0, "clip", {"name": "s0tung", "at": 6.6}),
    (30.0, 30.4, "black", {}),
    (30.4, M0, "card", {"lines": ["and he comes for the quiet one."], "size": 40}),
    # the montage: a cut on every second downbeat
    (M0 + 0 * 4 * BEAT, M0 + 0.5 * 4 * BEAT, "clip", {"name": "s1walk", "at": 0.0}),
    (M0 + 0.5 * 4 * BEAT, M0 + 1 * 4 * BEAT, "clip", {"name": "s1key", "at": 0.4}),
    (M0 + 1 * 4 * BEAT, M0 + 2 * 4 * BEAT, "clip", {"name": "s1key", "at": 2.0, "over": "never look away from the keys."}),
    (M0 + 2 * 4 * BEAT, M0 + 3 * 4 * BEAT, "clip", {"name": "s2field", "at": 1.0, "over": "photograph everything."}),
    (M0 + 3 * 4 * BEAT, M0 + 3.5 * 4 * BEAT, "clip", {"name": "s3walk", "at": 0.2}),
    (M0 + 3.5 * 4 * BEAT, M0 + 4 * 4 * BEAT, "clip", {"name": "s3_67", "at": 1.6, "flash": True}),
    (M0 + 4 * 4 * BEAT, M0 + 5 * 4 * BEAT, "clip", {"name": "s35", "at": 1.4, "over": "1 to 8 operatives."}),
    (M0 + 5 * 4 * BEAT, 47.4, "card", {"lines": ["it was never only down here."], "size": 40}),
    (47.4, 50.6, "clip", {"name": "s4run", "at": 0.9}),
    (50.6, 52.0, "clip", {"name": "s4run", "at": 4.6}),
    (52.0, 54.3, "clip", {"name": "s4run", "at": 6.4}),
    (54.3, 55.0, "clip", {"name": "s4run", "at": 10.8, "flash": True}),
    (55.0, 56.3, "clip", {"name": "s4boss", "at": 7.2}),
    (56.3, 57.3, "clip", {"name": "s4key", "at": 0.5, "glitch": 0.35}),
    (57.3, 59.0, "clip", {"name": "s4key", "at": 6.3}),
    # the rush: a quarter second each
    (59.0, 59.25, "clip", {"name": "s1key", "at": 4.0, "glitch": 0.3}),
    (59.25, 59.5, "clip", {"name": "s3_67", "at": 3.0, "glitch": 0.3}),
    (59.5, 59.75, "clip", {"name": "s35", "at": 3.0, "glitch": 0.3}),
    (59.75, 60.0, "clip", {"name": "s4key", "at": 10.0, "glitch": 0.6}),
    (60.0, 60.25, "clip", {"name": "s0tung", "at": 8.2, "glitch": 0.3}),
    (60.25, 60.5, "clip", {"name": "s4key", "at": 12.6, "glitch": 0.8}),
    (60.5, 60.75, "clip", {"name": "s1key", "at": 4.4, "glitch": 0.5}),
    (60.75, 61.0, "clip", {"name": "s0tung", "at": 8.8, "glitch": 0.6}),
    (61.0, 62.2, "black", {}),
    (62.2, 63.4, "clip", {"name": "s0scare", "at": 0.66}),
    (63.4, 64.0, "black", {}),
    (64.0, 69.0, "title", {}),
    (69.0, LEN, "card", {"lines": ["answer him. together."], "sub": "free  ·  pc  ·  mac  ·  linux  ·  android  ·  xbox", "foot": "made by epikdata", "size": 40}),
]


# ------------------------------------------------------------------ sound helpers
def load(name):
    p = os.path.join(SOUNDS, name + ".wav")
    x = dsp.read_wav(p) if hasattr(dsp, "read_wav") else None
    if x is None:
        import wave
        w = wave.open(p)
        a = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16).astype(np.float64) / 32768.0
        if w.getnchannels() == 2:
            a = a.reshape(-1, 2).mean(1)
        if w.getframerate() != SR:
            a = dsp.resample(a, SR / w.getframerate())
        x = a
    return x


def at(buf, x, t, gain=1.0):
    """Place a mono or stereo sound into a stereo buffer at t seconds."""
    i = int(t * SR)
    if i >= buf.shape[1] or i < 0:
        return
    if x.ndim == 1:
        x = np.vstack([x, x])
    n = min(x.shape[1], buf.shape[1] - i)
    buf[:, i:i + n] += x[:, :n] * gain


def braam(dur=2.6, root=55.0, bright=1.0):
    """A low brass-like blast: detuned saws through a closing low-pass, saturated, with a sub."""
    t = dsp.tt(dur)
    x = np.zeros_like(t)
    for m, g in ((1.0, 1.0), (1.5, 0.6), (2.0, 0.55), (2.997, 0.3), (1.003, 0.8)):
        x += g * dsp.osc(root * m, dur, "saw")
    x = dsp.tvf(x, np.interp(t, [0, 0.08, dur], [300 * bright, 1600 * bright, 180]), "lp", q=1.4)
    x = dsp.sat(x, 2.6)
    x += 0.9 * dsp.osc(root / 2, dur, "sin")
    env = np.minimum(1.0, t / 0.03) * np.exp(-t * 1.3)
    return dsp.verb(x * env, "far", wet=0.35)


def drone(dur, base=36.7):
    t = dsp.tt(dur)
    x = sum(dsp.osc(base * m * (1 + d), dur, "saw") * g for m, d, g in ((1, 0, 1), (1, 0.004, 0.8), (1.5, -0.003, 0.5), (2, 0.002, 0.35)))
    x = dsp.lp(x, 420)
    x += 0.4 * dsp.lp(dsp.brown(dur), 120)
    swell = np.interp(t, [0, dur * 0.3, dur], [0.0, 0.6, 1.0])
    return dsp.stereo(x * swell, 0.6, 9)


def choir(dur, notes=(-21, -14, -9, -5), vowel="a"):
    """A wordless choir: glottal voices through vowel formants, a slow swell."""
    t = dsp.tt(dur)
    x = np.zeros_like(t)
    for k, n in enumerate(notes):
        f = dsp.note_hz(n)
        for d in (-0.006, 0.0, 0.007):
            v = dsp.glottal(f * (1 + d) * (1 + 0.004 * np.sin(2 * np.pi * (4.7 + k * 0.3) * t)), dur)
            x += dsp.vowel(v, vowel)
    env = np.interp(t, [0, 1.4, dur - 1.2, dur], [0, 1, 1, 0])
    return dsp.verb(dsp.norm(x * env, 0.5), "cathedral", wet=0.5)


def riser(dur, top=6000):
    t = dsp.tt(dur)
    n = dsp.tvf(dsp.white(dur), np.interp(t, [0, dur], [200, top]), "bp", q=2.0) * (t / dur) ** 2
    sh = np.zeros_like(t)
    for k in range(4):
        f = 110 * 2 ** (k + t / dur)
        sh += dsp.osc(f, dur, "sin") * np.sin(np.pi * ((k + t / dur) / 4.0)) ** 2
    return dsp.stereo(0.7 * n + 0.25 * sh * (t / dur), 0.8, 7)


def score():
    L = int(LEN * SR)
    mus = np.zeros((2, L))
    # the hallways' hum and one far knock in the dark
    hum = load("amb_hall")
    n31 = int(31 * SR)
    hum = np.tile(hum, n31 // len(hum) + 2)[:n31]
    at(mus, hum * np.interp(np.arange(n31) / SR, [0, 2.5, 29, 31], [0, 1, 1, 0]), 0.0, 0.5)
    at(mus, dsp.distant(load("tung_0")), 2.6, 0.7)
    # a drone that grows under the first half, then a heartbeat that speeds up toward him
    at(mus, drone(27.0), 3.0, 0.22)
    hb = load("heartbeat")
    tb, gap = 21.6, 1.0
    while tb < 29.8:
        at(mus, hb, tb, 0.8)
        tb += gap
        gap = max(0.42, gap * 0.9)
    # silence under the call: only the call itself, his knocks and the low "sahur" (the clip's own
    # call, at 10.4 s into the walk, made louder: three knocks, then his voice; then again)
    for kc in (13.53, 16.13):
        for i, kn in enumerate(("tung_0", "tung_2", "tung_1")):
            at(mus, dsp.verb(load(kn), "concrete", wet=0.45, dry=0.9), kc + i * 0.32, 0.7)
        at(mus, load("sahur_low"), kc + 1.1, 0.55)
    # braam: "and he comes"
    at(mus, braam(3.2, 41.2, 1.2), 30.0, 0.9)
    # the montage: his knocks are the drums, a kick on 1 and 3, a pulsing bass, braams on the cuts
    k0, k1, k2 = load("tung_0"), load("tung_1"), load("tung_2")
    kick = dsp.kick()
    for b in range(int((47.4 - M0) / BEAT) - 4):
        t = M0 + b * BEAT
        pos = b % 4
        at(mus, [k0, k1, k2, k1][pos] * (1.0 if pos != 3 else 0.7), t, 0.55)
        if pos in (0, 2):
            at(mus, kick, t, 0.9)
        at(mus, dsp.bass808(41.2 if (b // 8) % 2 == 0 else 38.9, BEAT * 0.9), t, 0.35)
        if pos == 0 and b % 8 == 0:
            at(mus, braam(2.4, 41.2, 0.9), t, 0.5)
    at(mus, riser(2.5), M0 + 5 * 4 * BEAT - 0.1, 0.5)
    # jupiter: a choir over a braam, the static of the tape under the keyscient
    at(mus, braam(4.0, 36.7, 1.3), 47.4, 1.0)
    at(mus, choir(11.6), 47.4, 1.2)
    at(mus, drone(8.0, 32.7), 47.4, 0.3)
    st = load("static_burst")
    at(mus, st, 56.3, 0.4)                       # the emergency broadcast cuts in
    at(mus, load("keyscient_rise"), 56.6, 0.55)
    at(mus, braam(2.4, 32.7, 1.4), 57.3, 0.85)   # and it rises out of the clouds
    # the rush: a riser to the top, a hit on every cut, then nothing
    at(mus, riser(2.2, 9000), 58.8, 0.75)
    for k in range(8):
        at(mus, kick, 59.0 + k * 0.25, 0.6 + 0.05 * k)
        at(mus, [k0, k1, k2][k % 3], 59.0 + k * 0.25, 0.4)
    mus[:, int(61.0 * SR):int(62.2 * SR)] *= 0.0
    # (62.2: the scare is the clip's own sound)
    # the title: a low boom, his three knocks, the low "sahur"; at the end, whispered again
    at(mus, braam(5.0, 32.7, 0.7), 64.0, 0.9)
    for k, kn in enumerate((k0, k1, k2)):
        at(mus, kn, 64.5 + k * 0.32, 0.8)
    at(mus, load("sahur_low"), 65.6, 0.9)
    at(mus, dsp.distant(load("sahur_low"), cutoff=1400), 70.2, 0.6)
    at(mus, choir(7.6, notes=(-26, -19, -14), vowel="o"), 64.4, 0.8)
    return mus


# sounds left out of a clip's mix (he chased the camera during the calm walk: no chase music there,
# and none of his footsteps). "name" drops every play of it; "name~" only its short-range 3d plays
# (his steps), so the call's knocks (the same samples, 2d or heard from 200 m) stay in.
CLIP_EXCLUDE = {
    "s0walk3": ["chase_tung", "tung_0~", "tung_1~", "tung_2~"],
    "s0tung": ["chase_tung"],
}


def _dropped(p, drop):
    base = os.path.basename(p["s"])
    for d in drop:
        near = d.endswith("~")
        if base.startswith(d.rstrip("~") + ".") and (not near or (p.get("k") == "3d" and p.get("md", 999) < 100)):
            return True
    return False


def clip_audio(clips, name):
    path = os.path.join(clips, name, "mix.wav")
    if not os.path.exists(path):
        log = os.path.join(clips, name, "audio.jsonl")
        drop = CLIP_EXCLUDE.get(name, [])
        if drop:
            kept = os.path.join(clips, name, "audio_kept.jsonl")
            with open(log) as fi, open(kept, "w") as fo:
                for line in fi:
                    if not line.strip():
                        continue
                    r = json.loads(line)
                    r["P"] = [p for p in r["P"] if not _dropped(p, drop)]
                    fo.write(json.dumps(r) + "\n")
            log = kept
        subprocess.run([sys.executable, os.path.join(ROOT, "tools", "mix_log.py"), log, path, "30"], check=True)
    import wave
    w = wave.open(path)
    a = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16).astype(np.float64) / 32768.0
    return a.reshape(-1, w.getnchannels()).T if w.getnchannels() == 2 else np.vstack([a, a])


CLIP_GAIN = {"s0walk3": 0.9, "s0tung": 0.6, "s0scare": 1.0, "s4run": 0.75, "s4boss": 0.8, "s4key": 0.8}


def soundtrack(clips):
    L = int(LEN * SR)
    out = score()
    sfx = np.zeros((2, L))
    cache = {}
    for (a, b, kind, arg) in EDIT:
        if kind != "clip" or arg["name"] not in CLIP_GAIN:
            continue
        nm = arg["name"]
        if nm not in cache:
            cache[nm] = clip_audio(clips, nm)
        src = cache[nm]
        i0 = int(arg["at"] * SR)
        seg = src[:, i0:i0 + int((b - a) * SR)]
        if seg.shape[1] == 0:
            continue
        n = seg.shape[1]
        ramp = np.ones(n)
        f = min(n // 2, int(0.02 * SR))
        if f > 0:
            ramp[:f] = np.linspace(0, 1, f)
            ramp[-f:] = np.linspace(1, 0, f)
        at(sfx, seg * ramp, a, CLIP_GAIN[nm])
    mix = out * 0.8 + sfx
    # glue: a gentle limiter
    peak = np.max(np.abs(mix)) + 1e-9
    mix = np.tanh(mix / peak * 1.4) / np.tanh(1.4) * 0.92
    return mix


def write_wav(path, x):
    import wave
    y = (np.clip(x, -1, 1) * 32767).astype(np.int16).T.reshape(-1)
    w = wave.open(path, "wb")
    w.setnchannels(2)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes(y.tobytes())
    w.close()


# ------------------------------------------------------------------ picture
def font(kind, size):
    f = {"thin": "InterDisplay-Thin.ttf", "xlight": "InterDisplay-ExtraLight.ttf", "light": "Inter-Light.ttf", "medium": "Inter-Medium.ttf"}[kind]
    return ImageFont.truetype(os.path.join(FONTS, f), size)


GRAIN = [(rng.normal(0, 1, (H // 2, W // 2)) * 8).astype(np.float32) for _ in range(6)]


def finish(img, fi, grain=1.0, vignette=True):
    a = np.asarray(img).astype(np.float32)
    g = np.array(Image.fromarray(GRAIN[fi % len(GRAIN)]).resize((W, H)))
    a += g[..., None] * grain
    if vignette:
        a *= VIG[..., None]
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))


yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
VIG = 1.0 - 0.38 * np.clip((np.sqrt(((xx - W / 2) / (W / 2)) ** 2 + ((yy - H / 2) / (H / 2)) ** 2) - 0.55) / 0.7, 0, 1) ** 1.4


def text_center(d, y, s, f, fill):
    w = d.textlength(s, font=f)
    d.text(((W - w) / 2, y), s, font=f, fill=fill)


def card(t, a, b, arg, fi):
    img = Image.new("RGB", (W, H), (0, 0, 0))
    d = ImageDraw.Draw(img)
    k = (t - a) / (b - a)
    fade = min(1.0, (t - a) / 0.45, (b - t) / 0.35) if b - a > 1.2 else min(1.0, (t - a) / 0.12, (b - t) / 0.12)
    fade = max(0.0, fade)
    lines = arg["lines"]
    f = font("xlight", arg.get("size", 40))
    total = len(lines) * arg.get("size", 40) * 1.5
    y0 = H / 2 - total / 2 - (20 if arg.get("sub") else 0)
    for i, ln in enumerate(lines):
        li = fade
        if arg.get("stagger") and i > 0:
            li = max(0.0, min(fade, (t - a - arg["stagger"]) / 0.3))
        c = int(236 * li)
        text_center(d, y0 + i * arg.get("size", 40) * 1.5, ln, f, (c, c, int(c * 0.95)))
    if arg.get("sub"):
        c = int(150 * fade)
        text_center(d, y0 + total + 18, arg["sub"], font("light", 18), (int(c * 1.05), int(c * 0.85), int(c * 0.35)))
    if arg.get("foot"):
        c = int(170 * max(0.0, min(1.0, (t - a - 0.8) / 0.6, (b - t) / 0.35)))
        text_center(d, H - 70, arg["foot"], font("medium", 16), (c, c, c))
    if arg.get("flash") and k < 0.12:
        img = Image.blend(img, Image.new("RGB", (W, H), (255, 255, 255)), 1.0 - k / 0.12)
    return finish(img, fi, 0.6, False)


def title(t, a, b, fi):
    img = Image.new("RGB", (W, H), (0, 0, 0))
    d = ImageDraw.Draw(img)
    k = t - a
    # the name comes out of the dark on the first knock, then breathes
    li = max(0.0, min(1.0, (k - 0.35) / 1.6, (b - t) / 0.5))
    f = font("thin", 190)
    c = int(245 * li)
    text_center(d, H / 2 - 135, "Sahur", f, (c, c, int(c * 0.96)))
    tl = max(0.0, min(1.0, (k - 1.8) / 0.8, (b - t) / 0.5))
    c2 = int(200 * tl)
    text_center(d, H / 2 + 82, "tung tung tung sahur.  answer him.", font("light", 22), (int(c2 * 1.05), int(c2 * 0.82), int(c2 * 0.3)))
    # each knock jolts the frame
    jolt = 0
    for kt in (0.5, 0.82, 1.14):
        if 0 <= k - kt < 0.12:
            jolt = int(6 * (1 - (k - kt) / 0.12))
    if jolt:
        img = img.transform((W, H), Image.AFFINE, (1, 0, 0, 0, 1, -jolt))
    return finish(img, fi, 0.8)


_frames = {}


def clip_frame(clips, name, sec):
    files = _frames.get(name)
    if files is None:
        files = sorted(f for f in os.listdir(os.path.join(clips, name)) if f.startswith("f_") and f.endswith(".png"))
        _frames[name] = files
    i = int(round(sec * FPS))
    i = max(0, min(i, len(files) - 1))
    return Image.open(os.path.join(clips, name, files[i])).convert("RGB").resize((W, H))


def glitch(img, amount, fi):
    a = np.asarray(img).astype(np.int16)
    r = np.random.default_rng(fi)
    out = a.copy()
    # chroma split
    s = int(8 * amount) + 1
    out[..., 0] = np.roll(a[..., 0], s, 1)
    out[..., 2] = np.roll(a[..., 2], -s, 1)
    # torn lines
    for _ in range(int(14 * amount)):
        y = r.integers(0, H - 20)
        h = r.integers(2, 18)
        out[y:y + h] = np.roll(out[y:y + h], r.integers(-60, 60), 1)
    # a tracking band
    if amount > 0.4:
        y = int((fi * 23) % H)
        out[y:y + 16] = np.clip(out[y:y + 16] + r.integers(30, 90), 0, 255)
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))


def overlay_text(img, s, t, a, b):
    d = ImageDraw.Draw(img)
    li = max(0.0, min(1.0, (t - a - 0.15) / 0.3, (b - t) / 0.25))
    if li <= 0:
        return img
    f = font("xlight", 34)
    w = d.textlength(s, font=f)
    y = H - 150
    shade = Image.new("L", (W, H), 0)
    sd = ImageDraw.Draw(shade)
    sd.rectangle([0, y - 30, W, y + 70], fill=int(120 * li))
    shade = shade.filter(ImageFilter.GaussianBlur(30))
    img = Image.composite(Image.new("RGB", (W, H), (0, 0, 0)), img, shade)
    d = ImageDraw.Draw(img)
    c = int(240 * li)
    d.text(((W - w) / 2, y), s, font=f, fill=(c, c, int(c * 0.95)))
    return img


def frame(clips, t, fi):
    for (a, b, kind, arg) in EDIT:
        if a <= t < b:
            if kind == "black":
                return Image.new("RGB", (W, H), (0, 0, 0))
            if kind == "card":
                return card(t, a, b, arg, fi)
            if kind == "title":
                return title(t, a, b, fi)
            img = clip_frame(clips, arg["name"], arg["at"] + (t - a))
            if arg.get("glitch"):
                img = glitch(img, arg["glitch"], fi)
            if arg.get("over"):
                img = overlay_text(img, arg["over"], t, a, b)
            if arg.get("flash") and t - a < 0.1:
                img = Image.blend(img, Image.new("RGB", (W, H), (255, 255, 255)), 1.0 - (t - a) / 0.1)
            # a breath of black between scenes
            edge = min(t - a, b - t)
            if b - a > 1.5 and edge < 0.08:
                img = Image.blend(Image.new("RGB", (W, H), (0, 0, 0)), img, edge / 0.08)
            return finish(img, fi, 0.5)
    return Image.new("RGB", (W, H), (0, 0, 0))


def main():
    clips, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    audio = soundtrack(clips)
    write_wav(os.path.join(out, "trailer.wav"), audio)
    print("trailer.wav", audio.shape[1] / SR, "s")
    if len(sys.argv) > 3 and sys.argv[3] == "audio":
        return
    fr = os.path.join(out, "frames")
    os.makedirs(fr, exist_ok=True)
    n = int(LEN * FPS)
    for fi in range(n):
        frame(clips, fi / FPS, fi).save(os.path.join(fr, "t_%05d.png" % fi))
        if fi % 300 == 0:
            print("frame", fi, "/", n)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", str(FPS), "-i", os.path.join(fr, "t_%05d.png"),
                    "-i", os.path.join(out, "trailer.wav"), "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "17",
                    "-preset", "slow", "-c:a", "aac", "-b:a", "256k", "-movflags", "+faststart", "-shortest",
                    os.path.join(out, "sahur-trailer.mp4")], check=True)
    print("sahur-trailer.mp4")


if __name__ == "__main__":
    main()
