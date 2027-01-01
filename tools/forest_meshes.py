"""Third step of the forest: levels of detail of the trees, things on the ground and
textures. Run: python3 tools/forest_meshes.py <work folder> <scene textures folder> [meshes], then
tools/bake_forest.gd. Needs numpy and Pillow.
"""
import json
import pathlib
import sys

import numpy as np
from PIL import Image

WORK, TEX = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
ROOT = pathlib.Path(__file__).resolve().parent.parent
rng = np.random.default_rng(12)
TREES = ["pine_01", "pine_02", "pine_03", "pine_05", "pine_sapling_medium_c",
         "silver_fir_01", "silver_fir_03", "silver_fir_05", "fir_sapling_medium_a", "fir_sapling_medium_b"]
cards = json.loads((WORK / "cards.json").read_text())
jobs = []


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def turn(v):
    """Blender axes to the game's."""
    return np.stack([v[:, 0], v[:, 2], -v[:, 1]], 1)


def write(name, co, nor, uv, uv2=None, col=None):
    """Corners of triangles; the front face is clockwise in the game."""
    n = len(co)
    uv2 = np.zeros((n, 2)) if uv2 is None else uv2
    col = np.tile([1, 0.5, 0, 0], (n, 1)) if col is None else col
    a = np.concatenate([turn(co), turn(nor), uv, uv2, col], 1).astype("<f4")
    a.reshape(-1, 3, 14)[:, ::-1].tofile(WORK / f"{name}.v")
    return name


def spray_cards(kinds, at, tree_top, reach, level):
    """Flat pictures in place of the sprays."""
    P, N, U, C = [], [], [], []
    order = np.arange(len(at)) if level < 2 else rng.permutation(len(at))[:max(len(at) // 3, 1)]
    grow = [1.0, 1.18, 1.75][level]
    for k in order:
        c, m = cards[str(kinds[k])], at[k]
        lo, hi, mid, grid = (np.array(c[f]) for f in ("lo", "hi", "mid", "grid"))
        hue = rng.random()
        faces = ["top", "side"] if level == 0 else ["top" if rng.random() < 0.55 else "side"]
        for f in faces:
            if f == "top":
                fine = level == 0 and c["species"] == "fir"
                ys, xs = ([0, 1, 2], [0, 1, 2]) if fine else ([0, 2], [0, 2])
                g = np.array([[(lo, mid, hi)[i][0], (lo, mid, hi)[j][1], grid[j, i]] for j in ys for i in xs])
                w = len(xs)
                up = np.array([0, 0, 1.0])
            else:
                g = np.array([[mid[0], y, z] for y in (lo[1], hi[1]) for z in (hi[2], lo[2])])
                w = 2
                up = np.array([1.0, 0, 0])
            tx = (g[:, 1] - mid[1]) / c["size"]
            ty = -(g[:, 0] - mid[0]) / c["size"] if f == "top" else (g[:, 2] - mid[2]) / c["size"]
            uv = np.stack([(c["col"] + 0.5 + tx) / 4, 1 - (c["row"] + (f == "side") + 0.5 + ty) / 4], 1)
            p = (g * grow) @ m[:3, :3].T + m[:3, 3]
            n = m[:3, :3] @ up
            n /= np.linalg.norm(n)
            quads = [(a, a + 1, a + w + 1, a + w) for r in range(len(g) // w - 1) for a in range(r * w, r * w + w - 1)]
            idx = np.array([i for a, b, d, e in quads for i in (a, b, d, a, d, e)])
            tri = p[idx[:3]]
            out = p * [1, 1, 0.35] - [0, 0, 0.35 * tree_top * 0.6]
            out /= np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 0.1)
            if n[2] < 0:
                n = -n
            nor = 0.5 * n + 0.65 * out + [0, 0, 0.35]
            nor /= np.linalg.norm(nor, axis=1, keepdims=True)
            crown = max(reach * (1.05 - 0.75 * m[2, 3] / tree_top), 0.5)
            depth = np.hypot(p[:, 0], p[:, 1]) / crown
            ao = 0.42 + 0.58 * smooth(0.1, 0.95, depth)
            col = np.stack([ao, np.full(len(p), hue), 0.35 + 0.65 * smooth(0, 1, depth), np.zeros(len(p))], 1)
            P.append(p[idx]), N.append(nor[idx]), U.append(uv[idx]), C.append(col[idx])
    return np.concatenate(P), np.concatenate(N), np.concatenate(U), None, np.concatenate(C)


for t in TREES:
    d = np.load(WORK / f"{t}.npz")
    co, nor, uv, mat, fork = d["co"], d["nor"], d["uv"], np.repeat(d["mat"], 3), d["col"]
    trunk = np.char.find(mat.astype(str), "trunk") >= 0
    uv2 = uv.copy()
    share = np.ones(len(co))
    if trunk.any():
        # Bark wrapped around the stem above its scanned foot.
        z = co[:, 2]
        hs = np.arange(-1, z.max() + 1, 0.5)
        cx = np.interp(z, hs, [np.mean(co[trunk & (np.abs(z - h) < 0.6)][:, 0]) if (trunk & (np.abs(z - h) < 0.6)).any() else 0 for h in hs])
        cy = np.interp(z, hs, [np.mean(co[trunk & (np.abs(z - h) < 0.6)][:, 1]) if (trunk & (np.abs(z - h) < 0.6)).any() else 0 for h in hs])
        ang = np.arctan2(co[:, 1] - cy, co[:, 0] - cx) / (2 * np.pi)
        tri = ang.reshape(-1, 3)
        tri = tri + (tri < tri.max(1, keepdims=True) - 0.5)
        uv2[trunk] = np.stack([tri.ravel() * 1.0, z / 1.5], 1)[trunk]
        # The scan ends at once: melt its last metre into the bark.
        foot = z[trunk & (fork < 0.5)]
        end = np.percentile(foot, 99) if len(foot) else 0.0
        share = np.where(trunk, np.maximum(fork, smooth(end - 1.3, end - 0.25, z)), 1.0)
    col = np.stack([np.ones(len(co)), np.full(len(co), 0.5), smooth(4, 18, co[:, 2]) * 0.2, share], 1)
    wood = write(f"{t}_wood", co, nor, uv, uv2, col)
    top, reach = max(co[:, 2].max(), d["at"][:, 2, 3].max()), np.percentile(np.hypot(d["at"][:, 0, 3], d["at"][:, 1, 3]), 92)
    small = "sapling" in t
    for l in range(3):
        a = spray_cards(d["kind"], d["at"], top, reach, l)
        jobs.append(dict(out=f"{t}_lod{l}", parts=[[wood, [2500, 700, 150][l] if small else [9000, 2400, 500][l]], [write(f"{t}_leaves{l}", *a), 0]]))
    scan = sorted(set(m for m in mat if "trunk" in str(m)))
    print(t, "leaves", [(WORK / f"{t}_leaves{l}.v").stat().st_size // 168 for l in range(3)], scan)


# --- Things on the ground ---------------------------------------------------------
def thing(name, scale=1.0, flat=True):
    d = np.load(WORK / f"thing_{name}.npz")
    co = d["co"] - ([*((d["co"].min(0) + d["co"].max(0)) / 2)[:2], d["co"][:, 2].min()] if flat else [0, 0, 0])
    return co * scale, d["nor"], d["uv"]


def cluster(co, nor, uv, cell):
    """Merges the points of each cell: for scans in loose pieces, which the simplifier leaves as they are."""
    _, inv = np.unique(np.floor(co / cell).astype(int), axis=0, return_inverse=True)
    inv = inv.ravel()
    n = np.bincount(inv)
    mid = lambda a: np.stack([np.bincount(inv, a[:, c]) / n for c in range(a.shape[1])], 1)[inv]
    t = inv.reshape(-1, 3)
    ok = np.repeat((t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2]), 3)
    nor = mid(nor)
    return mid(co)[ok], (nor / np.maximum(np.linalg.norm(nor, axis=1, keepdims=True), 1e-3))[ok], uv[ok]


def solid(out, name, targets, scale=1.0, flat=True, cell=0.0):
    """cell: size of the details left in the last level, if the simplifier cannot make it."""
    co, nor, uv = thing(name, scale, flat)
    raw = write("raw_" + out, co, nor, uv)
    for l, t in enumerate(targets):
        last = cell and l == len(targets) - 1
        jobs.append(dict(out=f"{out}_lod{l}", parts=[[write(f"raw_{out}_far", *cluster(co, nor, uv, cell)), 0] if last else [raw, t]]))


for k, r in enumerate("abcdef"):
    solid(f"rock_a{k}", f"rock_moss_set_01_{r}_lod0", [3000, 500, 90], 3.0)
for k, r in enumerate(["07", "08", "09", "10", "11", "12", "13"]):
    solid(f"rock_b{k}", f"rock_moss_set_02_rock{r}_lod0", [2500, 450, 80], 2.6)
for k, r in enumerate("ab"):
    solid(f"roots_{k}", f"tree_roots_{r}_lod0", [6000, 900], 1.6, cell=0.06)
for k, r in enumerate("abc"):
    solid(f"branch_{k}", f"dry_branches_medium_01_{r}_lod0", [1800, 300], 1.5)
solid("stump", "tree_trunk_lod0", [5000, 700], 1.3, cell=0.10)
solid("log", "dead_tree_lod0", [7000, 900], 1.5, cell=0.14)
RUINS = ["montaigle_ruins_03", "montaigle_ruins_02", "montaigle_ruins_01", "montaigle_ruins_01.001"]
for k, r in enumerate(RUINS):
    d = np.load(WORK / f"thing_{r}.npz")
    print(r, d["co"].min(0).round(1), d["co"].max(0).round(1))
    np.savez(WORK / f"thing_ruin_{k}.npz", co=d["co"] - [-49.5, -31.5, 0], nor=d["nor"], uv=d["uv"], mat=d["mat"])
    solid(f"ruin_{k}", f"ruin_{k}", [60000, 12000, 2500], 1.0, False, cell=0.75)


def islands(co):
    """Leaves of a plant: groups of triangles that share corners."""
    _, inv = np.unique(co.round(5), axis=0, return_inverse=True)
    tri = inv.reshape(-1, 3)
    lab = np.arange(inv.max() + 1)
    while True:
        low = lab[tri].min(1)
        new = lab.copy()
        for c in range(3):
            np.minimum.at(new, tri[:, c], low)
        if (new == lab).all():
            return lab[tri[:, 0]]
        lab = new


def clump(out, names, count, spread, size, keep, widen):
    """Several plants in one mesh. COLOR: r height share, g hue, b height in metres / 2."""
    A = []
    for k in range(count):
        co, nor, uv = thing(names[k % len(names)])
        if keep < 1:
            g = islands(co)
            ok = np.isin(g, [i for i in np.unique(g) if rng.random() < keep])
            tri = co.reshape(-1, 3, 3)
            mid = tri.mean(1, keepdims=True)
            co = (mid + (tri - mid) * widen).reshape(-1, 3)
            ok = np.repeat(ok, 3)
            co, nor, uv = co[ok], nor[ok], uv[ok]
        s = size * rng.uniform(0.75, 1.3)
        a = rng.uniform(0, 2 * np.pi)
        r = np.array([[np.cos(a), -np.sin(a), 0], [np.sin(a), np.cos(a), 0], [0, 0, 1]])
        co, nor = co @ r.T * s, nor @ r.T
        top = co[:, 2].max()
        ang, far = k * 2.4, spread * np.sqrt((k + 0.4) / count)
        col = np.stack([np.clip(co[:, 2] / top, 0, 1), np.full(len(co), rng.random()), co[:, 2] / 2, np.zeros(len(co))], 1)
        nor = nor * 0.5 + [0, 0, 0.7]
        nor /= np.linalg.norm(nor, axis=1, keepdims=True)
        A.append((co + [np.cos(ang) * far, np.sin(ang) * far, 0], nor, uv, np.zeros((len(co), 2)), col))
    a = [np.concatenate(c) for c in zip(*A)]
    jobs.append(dict(out=out, parts=[[write("raw_" + out, *a), 0]]))
    print(out, len(a[0]) // 3, "triangles")


F = [f"fern_01_{k}_lod0" for k in "bcad"]
G = [f"grass_medium_01_{k}_lod0" for k in ("mid_b", "small_a", "mid_a", "small_b", "mid_c")]
clump("fern_0", F, 3, 0.7, 2.3, 1.0, 1)
clump("fern_1", F[:2], 2, 0.5, 2.4, 0.3, 1.9)
clump("tuft_0", G, 6, 0.8, 2.5, 1.0, 1)
clump("tuft_1", G, 5, 0.8, 2.5, 0.16, 2.6)
(WORK / "jobs.json").write_text(json.dumps(jobs))
if "meshes" in sys.argv:
    sys.exit()

# --- Textures -----------------------------------------------------------------------
dst = ROOT / "assets/textures/forest"
dst.mkdir(parents=True, exist_ok=True)
for a in ("pine_sprays", "fir_sprays", "trees_far"):
    Image.open(WORK / f"{a}_diff.png").save(dst / f"{a}_diff.png", optimize=True)
    Image.open(WORK / f"{a}_nor.png").convert("RGB").save(dst / f"{a}_nor.jpg", quality=92)
sizes = dict(pine_trunk_01=2048, pine_trunk_02=2048, pine_trunk_03=2048, pine_bark=2048, fir_bark=2048, forest_ground_04=2048, forest_leaves_04=2048, rocky_trail=2048,
             rock_moss_set_01=2048, rock_moss_set_02=2048, tree_roots_01=2048, tree_roots_02=2048, dry_branches_medium_01=1024, tree_trunk=2048, dead_tree=2048,
             montaigle_ruins_01=4096, montaigle_ruins_02=2048, montaigle_ruins_03=4096)
for n, s in sizes.items():
    for part in ("diff", "nor_gl", "rough"):
        f = next(TEX.glob(f"{n}_{part}.*"))
        im = Image.open(f)
        if im.mode.startswith("I"):
            im = Image.fromarray((np.array(im) / 257).astype(np.uint8))
        im = im.convert("RGB")
        w = min(s if part != "rough" else s // 2, im.width)
        im = im.resize((w, w), Image.LANCZOS)
        if part == "rough":
            r = im.split()[0]
            im = Image.merge("RGB", (Image.new("L", im.size, 255), r, Image.new("L", im.size, 0)))
        im.save(dst / f"{n}_{dict(diff='diff', nor_gl='nor', rough='arm')[part]}.jpg", quality=88)
for n in ("fern_02", "grass_medium_01"):
    c, a = Image.open(TEX / f"{n}_diff.png").convert("RGB"), Image.open(TEX / f"{n}_alpha.png")
    if a.mode.startswith("I"):
        a = Image.fromarray((np.array(a) / 257).astype(np.uint8))
    c, a = c.resize((1024, 1024), Image.LANCZOS), a.convert("L").resize((1024, 1024), Image.LANCZOS)
    c.putalpha(a)
    c.save(dst / f"{n}_diff.png", optimize=True)
print("textures", sum(f.stat().st_size for f in dst.glob("*.*g")) // 1000000, "MB")
