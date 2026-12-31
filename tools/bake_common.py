"""Shared by the map generators: noise, blur, and digging the circuits into a relief."""
import pathlib
import re

import numpy as np

SIZE, HALF, ORIGIN = 1024, 512, -511.5
X, Z = np.meshgrid(np.arange(SIZE) + ORIGIN, np.arange(SIZE) + ORIGIN)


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


def dig(name, H, profiles):
    """Digs the circuits of a map: new relief, distance to the closest one, height of its obstacles."""
    text = (pathlib.Path(__file__).parent.parent / "scripts/world_data.gd").read_text(encoding="utf-8")
    circuits = [np.array(re.findall(r"Vector2\(([-\d.]+), ([-\d.]+)\)", b), float)
                for b in re.findall(r'"map": "' + name + r'", "gates": \[(.*?)\]\}', text, re.S)]
    dist = np.full((SIZE, SIZE), 99.0, np.float32)
    bump = np.zeros_like(dist)
    grade = np.zeros_like(dist)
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
        raw = bilinear(H, pts[:, 0], pts[:, 1])
        w = np.exp(-0.5 * (np.arange(-60, 61) / 18.0) ** 2)
        line = np.convolve(np.concatenate([raw[-60:], raw, raw[:60]]), w / w.sum(), "valid")
        print(f"circuit {c}: {length:.0f} m, height {line.min():.1f} to {line.max():.1f}, steepest {np.abs(np.gradient(line) / np.maximum(seg, .1)).max():.2f}, cut {np.abs(line - raw).max():.1f} m")
        for p, r, y in zip(pts, run, line):
            i0, j0 = int(p[0] - ORIGIN), int(p[1] - ORIGIN)
            s = np.s_[max(j0 - 24, 0):j0 + 25, max(i0 - 24, 0):i0 + 25]
            d = np.hypot(X[s] - p[0], Z[s] - p[1])
            near = d < dist[s]
            dist[s] = np.where(near, d, dist[s])
            bump[s] = np.where(near, profile(r, profiles[c], length), bump[s])
            grade[s] = np.where(near, y, grade[s])
    H = H + (blur(grade, 1.2) - H) * (1 - step(3.5, 16.0, dist)) * (dist < 24)
    near = dist < 9
    H += near * (bump * (1 - step(2.2, 5.0, dist)) + 0.35 * step(2.4, 3.6, dist) * (1 - step(3.6, 6.5, dist)))
    return H, dist, bump


def spaced(x, z, r):
    """Drops places closer than r to an earlier one."""
    seen, keep = {}, np.zeros(len(x), bool)
    for k, (a, b) in enumerate(zip(x, z)):
        c = (int(a // r), int(b // r))
        if all((a - p) ** 2 + (b - q) ** 2 > r * r for i in (-1, 0, 1) for j in (-1, 0, 1) for p, q in seen.get((c[0] + i, c[1] + j), ())):
            seen.setdefault(c, []).append((a, b))
            keep[k] = True
    return keep
