#!/usr/bin/env python3
"""First half of the canyon bake: terrain maps, cliffs, far relief and item places.

Run: python3 tools/bake_canyon.py <dem.tif or dem.npy> <work folder>, then tools/bake_canyon.gd.
The elevation is the USGS 3DEP 1 m model of Canyon de Chelly (public domain), tile
USGS_1M_12_x64y400_AZ_NavajoNation_D22. Needs numpy, and Pillow to read the TIFF.
"""
import json
import pathlib
import re
import sys

import numpy as np

SIZE, HALF, ORIGIN = 1024, 512, -511.5
# Pixel of the elevation model at the centre of the map, and height of the valley floor.
CENTRE, FLOOR = (3000, 8525), 1784.0
SRC, OUT = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
OUT.mkdir(parents=True, exist_ok=True)
rng = np.random.default_rng(4207)
# Obstacles repeated along each circuit, as PROFILES in bake_world.gd.
PROFILES = [
    dict(period=176.0, ramp=(52, 65, 71, 1.9), hump=(92, 112, 1.2), whoops=(134, 162, 0.28)),
    dict(period=112.0, ramp=(34, 43, 48, 1.3), hump=(62, 74, 0.8), whoops=(84, 105, 0.28)),
]


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def blur(a, s):
    r = int(3 * s + 1)
    k = np.exp(-0.5 * (np.arange(-r, r + 1) / s) ** 2)
    k /= k.sum()
    for ax in (0, 1):
        p = np.pad(a, [(r, r) if i == ax else (0, 0) for i in (0, 1)], mode="edge")
        n = p.shape[ax]
        m = 1 << int(np.ceil(np.log2(n + len(k))))
        shape = [1, 1]
        shape[ax] = -1
        f = np.fft.irfft(np.fft.rfft(p, m, axis=ax) * np.fft.rfft(k, m).reshape(shape), m, axis=ax)
        a = np.take(f, np.arange(2 * r, n), axis=ax)
    return a.astype(np.float32)


class Noise:
    """Smooth value noise on a wrapping lattice, -1 to 1."""

    def __init__(self, dims, seed, n=64):
        self.n = n
        self.t = np.random.default_rng(seed).uniform(-1, 1, (n,) * dims).astype(np.float32)

    def __call__(self, *p):
        i = [np.floor(q).astype(np.int32) for q in p]
        f = [(q - k) for q, k in zip(p, i)]
        f = [q * q * (3 - 2 * q) for q in f]
        out = 0.0
        for c in range(1 << len(p)):
            w, at = 1.0, []
            for d in range(len(p)):
                b = c >> d & 1
                w = w * (f[d] if b else 1 - f[d])
                at.append((i[d] + b) % self.n)
            out = out + w * self.t[tuple(at)]
        return out


def bilinear(a, x, z):
    """Value of a map-sized array at world places."""
    fx, fz = np.clip(x - ORIGIN, 0, SIZE - 1.001), np.clip(z - ORIGIN, 0, SIZE - 1.001)
    i, j = fx.astype(np.int32), fz.astype(np.int32)
    fx, fz = fx - i, fz - j
    return (a[j, i] * (1 - fx) + a[j, i + 1] * fx) * (1 - fz) + (a[j + 1, i] * (1 - fx) + a[j + 1, i + 1] * fx) * fz


if SRC.suffix == ".npy":
    dem = np.load(SRC, mmap_mode="r")
else:
    from PIL import Image
    Image.MAX_IMAGE_PIXELS = None
    dem = np.array(Image.open(SRC), dtype=np.float32)
cr, cc = CENTRE
real = np.array(dem[cr - HALF:cr + HALF, cc - HALF:cc + HALF]) - FLOOR
X, Z = np.meshgrid(np.arange(SIZE) + ORIGIN, np.arange(SIZE) + ORIGIN)
H = real.copy()

# --- Circuits ------------------------------------------------------------------
text = (pathlib.Path(__file__).parent.parent / "scripts/world_data.gd").read_text(encoding="utf-8")
circuits = [np.array(re.findall(r"Vector2\(([-\d.]+), ([-\d.]+)\)", b), float)
            for b in re.findall(r'"map": "canyon", "gates": \[(.*?)\]\}', text, re.S)]
dist = np.full((SIZE, SIZE), 99.0, np.float32)
bump = np.zeros_like(dist)
grade = np.zeros_like(dist)


def profile(run, f, length):
    run = run * round(length / f["period"]) * f["period"] / length
    lap = run % f["period"]
    a, b, c, h = f["ramp"]
    d, e, g = f["hump"]
    i, j, k = f["whoops"]
    if a < lap < c:
        return h * (step(a, b, lap) if lap < b else 1 - step(b, c, lap))
    if d < lap < e:
        return g * np.sin((lap - d) / (e - d) * np.pi)
    if i < lap < j:
        return k * (0.5 - 0.5 * np.cos((lap - i) / 7.0 * 2 * np.pi))
    return 0.0


for c, g in enumerate(circuits):
    pts = []
    for k in range(len(g)):
        a, b, pre, post = g[k], g[(k + 1) % len(g)], g[k - 1], g[(k + 2) % len(g)]
        t = np.linspace(0, 1, int(np.hypot(*(b - a)) * 2), endpoint=False)[:, None]
        pts.append(0.5 * (2 * a + (b - pre) * t + (2 * pre - 5 * a + 4 * b - post) * t ** 2 + (3 * a - pre - 3 * b + post) * t ** 3))
    pts = np.concatenate(pts)
    seg = np.hypot(*(np.roll(pts, -1, 0) - pts).T)
    run = np.concatenate([[0], np.cumsum(seg)[:-1]])
    length = seg.sum()
    # The track follows the valley, without the small steps of the banks.
    raw = bilinear(real, pts[:, 0], pts[:, 1])
    w = np.exp(-0.5 * (np.arange(-60, 61) / 18.0) ** 2)
    line = np.convolve(np.concatenate([raw[-60:], raw, raw[:60]]), w / w.sum(), "valid")
    print(f"circuit {c}: {length:.0f} m, height {line.min():.1f} to {line.max():.1f}, steepest {np.abs(np.gradient(line) / np.maximum(seg, .1)).max():.2f}, cut {np.abs(line - raw).max():.1f} m")
    for p, r, y in zip(pts, run, line):
        i0, j0 = int(p[0] - ORIGIN), int(p[1] - ORIGIN)
        s = np.s_[max(j0 - 24, 0):j0 + 25, max(i0 - 24, 0):i0 + 25]
        d = np.hypot(X[s] - p[0], Z[s] - p[1])
        near = d < dist[s]
        dist[s] = np.where(near, d, dist[s])
        bump[s] = np.where(near, profile(r, PROFILES[c], length), bump[s])
        grade[s] = np.where(near, y, grade[s])
H = H + (blur(grade, 1.2) - H) * (1 - step(3.5, 16.0, dist)) * (dist < 24)
near = dist < 9
H += near * (bump * (1 - step(2.2, 5.0, dist)) + 0.35 * step(2.4, 3.6, dist) * (1 - step(3.6, 6.5, dist)))
trail = 1 - step(2.3, 5.5, dist)

# --- Ground --------------------------------------------------------------------
n2 = [Noise(2, 10 + k) for k in range(6)]
fbm = lambda s, k: (n2[k](X / s, Z / s) + 0.5 * n2[k](X / s * 2 + 7, Z / s * 2) + 0.25 * n2[k](X / s * 4, Z / s * 4 + 3)) / 1.75
smooth = blur(real, 2.0)
gz, gx = np.gradient(smooth)
slope = np.degrees(np.arctan(np.hypot(gx, gz)))
# The wash: low ground cut into the flat valley floor.
flat = (1 - step(9, 20, blur(slope, 6))) * (blur(real, 12) < 30)
wash = np.clip(step(0.35, 1.3, blur(real, 28) - blur(real, 1.5)) * flat, 0, 1)
wash = step(0.25, 0.7, blur(wash, 1.5))

# Pool in the wash, close to the start of the first circuit.
box = np.s_[300:420, 230:380]
score = np.where(dist > 22, blur(wash, 6), 0)[box]
pj, pi = np.unravel_index(score.argmax(), score.shape)
pj, pi = pj + 300, pi + 230
px, pz = X[pj, pi], Z[pj, pi]
pd = np.hypot(X - px, Z - pz) + fbm(9, 0) * 3
level = float(np.percentile(real[np.hypot(X - px, Z - pz) < 9], 30))
H = np.where(pd < 24, np.minimum(H, H + (level + 0.35 - H) * (1 - step(12, 24, pd))), H)
H -= 1.5 * (1 - step(3, 13, pd))
print("pool", px, pz, level)

patch, fine = fbm(26, 1), fbm(7, 2)
rock = step(30, 42, slope)
bare = step(0.05, 0.5, patch + 0.3 * fine)
grass = np.clip((0.42 + 0.5 * fbm(60, 3)) * (1 - 0.85 * bare), 0, 1) * flat + 0.16 * (1 - flat) * (1 - rock)
grass *= (1 - trail) * (1 - wash) * (1 - rock)
shore = (1 - step(0.12, 0.42, H - level + fine * 0.15)) * (1 - step(16, 24, pd))
grass = np.maximum(grass, 0.8 * (1 - step(14, 24, pd))) * (1 - shore) * (1 - trail)
mud = np.clip(np.maximum(shore * 0.9, wash * step(-0.1, 0.3, fbm(33, 4)) * 0.62), 0, 1)
mud = np.maximum(mud, step(0.15, 0.5, fbm(48, 5)) * (1 - step(1.4, 4.2, dist)) * step(0, 0.5, 0.6 - bump) * 0.8)

# Share of the sky each place sees, from the horizon in 16 directions.
M = 448
wide = np.array(dem[cr - HALF - M:cr + HALF + M:4, cc - HALF - M:cc + HALF + M:4]) - FLOOR
sky = np.zeros_like(wide)
for a in np.arange(16) * np.pi / 8:
    best = np.zeros_like(wide)
    for r in np.unique((1.35 ** np.arange(3, 16)).astype(int)):
        q = np.roll(wide, (int(round(-np.sin(a) * r)), int(round(-np.cos(a) * r))), (0, 1))
        best = np.maximum(best, (q - wide) / (4.0 * r))
    sky += 1 - best / np.sqrt(1 + best * best)
sky /= 16
sky = np.kron(sky, np.ones((4, 4), np.float32))[M:-M, M:-M]
sky = blur(sky, 3)

# --- Cliffs --------------------------------------------------------------------
up = blur(real, 4.0)
gz, gx = np.gradient(up)
gl = np.maximum(np.hypot(gx, gz), 1e-4)
ux, uz = gx / gl, gz / gl
wall = np.degrees(np.arctan(np.hypot(*np.gradient(blur(real, 1.2)))))
wall = np.clip(blur((wall > 54).astype(np.float32), 2.6) * 2.4, 0, 1)
wall = wall * step(6, 14, dist)
# Beds of the sandstone: hard ones stand out, soft ones are worn back.
beds = [0.0]
while beds[-1] < 420:
    beds.append(beds[-1] + rng.choice([1.6, 2.5, 4.0, 7.0, 12.0], p=[.22, .26, .24, .18, .10]) * rng.uniform(0.8, 1.2))
beds, hard = np.array(beds), rng.uniform(0, 1, len(beds)) ** 1.3
n3, n3b, nj = Noise(3, 31), Noise(3, 32), Noise(2, 33)


def carve(x, y, z):
    """How far the rock stands out of the measured surface, in metres."""
    lift = y + 60 + 2.5 * nj(x / 90, z / 90) + 0.03 * (x - z)
    k = np.clip(np.searchsorted(beds, lift) - 1, 0, len(beds) - 2)
    t = (lift - beds[k]) / (beds[k + 1] - beds[k])
    bed = hard[k] * step(0, 0.10, t) * (1 - 0.35 * step(0.75, 1.0, t))
    warp = 3 * nj(z / 23 + 9, y / 31)
    joint = np.abs(nj((x + warp) / 7.5, (z + warp) / 7.5))
    crack = 1 - step(0.02, 0.16, joint)
    block = np.round(1.5 * nj(x / 13 + 5, z / 13 + np.floor(lift / 17))) / 1.5
    return 1.5 + 1.5 * bed + 1.0 * block + 1.3 * n3(x / 17, y / 26, z / 17) + 0.45 * n3b(x / 5, y / 6, z / 5) - 1.2 * crack


def shell(x0, z0, w, dx, dy, y0, y1):
    """Surface nets over one tile: vertices, faces."""
    xs = np.arange(x0 - dx, x0 + w + 1.5 * dx, dx)
    zs = np.arange(z0 - dx, z0 + w + 1.5 * dx, dx)
    ys = np.arange(y0, y1 + dy, dy)
    gx_, gz_ = np.meshgrid(xs, zs, indexing="ij")
    m = bilinear(wall, gx_, gz_)
    if m.max() < 0.02:
        return None
    a, b = bilinear(ux, gx_, gz_), bilinear(uz, gx_, gz_)
    d = np.empty((len(xs), len(ys), len(zs)), np.float32)
    for k, y in enumerate(ys):
        s = m * np.maximum(carve(gx_, np.full_like(gx_, y), gz_), 0.35)
        d[:, k] = bilinear(H, gx_ + a * s, gz_ + b * s) - 3.0 * (1 - step(0.05, 0.5, m)) - y
    # A steep height difference is not a distance: tame it, so that edges cross in the right place.
    d = np.clip(d, -40, 40)
    inside = d > 0
    n = np.array(d.shape) - 1
    count = np.zeros(n, np.float32)
    total = np.zeros((*n, 3), np.float32)
    corners = [(i, j, k) for i in (0, 1) for j in (0, 1) for k in (0, 1)]
    cut = lambda c: d[c[0]:c[0] + n[0], c[1]:c[1] + n[1], c[2]:c[2] + n[2]]
    for p in corners:
        for ax in range(3):
            if p[ax]:
                continue
            q = tuple(v + (i == ax) for i, v in enumerate(p))
            u, v = cut(p), cut(q)
            on = (u > 0) != (v > 0)
            t = np.where(on, u / np.where(on, u - v, 1), 0)
            count += on
            for i in range(3):
                total[..., i] += on * (p[i] + (t if i == ax else 0))
    used = count > 0
    ids = np.full(n, -1, np.int64)
    ids[used] = np.arange(used.sum())
    at = np.argwhere(used) + total[used] / count[used][:, None]
    v = np.stack([xs[0] + at[:, 0] * dx, ys[0] + at[:, 1] * dy, zs[0] + at[:, 2] * dx], 1).astype(np.float32)
    faces = []
    for ax in range(3):
        o1, o2 = (ax + 1) % 3, (ax + 2) % 3
        lo = [slice(1, n[i]) for i in range(3)]
        lo[ax] = slice(0, n[ax])
        hi = list(lo)
        hi[ax] = slice(1, n[ax] + 1)
        u, w_ = inside[tuple(lo)], inside[tuple(hi)]
        e = np.argwhere(u != w_)
        if not len(e):
            continue
        flip = u[tuple(e.T)]
        base = e.copy()
        base[:, o1] += 1
        base[:, o2] += 1
        # Cells of the inner square only: neighbours draw theirs.
        def cell(a_, b_):
            c = base.copy()
            c[:, o1] -= a_
            c[:, o2] -= b_
            return ids[tuple(c.T)]
        q = np.stack([cell(1, 1), cell(0, 1), cell(0, 0), cell(1, 0)], 1)
        own = np.ones(len(q), bool)
        for i in (0, 2):
            own &= (base[:, i] >= 1 + (i != ax)) & (base[:, i] <= n[i] - 1 - (i == ax))
        q, f = q[own], flip[own]
        q[f] = q[f][:, ::-1]
        faces.append(np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]]))
    if not faces:
        return None
    f = np.concatenate(faces)
    # Faces outside the walls lie under the ground.
    keep = bilinear(wall, v[f].mean(1)[:, 0], v[f].mean(1)[:, 2]) > 0.06
    return v, f[keep]


low, high = blur(np.minimum(real, blur(real, 40)), 30), blur(np.maximum(real, blur(real, 40)), 20)
tiles, tris = [], 0
TILE = 128
for tz in range(-512, 512, TILE):
    for tx in range(-512, 512, TILE):
        s = np.s_[tz + HALF:tz + HALF + TILE, tx + HALF:tx + HALF + TILE]
        w = wall[s] > 0.05
        if not w.any():
            continue
        got = shell(max(tx, -504), max(tz, -504), TILE if tx > -512 and tz > -512 else TILE - 8, 2.0, 1.6, float(real[s][w].min()) - 8, float(real[s][w].max()) + 8)
        if got is None or not len(got[1]):
            continue
        v, f = got
        nor = np.zeros_like(v)
        fn = np.cross(v[f[:, 2]] - v[f[:, 0]], v[f[:, 1]] - v[f[:, 0]])
        for k in range(3):
            np.add.at(nor, f[:, k], fn)
        nor /= np.maximum(np.linalg.norm(nor, axis=1, keepdims=True), 1e-6)
        used = np.unique(f)
        back = np.zeros(len(v), np.int64)
        back[used] = np.arange(len(used))
        v, nor, f = v[used], nor[used], back[f]
        rise = np.clip((v[:, 1] - bilinear(low, v[:, 0], v[:, 2])) / np.maximum(bilinear(high, v[:, 0], v[:, 2]) - bilinear(low, v[:, 0], v[:, 2]), 20), 0, 1)
        out = carve(*v.T)
        ao = np.clip((0.45 + 0.4 * rise) * (0.72 + 0.16 * out) * (0.8 + 0.3 * nor[:, 1]), 0.12, 1)
        name = f"cliff_{len(tiles)}"
        np.concatenate([v, nor, ao[:, None]], 1).astype("<f4").tofile(OUT / f"{name}.v")
        f.astype("<i4").tofile(OUT / f"{name}.i")
        tiles.append(name)
        tris += len(f)
print("cliffs", len(tiles), "tiles", tris, "triangles")

# The height map steps back behind the walls, so that its coarse levels never show in front.
low = H.copy()
for _ in range(3):
    p = np.pad(low, 1, mode="edge")
    low = np.min([p[1:-1, 1:-1], p[:-2, 1:-1], p[2:, 1:-1], p[1:-1, :-2], p[1:-1, 2:]], axis=0)
H = H - (H - low) * step(0.35, 0.8, wall)

# --- Far relief ------------------------------------------------------------------
# The model stops 1.5 km to the east: mirrored beyond.
rows = lambda r: np.abs(np.where(r >= dem.shape[0], 2 * dem.shape[0] - 2 - r, r))


def far(half, cell, hole, sink, name):
    c = np.arange(-half, half + 1, cell)
    x, z = np.meshgrid(c, c)
    sub = np.array(dem[np.ix_(rows(cr + c), rows(cc + c))], np.float32) - FLOOR
    e = cell
    dz_, dx_ = np.gradient(sub, e)
    nor = np.stack([-dx_, np.ones_like(sub), -dz_], -1)
    nor /= np.linalg.norm(nor, axis=-1, keepdims=True)
    edge = np.maximum(np.abs(x), np.abs(z))
    y = sub - np.where(edge < hole + 2 * cell, sink, 0)
    ao = np.clip(1 - 0.012 * np.maximum(blur(sub, 60 / cell) - sub, 0), 0.35, 1)
    n = len(c)
    q = np.arange(n * n).reshape(n, n)[:-1, :-1]
    mid = np.maximum(np.abs(x[:-1, :-1] + cell / 2), np.abs(z[:-1, :-1] + cell / 2)) > hole
    q = q[mid]
    f = np.concatenate([np.stack([q, q + 1, q + n], 1), np.stack([q + n, q + 1, q + n + 1], 1)])
    np.concatenate([np.stack([x, y, z], -1), nor, ao[..., None]], -1).reshape(-1, 7).astype("<f4").tofile(OUT / f"{name}.v")
    f.astype("<i4").tofile(OUT / f"{name}.i")
    print(name, len(f), "triangles")
    return x, z, sub, np.degrees(np.arccos(nor[..., 1]))


ring = far(1500, 6, 504, 0.6, "far_0")
far(5000, 50, 1450, 9.0, "far_1")

# --- Items -------------------------------------------------------------------------
items = {}


def put(kind, x, z, scale, variant, sink=0.0, tilt=0.0, y=None):
    n = len(x)
    y = bilinear(H, x, z) if y is None else y
    a = np.stack([x, y - sink * scale, z, rng.uniform(0, 2 * np.pi, n), scale, rng.normal(0, 1, n) * tilt, rng.normal(0, 1, n) * tilt, variant], 1)
    items[kind] = np.concatenate([items[kind], a]) if kind in items else a


def draw(n, reach=503):
    return rng.uniform(-reach, reach, n), rng.uniform(-reach, reach, n)


def spaced(x, z, r):
    """Drops places closer than r to an earlier one."""
    seen, keep = {}, np.zeros(len(x), bool)
    for k, (a, b) in enumerate(zip(x, z)):
        c = (int(a // r), int(b // r))
        if all((a - p) ** 2 + (b - q) ** 2 > r * r for i in (-1, 0, 1) for j in (-1, 0, 1) for p, q in seen.get((c[0] + i, c[1] + j), ())):
            seen.setdefault(c, []).append((a, b))
            keep[k] = True
    return keep


at = lambda a, x, z: bilinear(a, x, z)
clear = lambda x, z, d: (at(dist, x, z) > d) & (np.hypot(x - px, z - pz) > 17) & (np.hypot(x + 218, z + 40) > 9)
# Junipers and pinyons: slopes, terraces and the rim, few on the open floor.
x, z = draw(60000)
s = at(slope, x, z)
chance = np.where(s < 34, 0.10 + 0.55 * step(4, 16, s), 0.10 * (s < 44)) * (0.35 + 0.65 * step(-0.35, 0.25, at(patch, x, z)))
k = (rng.random(len(x)) < chance) & clear(x, z, 7) & (at(wash, x, z) < 0.2) & (at(wall, x, z) < 0.1)
x, z = x[k], z[k]
k = spaced(x, z, 4.2)
x, z = x[k], z[k]
put("juniper", x, z, rng.uniform(0.6, 1.25, len(x)), rng.integers(0, 3, len(x)), 0.05, 0.04)
shade = 1 - sky
for a, b in zip(x, z):
    i, j = int(a - ORIGIN), int(b - ORIGIN)
    t = np.s_[max(j - 3, 0):j + 4, max(i - 3, 0):i + 4]
    d = np.hypot(X[t] - a, Z[t] - b)
    shade[t] = 1 - (1 - shade[t]) * (1 - 0.6 * (1 - step(0.8, 3.0, d)))
# Cottonwoods along the wash.
x, z = draw(60000)
bank = at(blur(wash, 9), x, z)
k = (bank > 0.10) & (at(wash, x, z) < 0.15) & (rng.random(len(x)) < 0.35) & clear(x, z, 8) & (at(fbm(70, 0), x, z) > -0.05)
x, z = x[k], z[k]
k = spaced(x, z, 9.0)
x, z = x[k], z[k]
put("cottonwood", x, z, rng.uniform(0.7, 1.2, len(x)), rng.integers(0, 2, len(x)), 0.05, 0.03)
# Sagebrush.
x, z = draw(90000)
k = (at(slope, x, z) < 30) & clear(x, z, 4.5) & (at(wash, x, z) < 0.3) & (rng.random(len(x)) < 0.06 + 0.5 * step(-0.05, 0.4, at(patch, z, x)))
put("sage", x[k], z[k], rng.uniform(0.45, 1.0, k.sum()), rng.integers(0, 3, k.sum()), 0.0, 0.05)
# Talus: blocks fallen from the walls, thinning out downhill.
x, z = draw(120000)
fall = at(blur(wall, 16), x, z)
k = (rng.random(len(x)) < 0.02 + 1.3 * fall) & (at(wall, x, z) < 0.25) & (at(slope, x, z) < 50) & clear(x, z, 7) & (at(real, x, z) < 235)
x, z, fall = x[k], z[k], fall[k]
big = rng.pareto(2.2, len(x)) * 0.5 + 0.35
big = np.minimum(big, 5.5)
k = big > 1.3
put("boulder", x[k], z[k], big[k], rng.integers(0, 3, k.sum()), 0.3, 0.3)
put("rubble", x[~k], z[~k], big[~k], rng.integers(0, 3, (~k).sum()), 0.25, 0.4)
x, z = draw(60000)
k = (rng.random(len(x)) < 0.05 + 0.5 * at(wash, x, z) + 0.25 * at(step(12, 25, slope), x, z)) & (at(dist, x, z) > 2.5) & (at(slope, x, z) < 45)
put("stone", x[k], z[k], rng.uniform(0.6, 2.4, k.sum()), rng.integers(0, 5, k.sum()), 0.01, 0.3)
# Woodland beyond the map.
fx, fz, fh, fs = ring
p = rng.integers(0, fx.size, 30000)
edge = np.maximum(np.abs(fx.flat[p]), np.abs(fz.flat[p]))
k = (edge > 512) & (fs.flat[p] < 36) & (rng.random(len(p)) < 0.75)
p = p[k]
put("juniper_far", fx.flat[p] + rng.uniform(-3, 3, len(p)), fz.flat[p] + rng.uniform(-3, 3, len(p)), rng.uniform(0.8, 1.4, len(p)), rng.integers(0, 3, len(p)), 0.15, 0.0, fh.flat[p])
for k, a in items.items():
    a.astype("<f4").tofile(OUT / f"items_{k}.bin")
    print("  ", k, len(a))

byte = lambda a: (np.clip(a, 0, 1) * 255).astype(np.uint8)
H.astype("<f4").tofile(OUT / "height.bin")
np.stack([byte(grass), byte(np.maximum(bare, rock)), byte(shade), byte(np.maximum(trail * 0.85, wash))], -1).tofile(OUT / "mask.bin")
byte(mud).tofile(OUT / "mud.bin")
(OUT / "canyon.json").write_text(json.dumps({"tiles": tiles, "items": list(items), "pond": [float(px), level, float(pz), 14.0]}))
