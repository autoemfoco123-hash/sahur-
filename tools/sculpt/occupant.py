"""The Occupant, sculpted: an emaciated, too-tall, waxy body and a head wearing a stretched,
painted "avatar face" whose smile has been cut open, with real teeth inside.

python occupant.py OUTDIR [pose ...]
Writes, per mesh: <name>.obj/.mtl/.png (for the Roblox 3D importer), <name>.glb, and
<name>.bin (for the Godot preview renderer).
"""
import json
import math
import os
import struct
import sys
import time

import numpy as np
from numba import njit, prange
from skimage.measure import marching_cubes
import fast_simplification
import xatlas
from PIL import Image

import sdf
from sdf import Ops, SKIN, TOOTH, MOUTH, EYE, SOCKET, NAIL, rot_x, rot_y, rot_z

V = lambda *a: np.array(a, float)  # noqa: E731

# ------------------------------------------------------------------ poses
# joint positions in model space (feet on y=0, facing -Z), in studs

STAND = {
    "ankle": {"L": V(-0.55, 0.42, 0.15), "R": V(0.6, 0.42, 0.22)},
    "knee": {"L": V(-0.5, 2.95, -0.32), "R": V(0.56, 2.98, -0.26)},
    "hip": {"L": V(-0.47, 5.35, 0.05), "R": V(0.47, 5.35, 0.05)},
    "pelvis": V(0, 5.55, 0.06),
    "belly": V(0, 6.45, 0.04),
    "chest": V(0, 7.85, -0.12),
    "shoulder": {"L": V(-1.02, 8.72, -0.36), "R": V(1.03, 8.66, -0.34)},
    "neck": V(0, 8.92, -0.42),
    "headJoint": V(0.04, 9.42, -0.92),
    "e1": {"L": V(-1.3, 6.95, -0.42), "R": V(1.36, 6.88, -0.5)},
    "e2": {"L": V(-1.44, 5.05, -0.58), "R": V(1.52, 4.98, -0.86)},
    "wrist": {"L": V(-1.42, 3.2, -0.5), "R": V(1.5, 3.22, -0.98)},
    "handTilt": {"L": 0.0, "R": 0.12},
    "fingerCurl": 0.25,
}

# crouched, folded up small: used when it first unfolds out of a copied avatar
FOLD = {
    "ankle": {"L": V(-0.62, 0.42, 0.55), "R": V(0.66, 0.42, 0.6)},
    "knee": {"L": V(-0.75, 2.6, -1.55), "R": V(0.8, 2.55, -1.5)},
    "hip": {"L": V(-0.47, 1.9, 0.45), "R": V(0.47, 1.9, 0.45)},
    "pelvis": V(0, 2.1, 0.5),
    "belly": V(0, 2.95, 0.15),
    "chest": V(0, 4.15, -0.45),
    "shoulder": {"L": V(-1.0, 4.95, -0.85), "R": V(1.0, 4.9, -0.85)},
    "neck": V(0, 5.15, -0.95),
    "headJoint": V(0.0, 5.35, -1.5),
    "e1": {"L": V(-1.55, 6.3, -1.6), "R": V(1.6, 6.25, -1.55)},
    "e2": {"L": V(-1.75, 4.4, -2.3), "R": V(1.8, 4.35, -2.25)},
    "wrist": {"L": V(-1.5, 2.6, -2.35), "R": V(1.55, 2.55, -2.3)},
    "handTilt": {"L": -0.3, "R": 0.3},
    "fingerCurl": 0.9,
}

# lunging at you, both arms reaching forward: the jumpscare
REACH = {
    "ankle": {"L": V(-0.55, 0.42, 0.9), "R": V(0.6, 0.42, 0.1)},
    "knee": {"L": V(-0.5, 2.75, 0.05), "R": V(0.58, 2.8, -0.75)},
    "hip": {"L": V(-0.47, 5.15, 0.25), "R": V(0.47, 5.15, 0.25)},
    "pelvis": V(0, 5.35, 0.25),
    "belly": V(0, 6.2, 0.0),
    "chest": V(0, 7.35, -0.62),
    "shoulder": {"L": V(-1.0, 8.05, -1.05), "R": V(1.0, 8.0, -1.0)},
    "neck": V(0, 8.2, -1.2),
    "headJoint": V(0.03, 8.45, -1.78),
    "e1": {"L": V(-1.25, 7.85, -3.1), "R": V(1.3, 7.75, -3.05)},
    "e2": {"L": V(-1.1, 7.55, -5.0), "R": V(1.15, 7.4, -4.95)},
    "wrist": {"L": V(-0.95, 7.3, -6.75), "R": V(1.0, 7.15, -6.7)},
    "handTilt": {"L": -0.2, "R": 0.2},
    "fingerCurl": 0.55,
    "reach": True,
}

POSES = {"stand": STAND, "fold": FOLD, "reach": REACH}


def lerp(a, b, t):
    return a + (b - a) * t


def body_ops(P):
    o = Ops()
    sh, e1, e2, wr = P["shoulder"], P["e1"], P["e2"], P["wrist"]
    chest, belly, pelvis, neck, hj = P["chest"], P["belly"], P["pelvis"], P["neck"], P["headJoint"]
    up = (neck - pelvis) / np.linalg.norm(neck - pelvis)
    lean = math.atan2(-(up[2]), up[1])  # forward lean (rad), +ve = towards -Z
    R_lean = rot_x(lean)

    # ribcage: a narrow inner cage plus ribs pushing through the skin
    cage_r = V(0.74, 1.06, 0.5)
    o.ellipsoid(chest, cage_r, R_lean, k=0.0)
    o.ellipsoid(chest + R_lean @ V(0, 0.55, 0.02), V(0.86, 0.5, 0.52), R_lean, k=0.3)  # upper chest
    for s in (-1, 1):
        for i in range(7):
            ly = 0.72 - i * 0.255
            f = math.sqrt(max(1 - (ly / cage_r[1]) ** 2, 0.05))
            rx, rz = cage_r[0] * f + 0.035, cage_r[2] * f + 0.035
            end = math.pi * (0.97 - i * 0.06)
            pts = []
            for j in range(7):
                phi = 0.15 + (end - 0.15) * j / 6
                pts.append(chest + R_lean @ V(s * rx * math.sin(phi), ly - 0.28 * phi / math.pi, rz * math.cos(phi)))
            o.chain(pts, [0.05] * len(pts), k=0.06)
    # sternum ridge
    o.cone(chest + R_lean @ V(0, 0.75, -0.52), chest + R_lean @ V(0, -0.35, -0.5), 0.06, 0.045, k=0.08)

    # belly: thin and sunken under the ribs
    o.ellipsoid(belly, V(0.48, 0.72, 0.36), R_lean, k=0.35)
    o.ellipsoid(belly + R_lean @ V(0, 0.18, -0.6), V(0.4, 0.5, 0.3), R_lean, k=0.18, mode=sdf.SUBTRACT)

    # pelvis, hip bones
    o.ellipsoid(pelvis, V(0.66, 0.4, 0.4), k=0.3)
    for s in (-1, 1):
        o.sphere(pelvis + V(s * 0.55, 0.3, -0.16), 0.13, k=0.12)

    # spine down the back
    back = [pelvis + V(0, 0.25, 0.42), belly + R_lean @ V(0, 0, 0.42), chest + R_lean @ V(0, -0.4, 0.5),
            chest + R_lean @ V(0, 0.6, 0.47), neck + V(0, 0.02, 0.28)]
    for i in range(16):
        t = i / 15 * (len(back) - 1)
        a = int(min(t, len(back) - 2))
        p = lerp(back[a], back[a + 1], t - a)
        o.sphere(p, 0.07, k=0.05)
    # shoulder blades
    for s in (-1, 1):
        o.ellipsoid(chest + R_lean @ V(s * 0.45, 0.42, 0.44), V(0.3, 0.38, 0.07), R_lean @ rot_z(s * 0.25), k=0.14)

    # neck, tendons, collarbones, sloping shoulders
    o.cone(neck, hj, 0.165, 0.13, k=0.15)
    for s in (-1, 1):
        o.cone(neck + V(s * 0.12, -0.02, -0.12), hj + V(s * 0.07, 0.02, -0.06), 0.045, 0.035, k=0.04)
        o.cone(neck + V(s * 0.06, -0.04, -0.14), sh["L" if s < 0 else "R"] + V(-s * 0.02, 0.04, -0.06), 0.06, 0.05, k=0.05)
        o.cone(neck + V(s * 0.1, 0.05, 0.05), sh["L" if s < 0 else "R"] + V(0, 0.05, 0.05), 0.11, 0.09, k=0.18)
    o.sphere(lerp(neck, hj, 0.45) + V(0, -0.02, -0.12), 0.055, k=0.05)  # larynx

    # arms: shoulder, two elbows, wrist
    for side in ("L", "R"):
        s = -1 if side == "L" else 1
        o.sphere(sh[side], 0.2, k=0.14)
        o.chain([sh[side], e1[side], e2[side], wr[side]], [0.16, 0.12, 0.11, 0.075], k=0.06, knob=1.4, knob_k=0.07)
        hand(o, wr[side], e2[side], s, P["handTilt"][side], P["fingerCurl"], P.get("reach", False))

    # legs
    for side in ("L", "R"):
        s = -1 if side == "L" else 1
        hp, kn, an = P["hip"][side], P["knee"][side], P["ankle"][side]
        o.chain([hp, kn, an], [0.28, 0.16, 0.1], k=0.09, knob=1.5, knob_k=0.08)
        o.sphere(an, 0.12, k=0.05)
        heel = an + V(0, -0.3, 0.12)
        toe0 = an + V(s * 0.03, -0.32, -0.75)
        o.cone(heel, toe0, 0.12, 0.1, k=0.08)
        for t in range(4):
            x = (t - 1.5) * 0.075
            a = toe0 + V(x, 0.0, 0.02)
            b = a + V(x * 0.3, -0.04, -0.28)
            c = b + V(0, -0.07, -0.16)
            o.chain([a, b, c], [0.045, 0.038, 0.03], k=0.03)
            o.ellipsoid(c + V(0, 0.015, -0.015), V(0.028, 0.012, 0.03), k=0.0, mat=NAIL)
    return o


def hand(o, wr, e2, s, tilt, curl, reach):
    fwd = wr - e2
    fwd = fwd / np.linalg.norm(fwd)  # forearm direction, the hand continues it
    side = np.cross(fwd, V(0, 0, -1) if abs(fwd[2]) < 0.9 else V(0, 1, 0))
    side = side / np.linalg.norm(side)
    side = side * (1 if np.dot(side, V(s, 0, 0)) >= 0 else -1)
    palm_n = np.cross(side, fwd)
    palm_n = palm_n / np.linalg.norm(palm_n)
    c = wr + fwd * 0.3
    R = np.stack([side, fwd, palm_n], axis=1)  # local x=side, y=along hand, z=palm normal
    o.ellipsoid(c, V(0.17, 0.3, 0.06), R @ rot_y(tilt), k=0.08)
    for f in range(4):
        x = (f - 1.5) * 0.085
        base = c + side * x + fwd * 0.27
        o.sphere(base, 0.055, k=0.04)  # knuckle
        L = [0.6, 0.5, 0.42] if f in (1, 2) else [0.5, 0.42, 0.36]
        d = fwd + side * (f - 1.5) * 0.12
        pts = [base]
        bend = 0.0
        for seg in L:
            bend += curl * 0.45
            dd = d / np.linalg.norm(d)
            dd = dd * math.cos(bend) - palm_n * math.sin(bend) * (1 if not reach else -1)
            pts.append(pts[-1] + dd / np.linalg.norm(dd) * seg)
        o.chain(pts, [0.05, 0.045, 0.04, 0.03], k=0.03, knob=1.25, knob_k=0.025)
        tip = pts[-1]
        o.ellipsoid(tip + (pts[-1] - pts[-2]) * 0.04 - palm_n * 0.02, V(0.03, 0.05, 0.012), k=0.0, mat=NAIL)
    t0 = c - side * 0.15 + fwd * 0.05
    t1 = t0 - side * 0.14 + fwd * 0.28 - palm_n * 0.1
    t2 = t1 + fwd * 0.26 - palm_n * 0.08
    o.chain([t0, t1, t2], [0.055, 0.045, 0.035], k=0.04, knob=1.2)


# ------------------------------------------------------------------ head

HEAD_AXIS = V(0, 0, -0.08)  # vertical axis the smile is measured around (head local)
SMILE_Y0, SMILE_CURVE, SMILE_THMAX, SMILE_HH = 0.24, 0.22, 1.95, 0.05
EYE_TH, EYE_Y = 0.34, 0.66


def smile_y(th):
    return SMILE_Y0 + SMILE_CURVE * (1 - math.cos(th)) ** 1.25


def head_ops(with_mouth=True):
    o = Ops()
    o.ellipsoid(V(0, 0.62, -0.08), V(0.5, 0.58, 0.56), k=0.0)  # cranium
    o.ellipsoid(V(0, 0.32, -0.27), V(0.42, 0.42, 0.42), k=0.25)  # face / jaw
    o.ellipsoid(V(0, 0.05, -0.5), V(0.17, 0.12, 0.12), k=0.15)  # chin
    for s in (-1, 1):
        o.sphere(V(s * 0.3, 0.44, -0.5), 0.09, k=0.12)  # cheekbones
        o.ellipsoid(V(s * 0.36, 0.08, -0.22), V(0.06, 0.13, 0.18), rot_y(s * 0.3), k=0.12)  # jaw angle
    o.cone(V(-0.27, 0.75, -0.55), V(0.27, 0.75, -0.55), 0.06, 0.06, k=0.1)  # brow
    o.ellipsoid(V(0, 0.5, -0.65), V(0.055, 0.12, 0.055), rot_x(0.25), k=0.06)  # nose ridge
    o.cone(V(-0.03, -0.42, 0.38), V(0, 0.08, 0.0), 0.13, 0.16, k=0.2)  # neck stub
    for s in (-1, 1):
        o.sphere(V(s * 0.034, 0.415, -0.69), 0.024, k=0.012, mat=SOCKET, mode=sdf.SUBTRACT)  # nostrils
        o.ellipsoid(V(s * 0.19, 0.625, -0.585), V(0.1, 0.075, 0.08), k=0.035, mat=SOCKET, mode=sdf.SUBTRACT)
        o.sphere(V(s * 0.19, 0.62, -0.57), 0.058, k=0.0, mat=EYE)
    if not with_mouth:
        return o
    frame = np.eye(4)
    frame[:3, 3] = HEAD_AXIS
    o.slit(frame, SMILE_THMAX, SMILE_Y0, SMILE_CURVE, SMILE_HH, 0.24, 0.62, k=0.02, mat=MOUTH)
    return o


def add_teeth(o, base_ops):
    """Rows of small flat teeth set into the cut, following the head's real surface."""
    arr = base_ops.array()
    n = 0
    th = -1.82
    while th <= 1.82:
        y = smile_y(th)
        out = V(math.sin(th), 0, -math.cos(th))
        # find the skin along this direction
        r = 0.2
        while r < 1.0:
            p = HEAD_AXIS + out * r + V(0, y, 0)
            if sdf.eval_point(arr, p[0], p[1], p[2])[0] > 0:
                break
            r += 0.004
        u = abs(th) / 1.82
        rr = r - 0.05 - 0.01 * u
        R = rot_y(-th)
        hu = 0.048 * (1 - 0.35 * u)
        hl = 0.038 * (1 - 0.35 * u)
        jit = math.sin(th * 37.0) * 0.004
        o.rbox(HEAD_AXIS + out * rr + V(0, y + 0.004 + hu - 0.045 + jit, 0), (0.021, hu, 0.032), R, rad=0.012, k=0.004, mat=TOOTH)
        o.rbox(HEAD_AXIS + out * (rr - 0.004) + V(0, y - 0.006 - hl + 0.04 - jit, 0), (0.019, hl, 0.03), R, rad=0.011, k=0.004, mat=TOOTH)
        n += 2
        th += 0.071 * (1 + 0.25 * u)
    return n


# ------------------------------------------------------------------ colour


@njit(cache=True, fastmath=True)
def _ss(a, b, x):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3 - 2 * t)


@njit(parallel=True, cache=True, fastmath=True)
def shade(P, N, mat, ao, is_head, eye_th, eye_y, s_y0, s_curve, s_thmax, ax, az):
    n = P.shape[0]
    out = np.zeros((n, 3), np.float64)
    for i in prange(n):
        x, y, z = P[i, 0], P[i, 1], P[i, 2]
        m = mat[i]
        a = ao[i]
        # base wax skin with blotches
        f1 = sdf.fbm(x * 0.9 + 3.1, y * 0.9, z * 0.9, 4)
        f2 = sdf.fbm(x * 2.3, y * 2.3 + 7.7, z * 2.3, 4)
        r, g, b = 0.79, 0.73, 0.64
        k = _ss(-0.05, 0.25, f1) * 0.45
        r, g, b = r + (0.70 - r) * k, g + (0.52 - g) * k, b + (0.52 - b) * k  # bruised pink
        k = _ss(0.0, 0.3, f2) * 0.35
        r, g, b = r + (0.70 - r) * k, g + (0.69 - g) * k, b + (0.52 - b) * k  # jaundiced
        # veins: thin, domain-warped
        wx = x * 3.2 + sdf.noise3(x * 1.3, y * 1.3, z * 1.3) * 1.6
        wy = y * 3.2 + sdf.noise3(x * 1.3 + 5, y * 1.3, z * 1.3) * 1.6
        wz = z * 3.2 + sdf.noise3(x * 1.3, y * 1.3 + 9, z * 1.3) * 1.6
        v = abs(sdf.fbm(wx, wy, wz, 3))
        k = (1.0 - _ss(0.0, 0.03, v)) * 0.55
        r, g, b = r + (0.38 - r) * k, g + (0.38 - g) * k, b + (0.52 - b) * k
        # grime speckles
        sp = sdf.noise3(x * 22.0, y * 22.0, z * 22.0)
        if sp > 0.42:
            r, g, b = r * 0.72, g * 0.68, b * 0.66
        # cavities: darker and redder
        cav = 1.0 - a
        r, g, b = r + (0.36 - r) * cav * 0.6, g + (0.2 - g) * cav * 0.6, b + (0.18 - b) * cav * 0.6
        if m == 1:  # tooth
            gr = sdf.fbm(x * 30, y * 30, z * 30, 2)
            r, g, b = 0.84 + gr * 0.1, 0.8 + gr * 0.1, 0.66 + gr * 0.08
            r, g, b = r * (0.55 + 0.45 * a), g * (0.5 + 0.5 * a), b * (0.45 + 0.55 * a)
        elif m == 2:  # inside the cut
            r, g, b = 0.16 + 0.12 * f2, 0.03, 0.035
        elif m == 3:  # eye: milky, tiny pupil
            r, g, b = 0.72, 0.74, 0.68
            if is_head:
                ex = x - (0.19 if x > 0 else -0.19)
                ey = y - 0.62
                if ex * ex + ey * ey < 0.012 * 0.012 and z < -0.6:
                    r, g, b = 0.03, 0.03, 0.03
                elif ex * ex + ey * ey > 0.045 * 0.045:
                    r, g, b = 0.6, 0.38, 0.36  # bloodshot rim
        elif m == 4:  # sockets / nostrils
            r, g, b = 0.22, 0.1, 0.09
        elif m == 5:  # nails: thick, yellow-brown
            r, g, b = 0.48, 0.4, 0.26
        if is_head and m == 0:
            # the stretched "avatar face": black paint, cracked, dripping
            hx, hz = x - ax, z - az
            th = math.atan2(hx, -hz)
            paint = False
            for s in (-1.0, 1.0):
                dth = (th - s * eye_th) / 0.12
                dy = (y - eye_y) / 0.17
                if dth * dth + dy * dy < 1.0:
                    paint = True
                # drips under the eyes
                if abs(th - s * eye_th) < 0.1 and y < eye_y and y > eye_y - 0.5:
                    col = math.floor((th - s * eye_th) * 70.0)
                    ln = 0.12 + 0.3 * (0.5 + 0.5 * math.sin(col * 12.9898 + s * 4.1))
                    if y > eye_y - 0.17 - ln and (0.5 + 0.5 * math.sin(col * 78.233)) > 0.45:
                        w = abs(((th - s * eye_th) * 70.0) - col - 0.5)
                        if w < 0.32 * (1.0 - (eye_y - 0.17 - y) / (ln + 0.001)) + 0.1:
                            paint = True
            if abs(th) < s_thmax + 0.1:
                yc = s_y0 + s_curve * (1.0 - math.cos(th)) ** 1.25
                u = min(abs(th) / s_thmax, 1.0)
                hw = 0.075 * (1.0 - u ** 4) + 0.02
                if abs(y - yc) < hw:
                    paint = True
                # drips from the smile
                if y < yc:
                    col = math.floor(th * 55.0)
                    ln = 0.08 + 0.3 * (0.5 + 0.5 * math.sin(col * 43.17))
                    if (0.5 + 0.5 * math.sin(col * 91.7)) > 0.62 and y > yc - hw - ln:
                        w = abs(th * 55.0 - col - 0.5)
                        if w < 0.25:
                            paint = True
            if paint:
                crack = sdf.noise3(x * 40, y * 40, z * 40)
                if crack < 0.38:
                    pr, pg, pb = 0.025, 0.022, 0.024
                    r, g, b = pr, pg, pb
                else:
                    r, g, b = r * 0.55, g * 0.45, b * 0.45
        out[i, 0] = min(max(r, 0.0), 1.0)
        out[i, 1] = min(max(g, 0.0), 1.0)
        out[i, 2] = min(max(b, 0.0), 1.0)
    return out


# ------------------------------------------------------------------ pipeline


def mesh_from(ops, lo, hi, h, target_tris):
    t = time.time()
    arr = ops.array()
    n = np.ceil((np.asarray(hi) - np.asarray(lo)) / h).astype(int) + 1
    vol = sdf.eval_grid(arr, lo[0], lo[1], lo[2], h, n[0], n[1], n[2])
    verts, faces, _n, _v = marching_cubes(vol, 0.0, spacing=(h, h, h))
    verts = verts + np.asarray(lo)
    print(f"  grid {tuple(n)} -> {len(faces)} tris ({time.time() - t:.1f}s)")
    if len(faces) > target_tris:
        red = 1.0 - target_tris / len(faces)
        verts, faces = fast_simplification.simplify(verts.astype(np.float32), faces.astype(np.int64), target_reduction=red)
    # skimage already winds them counter-clockwise seen from outside (glTF / Roblox convention)
    print(f"  simplified -> {len(faces)} tris, {len(verts)} verts")
    return verts.astype(np.float64), faces.astype(np.int64)


def bake(ops, verts, faces, size, is_head, ao_step):
    arr = ops.array()
    nrm = sdf.normals_at(arr, verts, 0.004)
    vmap, idx, uvs = xatlas.parametrize(verts.astype(np.float32), faces.astype(np.uint32))
    V2 = verts[vmap]
    N2 = nrm[vmap]
    P, N, M = sdf.raster(uvs.astype(np.float64), idx.astype(np.int64), V2, N2, size)
    mask = M.astype(bool)
    pts = P[mask]
    nn = N[mask]
    ln = np.linalg.norm(nn, axis=1, keepdims=True) + 1e-9
    nn = nn / ln
    # sample material slightly inside the surface
    _d, mat = sdf.eval_points(arr, pts - nn * 0.004)
    ao = sdf.ao_at(arr, pts + nn * 0.002, nn, ao_step, 5)
    col = shade(pts, nn, mat.astype(np.int64), ao, is_head, EYE_TH, EYE_Y, SMILE_Y0, SMILE_CURVE, SMILE_THMAX,
                HEAD_AXIS[0], HEAD_AXIS[2])
    img = np.zeros((size, size, 3), np.float64)
    img[mask] = col
    img = sdf.dilate(img, mask, 10)
    return V2, N2, uvs, idx, img


def write_obj(path, name, V2, N2, uv, idx):
    base = os.path.splitext(path)[0]
    with open(base + ".mtl", "w") as f:
        f.write(f"newmtl {name}\nKd 1 1 1\nmap_Kd {os.path.basename(base)}.png\n")
    with open(path, "w") as f:
        f.write(f"mtllib {os.path.basename(base)}.mtl\no {name}\n")
        for p in V2:
            f.write(f"v {p[0]:.5f} {p[1]:.5f} {p[2]:.5f}\n")
        for t in uv:
            f.write(f"vt {t[0]:.5f} {t[1]:.5f}\n")
        for n in N2:
            f.write(f"vn {n[0]:.4f} {n[1]:.4f} {n[2]:.4f}\n")
        f.write(f"usemtl {name}\n")
        for a, b, c in idx + 1:
            f.write(f"f {a}/{a}/{a} {b}/{b}/{b} {c}/{c}/{c}\n")


def write_glb(path, name, V2, N2, uv, idx, png_bytes):
    pos = V2.astype(np.float32)
    nrm = N2.astype(np.float32)
    tex = np.stack([uv[:, 0], 1.0 - uv[:, 1]], 1).astype(np.float32)  # glTF: v down
    ind = idx.astype(np.uint32).reshape(-1)
    chunks = [pos.tobytes(), nrm.tobytes(), tex.tobytes(), ind.tobytes(), png_bytes]
    offs, blob = [], b""
    for c in chunks:
        offs.append(len(blob))
        blob += c
        blob += b"\0" * ((4 - len(blob) % 4) % 4)
    views = [{"buffer": 0, "byteOffset": offs[i], "byteLength": len(chunks[i])} for i in range(5)]
    views[0]["target"] = views[1]["target"] = views[2]["target"] = 34962
    views[3]["target"] = 34963
    gl = {
        "asset": {"version": "2.0", "generator": "skin-sculpt"},
        "scene": 0,
        "scenes": [{"nodes": [0]}],
        "nodes": [{"name": name, "mesh": 0}],
        "meshes": [{"name": name, "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, "indices": 3, "material": 0}]}],
        "materials": [{"name": name, "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicFactor": 0.0, "roughnessFactor": 0.55}}],
        "textures": [{"source": 0}],
        "images": [{"bufferView": 4, "mimeType": "image/png"}],
        "accessors": [
            {"bufferView": 0, "componentType": 5126, "count": len(pos), "type": "VEC3", "min": pos.min(0).tolist(), "max": pos.max(0).tolist()},
            {"bufferView": 1, "componentType": 5126, "count": len(nrm), "type": "VEC3"},
            {"bufferView": 2, "componentType": 5126, "count": len(tex), "type": "VEC2"},
            {"bufferView": 3, "componentType": 5125, "count": len(ind), "type": "SCALAR"},
        ],
        "bufferViews": views,
        "buffers": [{"byteLength": len(blob)}],
    }
    js = json.dumps(gl).encode()
    js += b" " * ((4 - len(js) % 4) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(blob)))
        f.write(struct.pack("<II", len(js), 0x4E4F534A) + js)
        f.write(struct.pack("<II", len(blob), 0x004E4942) + blob)


def write_bin(path, V2, N2, uv, idx):
    with open(path, "wb") as f:
        f.write(struct.pack("<ii", len(V2), idx.size))
        f.write(V2.astype("<f4").tobytes())
        f.write(N2.astype("<f4").tobytes())
        f.write(uv.astype("<f4").tobytes())
        f.write(idx.astype("<i4").reshape(-1).tobytes())


def export(out, name, ops, lo, hi, h, tris, tex, is_head, ao_step):
    print(name)
    verts, faces = mesh_from(ops, lo, hi, h, tris)
    V2, N2, uv, idx, img = bake(ops, verts, faces, tex, is_head, ao_step)
    im = Image.fromarray((np.clip(img, 0, 1) ** (1 / 1.0) * 255).astype(np.uint8))
    png = os.path.join(out, name + ".png")
    im.save(png)
    write_obj(os.path.join(out, name + ".obj"), name, V2, N2, uv, idx)
    write_glb(os.path.join(out, name + ".glb"), name, V2, N2, uv, idx, open(png, "rb").read())
    write_bin(os.path.join(out, name + ".bin"), V2, N2, uv, idx)
    print(f"  wrote {name}: {len(idx)} tris")


def main():
    out = sys.argv[1]
    which = sys.argv[2:] or ["head", "stand"]
    os.makedirs(out, exist_ok=True)
    fine = os.environ.get("FINE", "1") == "1"
    for w in which:
        if w == "head":
            base = head_ops(with_mouth=True)
            ops = head_ops(with_mouth=True)
            add_teeth(ops, head_ops(with_mouth=False))
            export(out, "OccupantHead", ops, (-0.66, -0.62, -0.82), (0.66, 1.28, 0.72), 0.016,  # the approved look: coarse enough that decimation keeps every tooth apart
                   19000, 1024, True, 0.02)
            del base
        else:
            P = POSES[w]
            ops = body_ops(P)
            export(out, "Occupant" + w.capitalize(), ops, (-2.1, -0.05, -7.3 if w == "reach" else -3.0),
                   (2.1, 9.7, 1.45), 0.022 if fine else 0.04, 19000, 1024, False, 0.05)
    json.dump({k: {kk: (vv.tolist() if isinstance(vv, np.ndarray) else ({a: b.tolist() for a, b in vv.items()} if isinstance(vv, dict) and all(isinstance(b, np.ndarray) for b in vv.values()) else vv)) for kk, vv in P.items()} for k, P in POSES.items()},
              open(os.path.join(out, "poses.json"), "w"), default=lambda o: o if not isinstance(o, np.ndarray) else o.tolist())


if __name__ == "__main__":
    main()
