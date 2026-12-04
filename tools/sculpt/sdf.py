"""Signed distance sculpting kernels (numba).

An object is a list of ops applied in order to a running distance d:
  union      d = smin(d, prim, k)            material taken from whichever is closer
  subtract   d = smax(d, -prim, k)           material of the cut where the cut wins
Primitives: sphere, round cone (tapered capsule), ellipsoid (rotated), round box (rotated),
and a curved "smile slit" in a head-local frame.
"""
import math

import numpy as np
from numba import njit, prange

SPHERE, CONE, ELLIPSOID, RBOX, SLIT = 0, 1, 2, 3, 4
UNION, SUBTRACT = 0, 1
NP = 24  # floats of parameters per op

# materials
SKIN, TOOTH, MOUTH, EYE, SOCKET, NAIL, GUM = 0, 1, 2, 3, 4, 5, 6


class Ops:
    def __init__(self):
        self.rows = []

    def _add(self, kind, mode, k, mat, params, lo, hi):
        row = np.zeros(NP + 10, np.float64)
        row[0] = kind
        row[1] = mode
        row[2] = k
        row[3] = mat
        row[4:10] = [lo[0], lo[1], lo[2], hi[0], hi[1], hi[2]]
        row[10 : 10 + len(params)] = params
        self.rows.append(row)

    def sphere(self, c, r, k=0.05, mat=SKIN, mode=UNION):
        c = np.asarray(c, float)
        m = r + k + 0.02
        self._add(SPHERE, mode, k, mat, [*c, r], c - m, c + m)

    def cone(self, a, b, ra, rb, k=0.05, mat=SKIN, mode=UNION):
        a = np.asarray(a, float)
        b = np.asarray(b, float)
        m = max(ra, rb) + k + 0.02
        self._add(CONE, mode, k, mat, [*a, *b, ra, rb], np.minimum(a, b) - m, np.maximum(a, b) + m)

    def chain(self, pts, radii, k=0.05, mat=SKIN, knob=0.0, knob_k=0.04):
        for i in range(len(pts) - 1):
            self.cone(pts[i], pts[i + 1], radii[i], radii[i + 1], k=k, mat=mat)
            if knob > 0 and 0 < i + 1 < len(pts) - 1:
                self.sphere(pts[i + 1], radii[i + 1] * knob, k=knob_k, mat=mat)

    def ellipsoid(self, c, radii, rot=None, k=0.05, mat=SKIN, mode=UNION):
        c = np.asarray(c, float)
        R = np.eye(3) if rot is None else np.asarray(rot, float)  # local -> world
        m = max(radii) + k + 0.02
        # params: center, radii, rotation rows (world->local)
        self._add(ELLIPSOID, mode, k, mat, [*c, *radii, *R.T.reshape(-1)], c - m, c + m)

    def rbox(self, c, half, rot=None, rad=0.01, k=0.01, mat=SKIN, mode=UNION):
        c = np.asarray(c, float)
        R = np.eye(3) if rot is None else np.asarray(rot, float)  # local -> world
        m = math.sqrt(sum(h * h for h in half)) + rad + k + 0.02
        self._add(RBOX, mode, k, mat, [*c, *half, *R.T.reshape(-1), rad], c - m, c + m)

    def slit(self, frame, theta_max, y0, curve, half_h, depth, radius, k=0.02, mat=MOUTH, mode=SUBTRACT):
        """frame: 4x4 head->world; the slit follows y = y0 + curve*(1-cos th)^1.25 around the head."""
        F = np.asarray(frame, float)
        inv = np.linalg.inv(F)
        R = inv[:3, :3]
        t = inv[:3, 3]
        c = F[:3, 3]
        m = radius + 0.4
        self._add(SLIT, mode, k, mat, [*R.reshape(-1), *t, theta_max, y0, curve, half_h, depth, radius], c - m, c + m)

    def array(self):
        return np.stack(self.rows) if self.rows else np.zeros((0, NP + 10))


def rot_x(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])


def rot_y(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])


def rot_z(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])


# ---------------------------------------------------------------- kernels


@njit(cache=True, fastmath=True)
def _smin(a, b, k):
    if k <= 0.0:
        return min(a, b)
    h = max(k - abs(a - b), 0.0) / k
    return min(a, b) - h * h * k * 0.25


@njit(cache=True, fastmath=True)
def _prim(op, x, y, z):
    kind = int(op[0])
    p = op[10:]
    if kind == 0:
        dx = x - p[0]
        dy = y - p[1]
        dz = z - p[2]
        return math.sqrt(dx * dx + dy * dy + dz * dz) - p[3]
    if kind == 1:
        # iq round cone between a and b
        ax, ay, az = p[0], p[1], p[2]
        bx, by, bz = p[3] - ax, p[4] - ay, p[5] - az
        r1, r2 = p[6], p[7]
        px, py, pz = x - ax, y - ay, z - az
        l2 = bx * bx + by * by + bz * bz
        if l2 < 1e-12:
            return math.sqrt(px * px + py * py + pz * pz) - r1
        rr = r1 - r2
        a2 = l2 - rr * rr
        il2 = 1.0 / l2
        yv = px * bx + py * by + pz * bz
        zv = yv - l2
        qx = px * l2 - bx * yv
        qy = py * l2 - by * yv
        qz = pz * l2 - bz * yv
        x2 = qx * qx + qy * qy + qz * qz
        y2 = yv * yv * l2
        z2 = zv * zv * l2
        k = (1.0 if rr >= 0 else -1.0) * rr * rr * x2
        sz = 1.0 if zv >= 0 else -1.0
        if sz * a2 * z2 > k:
            return math.sqrt(x2 + z2) * il2 - r2
        sy = 1.0 if yv >= 0 else -1.0
        if sy * a2 * y2 < k:
            return math.sqrt(x2 + y2) * il2 - r1
        return (math.sqrt(x2 * a2 * il2) + yv * rr) * il2 - r1
    if kind == 2:
        cx, cy, cz = x - p[0], y - p[1], z - p[2]
        lx = p[6] * cx + p[7] * cy + p[8] * cz
        ly = p[9] * cx + p[10] * cy + p[11] * cz
        lz = p[12] * cx + p[13] * cy + p[14] * cz
        rx, ry, rz = p[3], p[4], p[5]
        k0 = math.sqrt((lx / rx) ** 2 + (ly / ry) ** 2 + (lz / rz) ** 2)
        k1 = math.sqrt((lx / (rx * rx)) ** 2 + (ly / (ry * ry)) ** 2 + (lz / (rz * rz)) ** 2)
        if k1 < 1e-9:
            return -min(rx, min(ry, rz))
        return k0 * (k0 - 1.0) / k1
    if kind == 3:
        cx, cy, cz = x - p[0], y - p[1], z - p[2]
        lx = p[6] * cx + p[7] * cy + p[8] * cz
        ly = p[9] * cx + p[10] * cy + p[11] * cz
        lz = p[12] * cx + p[13] * cy + p[14] * cz
        rad = p[15]
        qx = abs(lx) - p[3] + rad
        qy = abs(ly) - p[4] + rad
        qz = abs(lz) - p[5] + rad
        ox, oy, oz = max(qx, 0.0), max(qy, 0.0), max(qz, 0.0)
        return math.sqrt(ox * ox + oy * oy + oz * oz) + min(max(qx, max(qy, qz)), 0.0) - rad
    if kind == 4:
        # head-local point
        lx = p[0] * x + p[1] * y + p[2] * z + p[9]
        ly = p[3] * x + p[4] * y + p[5] * z + p[10]
        lz = p[6] * x + p[7] * y + p[8] * z + p[11]
        thmax, y0, curve, hh, depth, radius = p[12], p[13], p[14], p[15], p[16], p[17]
        rho = math.sqrt(lx * lx + lz * lz)
        th = math.atan2(lx, -lz)
        u = min(abs(th) / thmax, 1.0)
        yc = y0 + curve * (1.0 - math.cos(th)) ** 1.25
        h = hh * (1.0 - u ** 4) + 0.004
        d1 = abs(ly - yc) - h
        d2 = (abs(th) - thmax) * max(rho, 0.05)
        d3 = (radius - depth) - rho
        return max(d1, max(d2, d3))
    return 1e9


@njit(cache=True, fastmath=True)
def eval_point(ops, x, y, z):
    d = 1e9
    mat = 0
    for i in range(ops.shape[0]):
        op = ops[i]
        if x < op[4] or y < op[5] or z < op[6] or x > op[7] or y > op[8] or z > op[9]:
            continue
        dp = _prim(op, x, y, z)
        k = op[2]
        if int(op[1]) == 0:
            if dp < d:
                mat = int(op[3])
            d = _smin(d, dp, k)
        else:
            nd = -_smin(-d, dp, k)
            if -dp > d - 0.003:
                mat = int(op[3])
            d = nd
    if d > 1e8:
        d = 1.0
    return d, mat


@njit(parallel=True, cache=True, fastmath=True)
def eval_grid(ops, ox, oy, oz, h, nx, ny, nz):
    out = np.empty((nx, ny, nz), np.float32)
    for i in prange(nx):
        x = ox + i * h
        for j in range(ny):
            y = oy + j * h
            for k in range(nz):
                d, _m = eval_point(ops, x, y, oz + k * h)
                out[i, j, k] = d
    return out


@njit(parallel=True, cache=True, fastmath=True)
def eval_points(ops, pts):
    n = pts.shape[0]
    d = np.empty(n, np.float64)
    m = np.empty(n, np.int32)
    for i in prange(n):
        dd, mm = eval_point(ops, pts[i, 0], pts[i, 1], pts[i, 2])
        d[i] = dd
        m[i] = mm
    return d, m


@njit(parallel=True, cache=True, fastmath=True)
def normals_at(ops, pts, e):
    n = pts.shape[0]
    out = np.empty((n, 3), np.float64)
    for i in prange(n):
        x, y, z = pts[i, 0], pts[i, 1], pts[i, 2]
        gx = eval_point(ops, x + e, y, z)[0] - eval_point(ops, x - e, y, z)[0]
        gy = eval_point(ops, x, y + e, z)[0] - eval_point(ops, x, y - e, z)[0]
        gz = eval_point(ops, x, y, z + e)[0] - eval_point(ops, x, y, z - e)[0]
        l = math.sqrt(gx * gx + gy * gy + gz * gz) + 1e-12
        out[i, 0] = gx / l
        out[i, 1] = gy / l
        out[i, 2] = gz / l
    return out


@njit(parallel=True, cache=True, fastmath=True)
def ao_at(ops, pts, nrm, step, count):
    n = pts.shape[0]
    out = np.empty(n, np.float64)
    for i in prange(n):
        occ = 0.0
        w = 1.0
        for s in range(1, count + 1):
            h = step * s
            d = eval_point(ops, pts[i, 0] + nrm[i, 0] * h, pts[i, 1] + nrm[i, 1] * h, pts[i, 2] + nrm[i, 2] * h)[0]
            occ += (h - d) * w
            w *= 0.6
        out[i] = min(max(1.0 - 2.2 * occ / (step * count), 0.0), 1.0)
    return out


# ---------------------------------------------------------------- noise


@njit(cache=True, fastmath=True)
def _hash3(ix, iy, iz):
    h = (ix * 374761393 + iy * 668265263 + iz * 1274126177) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    return (h ^ (h >> 16)) & 0xFFFFFFFF


@njit(cache=True, fastmath=True)
def _grad(h, x, y, z):
    g = h & 15
    u = x if g < 8 else y
    v = y if g < 4 else (x if (g == 12 or g == 14) else z)
    return (u if (g & 1) == 0 else -u) + (v if (g & 2) == 0 else -v)


@njit(cache=True, fastmath=True)
def noise3(x, y, z):
    ix, iy, iz = math.floor(x), math.floor(y), math.floor(z)
    fx, fy, fz = x - ix, y - iy, z - iz
    ux = fx * fx * fx * (fx * (fx * 6 - 15) + 10)
    uy = fy * fy * fy * (fy * (fy * 6 - 15) + 10)
    uz = fz * fz * fz * (fz * (fz * 6 - 15) + 10)
    ix, iy, iz = int(ix), int(iy), int(iz)
    n000 = _grad(_hash3(ix, iy, iz), fx, fy, fz)
    n100 = _grad(_hash3(ix + 1, iy, iz), fx - 1, fy, fz)
    n010 = _grad(_hash3(ix, iy + 1, iz), fx, fy - 1, fz)
    n110 = _grad(_hash3(ix + 1, iy + 1, iz), fx - 1, fy - 1, fz)
    n001 = _grad(_hash3(ix, iy, iz + 1), fx, fy, fz - 1)
    n101 = _grad(_hash3(ix + 1, iy, iz + 1), fx - 1, fy, fz - 1)
    n011 = _grad(_hash3(ix, iy + 1, iz + 1), fx, fy - 1, fz - 1)
    n111 = _grad(_hash3(ix + 1, iy + 1, iz + 1), fx - 1, fy - 1, fz - 1)
    nx00 = n000 + ux * (n100 - n000)
    nx10 = n010 + ux * (n110 - n010)
    nx01 = n001 + ux * (n101 - n001)
    nx11 = n011 + ux * (n111 - n011)
    nxy0 = nx00 + uy * (nx10 - nx00)
    nxy1 = nx01 + uy * (nx11 - nx01)
    return (nxy0 + uz * (nxy1 - nxy0)) * 0.7


@njit(cache=True, fastmath=True)
def fbm(x, y, z, octaves):
    s = 0.0
    a = 0.5
    f = 1.0
    for _ in range(octaves):
        s += a * noise3(x * f, y * f, z * f)
        f *= 2.03
        a *= 0.5
    return s


# ---------------------------------------------------------------- texture baking


@njit(cache=True)
def raster(uv, tri, pos, nrm, size):
    """Rasterise UV triangles: per-texel interpolated position/normal, plus coverage mask."""
    P = np.zeros((size, size, 3), np.float64)
    N = np.zeros((size, size, 3), np.float64)
    M = np.zeros((size, size), np.uint8)
    for t in range(tri.shape[0]):
        a, b, c = tri[t, 0], tri[t, 1], tri[t, 2]
        ax, ay = uv[a, 0] * size, (1.0 - uv[a, 1]) * size
        bx, by = uv[b, 0] * size, (1.0 - uv[b, 1]) * size
        cx, cy = uv[c, 0] * size, (1.0 - uv[c, 1]) * size
        minx = max(int(math.floor(min(ax, min(bx, cx)))) - 1, 0)
        maxx = min(int(math.ceil(max(ax, max(bx, cx)))) + 1, size - 1)
        miny = max(int(math.floor(min(ay, min(by, cy)))) - 1, 0)
        maxy = min(int(math.ceil(max(ay, max(by, cy)))) + 1, size - 1)
        den = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
        if abs(den) < 1e-12:
            continue
        for py in range(miny, maxy + 1):
            for px in range(minx, maxx + 1):
                sx, sy = px + 0.5, py + 0.5
                w0 = ((by - cy) * (sx - cx) + (cx - bx) * (sy - cy)) / den
                w1 = ((cy - ay) * (sx - cx) + (ax - cx) * (sy - cy)) / den
                w2 = 1.0 - w0 - w1
                e = -0.02
                if w0 >= e and w1 >= e and w2 >= e:
                    for q in range(3):
                        P[py, px, q] = w0 * pos[a, q] + w1 * pos[b, q] + w2 * pos[c, q]
                        N[py, px, q] = w0 * nrm[a, q] + w1 * nrm[b, q] + w2 * nrm[c, q]
                    M[py, px] = 1
    return P, N, M


def dilate(img, mask, iters=12):
    img = img.copy()
    mask = mask.astype(bool).copy()
    h, w = mask.shape
    for _ in range(iters):
        acc = np.zeros_like(img)
        cnt = np.zeros((h, w), np.float64)
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (1, 1), (-1, 1), (1, -1)):
            m = np.roll(np.roll(mask, dy, 0), dx, 1)
            v = np.roll(np.roll(img, dy, 0), dx, 1)
            acc += v * m[..., None]
            cnt += m
        grow = (~mask) & (cnt > 0)
        img[grow] = acc[grow] / cnt[grow][:, None]
        mask |= grow
    return img
