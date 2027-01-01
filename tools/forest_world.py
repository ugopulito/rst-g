"""Fourth step of the forest: relief, stream, circuits and the place of everything.

Run: python3 tools/forest_world.py <work folder>, then tools/bake_forest.gd.
"""
import json
import pathlib
import sys

import numpy as np

from bake_common import ORIGIN, SIZE, Noise, X, Z, bilinear, blur, dig, spaced, step

OUT = pathlib.Path(sys.argv[1])
rng = np.random.default_rng(77)
RUINS = (60.0, -312.0)
PROFILES = [
    dict(period=150.0, ramp=(44, 56, 62, 1.5), hump=(82, 98, 0.9), whoops=(116, 137, 0.24)),
    dict(period=120.0, ramp=(36, 47, 53, 1.3), hump=(70, 83, 0.8), whoops=(96, 117, 0.24)),
]
noise = [Noise(2, 50 + k) for k in range(8)]


def fbm(x, z, s, k, octaves=3):
    return sum(0.5 ** o * noise[(k + o) % 8](x / s * 2 ** o + 13 * o + k, z / s * 2 ** o + 7 * o) for o in range(octaves)) / (2 - 0.5 ** (octaves - 1))


def bend(x):
    return 40 * np.sin(x / 95) + 25 * np.sin(x / 41 + 1) - 0.1 * x


def stream(x, z):
    """Distance to the middle of the stream."""
    slope = 40 / 95 * np.cos(x / 95) + 25 / 41 * np.cos(x / 41 + 1) - 0.1
    return np.abs(z - bend(x)) / np.sqrt(1 + slope ** 2)


def height(x, z):
    d = stream(x, z) + 2.5 * fbm(x, z, 14, 2)
    y = 0.55 + 1.6 * step(6, 26, d) + (20 + 11 * fbm(x, z, 210, 0)) * step(18, 210, d)
    y += 3.6 * fbm(x, z, 62, 1) * step(12, 50, d) + 0.35 * fbm(x, z, 9, 4) * step(4, 12, d)
    far = np.hypot(x, z)
    y += 55 * step(450, 1500, far) * (0.6 + 0.6 * fbm(x, z, 420, 3))
    # A knoll for the castle.
    r = np.hypot(x - RUINS[0], z - RUINS[1])
    y += (7.0 - 0.0 * r) * (1 - step(20, 62, r))
    # Bed of the stream.
    return y - (1.25 + 0.35 * fbm(x, z, 11, 5)) * (1 - step(2.2, 5.6, d))


raw = height(X, Z).astype(np.float32)
r = np.hypot(X - RUINS[0], Z - RUINS[1])
floor = float(raw[r < 12].mean())
raw = raw + (floor - raw) * (1 - step(17, 34, r))
H, dist, bump = dig("forest", raw, PROFILES)
d = stream(X, Z)
# Fords: the track goes through shallow water.
ford = (1 - step(3.0, 6.5, d)) * (1 - step(4, 8, dist))
H = H + (np.minimum(H, -0.20 + 0.05 * fbm(X, Z, 3, 6)) - H) * ford
# Nothing else below the water: only the stream is wet.
H = np.where(d > 13, np.maximum(H, 0.4), H)
trail = 1 - step(2.0, 4.6, dist)
gz, gx = np.gradient(blur(H, 1.5))
slope = np.degrees(np.arctan(np.hypot(gx, gz)))
print("slope", np.percentile(slope, [50, 90, 99]).round(1), "water share", (H < 0).mean().round(4))

# --- Trees ----------------------------------------------------------------------------
items = {}


def put(kind, x, z, scale, variant, sink=0.0, tilt=0.0, y=None, yaw=None):
    n = len(x)
    y = bilinear(H, x, z) if y is None else y
    yaw = rng.uniform(0, 2 * np.pi, n) if yaw is None else yaw
    a = np.stack([x, y - sink * scale, z, yaw, scale, rng.normal(0, 1, n) * tilt, rng.normal(0, 1, n) * tilt, variant], 1)
    items[kind] = np.concatenate([items[kind], a]) if kind in items else a


def draw(n, reach=503):
    return rng.uniform(-reach, reach, n), rng.uniform(-reach, reach, n)


at = lambda a, x, z: bilinear(a, x, z)
START = (-150.0, -122.0)
open_ = lambda x, z, m: (at(dist, x, z) > m) & (np.hypot(x - RUINS[0], z - RUINS[1]) > 25) & (np.hypot(x - START[0], z - START[1]) > 9)
glade = lambda x, z: step(0.18, 0.42, fbm(x, z, 85, 5))
x, z = draw(90000)
k = open_(x, z, 5.2) & (stream(x, z) > 8.5) & (at(slope, x, z) < 33) & (rng.random(len(x)) < 1 - 0.85 * glade(x, z))
x, z = x[k], z[k]
k = spaced(x, z, 4.6)
x, z = x[k], z[k]
# Firs in the damp hollows, pines on the dry ground.
fir = rng.random(len(x)) < 0.25 + 0.55 * step(-0.2, 0.3, fbm(x, z, 120, 6)) + 0.2 * (1 - step(15, 60, stream(x, z)))
variant = np.where(fir, rng.choice([5, 6, 7], len(x), p=[.42, .40, .18]), rng.choice([0, 1, 2, 3], len(x)))
put("tree", x, z, rng.uniform(0.82, 1.22, len(x)), variant, 0.08, 0.018)
big = (x, z)
x, z = draw(60000)
k = open_(x, z, 4.4) & (stream(x, z) > 7.5) & (at(slope, x, z) < 34) & (rng.random(len(x)) < 0.10 + 0.35 * glade(x, z) + 0.12 * step(-0.1, 0.4, fbm(x, z, 33, 7)))
x, z = x[k], z[k]
k = spaced(np.concatenate([big[0], x]), np.concatenate([big[1], z]), 2.4)[len(big[0]):]
x, z = x[k], z[k]
put("tree", x, z, rng.uniform(0.35, 1.05, len(x)), rng.choice([4, 8, 9], len(x)), 0.04, 0.03)
print("trees", len(big[0]), "large,", len(x), "young")
cover = np.zeros_like(H)
for (a, b), w, rad in ((big, 0.42, 5.0), ((x, z), 0.35, 2.2)):
    for p, q in zip(a, b):
        i, j, n = int(p - ORIGIN), int(q - ORIGIN), int(rad + 1)
        s = np.s_[max(j - n, 0):j + n + 1, max(i - n, 0):i + n + 1]
        cover[s] = 1 - (1 - cover[s]) * (1 - w * (1 - step(rad * 0.3, rad, np.hypot(X[s] - p, Z[s] - q))))

# --- Undergrowth ------------------------------------------------------------------------
x, z = draw(150000)
bank = 1 - step(4.0, 9.5, stream(x, z) + 1.5 * fbm(x, z, 8, 1))
k = (rng.random(len(x)) < 0.012 + 0.9 * bank) & open_(x, z, 3.4)
x, z, bank = x[k], z[k], bank[k]
size = np.minimum(0.5 + rng.pareto(2.0, len(x)) * 0.6, 3.4)
size = np.where(stream(x, z) < 3.2, np.minimum(size, 1.2), size)
put("rock", x, z, size, rng.integers(0, 13, len(x)), 0.10, 0.16)
# Stones along the track and the bed.
x, z = draw(260000)
k = (rng.random(len(x)) < 0.02 + 0.55 * (1 - step(4, 8, stream(x, z)))) & (at(dist, x, z) > 2.6)
put("stone", x[k], z[k], rng.uniform(0.08, 0.32, k.sum()), rng.integers(0, 13, k.sum()), 0.05, 0.4)
# Roots at the foot of the large trees.
n = len(big[0])
k = rng.random(n) < 0.75
for turn in range(2):
    a = rng.uniform(0, 2 * np.pi, k.sum())
    rx, rz = big[0][k] + np.cos(a) * 0.95, big[1][k] + np.sin(a) * 0.95
    put("root", rx, rz, rng.uniform(0.8, 1.35, k.sum()), rng.integers(0, 2, k.sum()), 0.02, 0.05, yaw=-a)
for kind, count, m, lo, hi, var in (("branch", 5200, 3.2, 0.7, 1.7, 3), ("log", 420, 5.5, 0.7, 1.5, 1), ("stump", 420, 5.0, 0.7, 1.5, 1)):
    x, z = draw(count)
    k = open_(x, z, m) & (stream(x, z) > 6) & (at(slope, x, z) < 24)
    put(kind, x[k], z[k], rng.uniform(lo, hi, k.sum()), rng.integers(0, var, k.sum()), 0.02, 0.05)
put("ruin", np.full(4, RUINS[0]), np.full(4, RUINS[1]), np.ones(4), np.arange(4), y=np.full(4, floor + 0.1), yaw=np.zeros(4))

# --- Beyond the map ------------------------------------------------------------------------
c = np.arange(-1500, 1501, 12.0)
x, z = np.meshgrid(c, c)
h = height(x, z)
inside = np.maximum(np.abs(x), np.abs(z)) < 516
near = inside & (np.maximum(np.abs(x), np.abs(z)) > 490)
h = np.where(inside, np.where(near, h - 1.0, h - 30), h)
gz, gx = np.gradient(h, 12.0)
nor = np.stack([-gx, np.ones_like(h), -gz], -1)
nor /= np.linalg.norm(nor, axis=-1, keepdims=True)
n = len(c)
q = np.arange(n * n).reshape(n, n)[:-1, :-1]
q = q[np.maximum(np.abs(x[:-1, :-1] + 6), np.abs(z[:-1, :-1] + 6)) > 498]
f = np.concatenate([np.stack([q, q + 1, q + n], 1), np.stack([q + n, q + 1, q + n + 1], 1)])
np.concatenate([np.stack([x, h, z], -1), nor, np.full((n, n, 1), 0.7)], -1).reshape(-1, 7).astype("<f4").tofile(OUT / "far_0.v")
f.astype("<i4").tofile(OUT / "far_0.i")
x, z = rng.uniform(-1150, 1150, 60000), rng.uniform(-1150, 1150, 60000)
k = (np.maximum(np.abs(x), np.abs(z)) > 512) & (rng.random(len(x)) < 0.62 * (1 - step(600, 1150, np.hypot(x, z)) * 0.55))
x, z = x[k], z[k]
put("tree_far", x, z, rng.uniform(0.9, 1.4, len(x)), rng.choice([0, 1, 2, 3, 5, 6, 8], len(x)), 0.3, y=height(x, z))

for k, a in items.items():
    a.astype("<f4").tofile(OUT / f"items_{k}.bin")
    print("  ", k, len(a))
fine = fbm(X, Z, 7, 2)
leaves = step(-0.05, 0.35, fbm(X, Z, 24, 3) + 0.25 * fine)
grass = np.clip(0.35 + 0.8 * fbm(X, Z, 19, 6) + 0.35 * glade(X, Z), 0, 1) * (1 - trail) * step(3.0, 7.5, d) * (1 - step(26, 36, slope))
grass *= 1 - 0.7 * (1 - step(16, 26, r))
mud = step(0.12, 0.45, fbm(X, Z, 40, 7)) * (1 - step(1.4, 4.0, dist)) * step(0, 0.5, 0.6 - bump) * 0.8
mud = np.maximum(mud, 0.75 * (1 - step(5, 11, d)) * (1 - step(1.5, 4.5, dist)))
byte = lambda a: (np.clip(a, 0, 1) * 255).astype(np.uint8)
H.astype("<f4").tofile(OUT / "height.bin")
np.stack([byte(grass), byte(leaves), byte(cover), byte(np.maximum(trail, 0.8 * (1 - step(3.5, 7, d))))], -1).tofile(OUT / "mask.bin")
byte(mud).tofile(OUT / "mud.bin")
(OUT / "world.json").write_text(json.dumps({"tiles": [], "items": list(items), "pond": [0.0, 0.0, 0.0, 700.0]}))
