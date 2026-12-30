"""Models an unbranded enduro motorcycle in moving parts, exports a glTF binary.

Run: blender --background --python tools/build_bike.py -- <out.glb> [preview.png]
Faces +Y (which becomes -Z in Godot), wheels on z = 0. Hierarchy:
Body, Fork > Slider > WheelFront, Swing > WheelRear, plus Grip* and Peg* markers.
UVMap stores the rest position (x, z) and Rest (y, 0) for the gear shader.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector as V

argv = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from mesh_kit import ball, box, finish, preview, scene, tube  # noqa: E402

FRONT, REAR = V((0, 0.78, 0.35)), V((0, -0.70, 0.335))
RAKE = math.radians(27)
AXIS = V((0, -math.sin(RAKE), math.cos(RAKE)))
AHEAD = V((0, math.cos(RAKE), math.sin(RAKE)))
FOOT = FRONT - AHEAD * 0.035          # point of the steering axis level with the axle
HEAD = FOOT + AXIS * 0.70
PIVOT = V((0, -0.03, 0.42))
UP = V((0, 0, 1))
X = V((1, 0, 0))
PIVOTS = {"Body": V((0, 0, 0)), "Fork": HEAD, "Slider": FRONT, "WheelFront": FRONT, "Swing": PIVOT, "WheelRear": REAR}
COLOURS = {"main": (0.02, 0.12, 0.55), "accent": (0.9, 0.22, 0.02), "black": (0.02, 0.02, 0.022), "white": (0.8, 0.8, 0.78), "rubber": (0.018, 0.018, 0.018), "metal": (0.55, 0.55, 0.57),
           "dark": (0.09, 0.09, 0.10), "gold": (0.75, 0.48, 0.12), "seat": (0.025, 0.025, 0.028), "steel": (0.8, 0.8, 0.82), "lamp": (0.9, 0.9, 0.85), "red": (0.6, 0.02, 0.01)}
MATS = {}
for name, colour in COLOURS.items():
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    node = mat.node_tree.nodes["Principled BSDF"]
    node.inputs["Base Color"].default_value = (*colour, 1)
    node.inputs["Metallic"].default_value = 1.0 if name in ("metal", "gold", "steel") else 0.0
    node.inputs["Roughness"].default_value = 0.3 if name in ("main", "white", "black", "steel", "gold", "lamp") else 0.6
    MATS[name] = mat
pieces = {k: [] for k in PIVOTS}
count = 0


def part(group, mat, build, voxel=0, smooth=3, ratio=1.0, bevel=0.0, thick=0.0):
    """Runs build(bm), cleans the result and files it under a moving group."""
    global count
    count += 1
    bm = bmesh.new()
    build(bm)
    ob = finish(f"p{count}", bm, voxel=voxel, smooth=smooth, ratio=ratio, bevel=bevel)
    if thick:
        m = ob.modifiers.new("t", "SOLIDIFY")
        m.thickness, m.offset = thick, 0
        m = ob.modifiers.new("b", "BEVEL")
        m.width, m.segments = thick * 0.4, 1
        bpy.context.view_layer.objects.active = ob
        for mod in list(ob.modifiers):
            bpy.ops.object.modifier_apply(modifier=mod.name)
    ob.data.materials.append(MATS[mat])
    pieces[group].append(ob)
    return ob


def pipe(points, r, seg=12):
    """Smooth pipe through the points (Catmull-Rom)."""
    pts = [V(p) for p in points]
    out = []
    for i in range(len(pts) - 1):
        a, b, c, d = pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, len(pts) - 1)]
        for q in range(6):
            t = q / 6
            out.append(0.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    out.append(pts[-1])
    n = len(out) - 1
    radius = r if callable(r) else lambda t: r
    return lambda bm: tube(bm, [(p, radius(i / n), radius(i / n)) for i, p in enumerate(out)], seg=seg, up=X if abs((pts[-1] - pts[0]).normalized().x) < 0.9 else UP)


def cyl(c, axis, r, length, seg=28):
    c, axis = V(c), V(axis).normalized()
    up = UP if abs(axis.z) < 0.9 else X
    return lambda bm: tube(bm, [(c - axis * length / 2, r, r), (c + axis * length / 2, r, r)], seg=seg, up=up)


def sheet(rows):
    """Panel through a grid of points."""
    def build(bm):
        g = [[bm.verts.new(V(p)) for p in row] for row in rows]
        for a, b in zip(g, g[1:]):
            for q in range(len(a) - 1):
                bm.faces.new((a[q], a[q + 1], b[q + 1], b[q]))
        bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=2, use_grid_fill=True, smooth=1.0)
    return build


def boxes(items):
    def build(bm):
        for c, size, rot in items:
            box(bm, V(c), size, rot)
    return build


# --- Wheels ---------------------------------------------------------------------
def wheel(group, c, radius, section, width, rows, disc_side, disc_r):
    def tyre(bm):
        n, m = 72, 14
        grid = [[None] * m for _ in range(n)]
        for i in range(n):
            a = math.tau * i / n
            for j in range(m):
                b = math.tau * j / m
                r = radius - 0.013 - section + math.cos(b) * section
                grid[i][j] = bm.verts.new(c + V((math.sin(b) * width, math.cos(a) * r, math.sin(a) * r)))
        for i in range(n):
            for j in range(m):
                bm.faces.new((grid[i][j], grid[(i + 1) % n][j], grid[(i + 1) % n][(j + 1) % m], grid[i][(j + 1) % m]))
    part(group, "rubber", tyre)

    def knobs(bm):
        for i in range(rows):
            for lane, (off, tilt) in enumerate(((0.0, 0), (0.45, 22), (-0.45, 22), (0.86, 52), (-0.86, 52))):
                a = math.tau * (i + (0.5 if lane in (1, 2) else 0.0)) / rows
                t = math.radians(tilt) * (1 if off > 0 else -1)
                r = radius - 0.013 - section + math.cos(t) * (section + 0.006)
                rot = Matrix.Rotation(a - math.pi / 2, 4, "X") @ Matrix.Rotation(t, 4, "Y")
                pos = c + V((math.sin(t) * (width + 0.004), math.cos(a) * r, math.sin(a) * r))
                box(bm, pos, (width * (0.52 if lane == 0 else 0.36), 0.021, 0.018), rot)
    part(group, "rubber", knobs)
    rim_r = radius - 0.013 - 2 * section + 0.004

    def rim(bm):
        n = 64
        prof = [(-width * 0.62, 0.006), (-width * 0.5, -0.008), (0, -0.014), (width * 0.5, -0.008), (width * 0.62, 0.006), (0, -0.004)]
        g = [[bm.verts.new(c + V((x, math.cos(math.tau * i / n) * (rim_r + d), math.sin(math.tau * i / n) * (rim_r + d)))) for x, d in prof] for i in range(n)]
        for i in range(n):
            for j in range(len(prof)):
                bm.faces.new((g[i][j], g[(i + 1) % n][j], g[(i + 1) % n][(j + 1) % len(prof)], g[i][(j + 1) % len(prof)]))
    part(group, "dark", rim)

    def spokes(bm):
        for i in range(32):
            a = math.tau * i / 32
            s = 1 if i % 2 else -1
            b = a + (0.32 if (i // 2) % 2 else -0.32)
            tube(bm, [(c + V((s * 0.036, math.cos(b) * 0.032, math.sin(b) * 0.032)), 0.0019, 0.0019), (c + V((0, math.cos(a) * (rim_r - 0.012), math.sin(a) * (rim_r - 0.012))), 0.0019, 0.0019)], seg=5, up=X)
    part(group, "steel", spokes)
    part(group, "dark", lambda bm: (cyl(c, X, 0.024, 0.13)(bm), cyl(c + X * 0.036, X, 0.040, 0.012)(bm), cyl(c - X * 0.036, X, 0.040, 0.012)(bm)))

    def disc(bm):
        n = 60
        x = disc_side * 0.062
        for i in range(n):
            a, b = math.tau * i / n, math.tau * (i + 1) / n
            wave = lambda t: disc_r + 0.004 * math.sin(t * 10)
            ring = [(wave, a), (wave, b), (lambda t: disc_r - 0.032, b), (lambda t: disc_r - 0.032, a)]
            bm.faces.new([bm.verts.new(c + V((x, math.cos(t) * f(t), math.sin(t) * f(t)))) for f, t in ring])
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
        for i in range(6):
            a = math.tau * i / 6
            box(bm, c + V((x, math.cos(a) * disc_r * 0.55, math.sin(a) * disc_r * 0.55)), (0.004, 0.012, disc_r * 0.72), Matrix.Rotation(a - math.pi / 2, 4, "X"))
    part(group, "steel", disc)


wheel("WheelFront", FRONT, 0.350, 0.036, 0.042, 46, 1, 0.130)
wheel("WheelRear", REAR, 0.335, 0.046, 0.058, 40, -1, 0.110)

# --- Fork: turns with the bar ---------------------------------------------------
for s in (1, -1):
    x = X * s * 0.098
    base = FRONT + x
    part("Fork", "gold", cyl(base + AXIS * 0.585, AXIS, 0.0265, 0.47))
    part("Slider", "steel", cyl(base + AXIS * 0.24, AXIS, 0.022, 0.42))
    part("Slider", "dark", cyl(base + AXIS * 0.03, AXIS, 0.028, 0.12))
    part("Slider", "main", sheet([[base + AXIS * t + X * dx + AHEAD * da for dx, da in ((-0.033, -0.004), (-0.022, 0.030), (0.022, 0.030), (0.033, -0.004))] for t in (-0.02, 0.10, 0.22, 0.31)]), thick=0.005)
part("Slider", "steel", cyl(FRONT, X, 0.010, 0.25))
part("Slider", "dark", boxes([(FRONT + V((0.066, -0.115, 0.055)), (0.036, 0.055, 0.085), Matrix.Rotation(0.4, 4, "X"))]), bevel=0.006)
rot = Matrix.Rotation(RAKE, 4, "X")
part("Fork", "dark", boxes([(FOOT + AXIS * 0.60 + AHEAD * 0.018, (0.265, 0.075, 0.034), rot), (FOOT + AXIS * 0.80 + AHEAD * 0.018, (0.265, 0.075, 0.028), rot),
                            (FOOT + AXIS * 0.835 + AHEAD * 0.01, (0.10, 0.034, 0.05), rot)]), bevel=0.007)
BAR = FOOT + AXIS * 0.868 + AHEAD * 0.01
GRIP = {}
for s in (1, -1):
    bend = [BAR, BAR + V((s * 0.07, 0, 0)), BAR + V((s * 0.16, -0.012, 0.062)), BAR + V((s * 0.24, -0.040, 0.078)), BAR + V((s * 0.40, -0.095, 0.072))]
    part("Fork", "dark", pipe(bend, 0.0125))
    d = (bend[4] - bend[3]).normalized()
    GRIP[s] = bend[4] - d * 0.055
    part("Fork", "rubber", cyl(GRIP[s], d, 0.0185, 0.125, 16))
    part("Fork", "rubber", cyl(GRIP[s] - d * 0.064, d, 0.028, 0.006, 16))
    lever = GRIP[s] - d * 0.10
    part("Fork", "dark", boxes([(lever + V((0, 0.018, 0.002)), (0.035, 0.05, 0.03), None)]), bevel=0.006)
    part("Fork", "steel", pipe([lever + V((0, 0.035, 0)), lever + V((s * 0.05, 0.062, -0.004)), lever + V((s * 0.16, 0.050, -0.006))], lambda t: 0.0062 - 0.0015 * t, 8))
    # Hand guards.
    part("Fork", "main", sheet([[GRIP[s] + V((s * u, y, z)) for u, y in ((-0.13, 0.095), (-0.05, 0.115), (0.03, 0.105), (0.085, 0.055))] for z in (0.050, 0.010, -0.045)]), thick=0.005)
part("Fork", "black", pipe([BAR + V((-0.12, -0.006, 0.055)), BAR + V((0, -0.006, 0.058)), BAR + V((0.12, -0.006, 0.055))], 0.022))


def fender(points, half, drop):
    rows = []
    for i, (y, z) in enumerate(points):
        w = half[i]
        rows.append([(u * w, y, z - drop * abs(u) ** 2.2 + (0.006 if u == 0 else 0)) for u in (-1, -0.7, -0.3, 0, 0.3, 0.7, 1)])
    return sheet(rows)


part("Fork", "main", fender([(0.36, 0.745), (0.52, 0.815), (0.72, 0.838), (0.92, 0.810), (1.10, 0.735)], [0.060, 0.082, 0.080, 0.070, 0.036], 0.032), thick=0.005)
# Headlight mask.
mask = FOOT + AXIS * 0.70 + AHEAD * 0.085
part("Fork", "main", sheet([[mask + X * u * w + AXIS * h + AHEAD * (0.035 * (1 - u * u) + lift) for u in (-1, -0.6, 0, 0.6, 1)] for h, w, lift in
                              ((-0.10, 0.075, 0.03), (-0.04, 0.105, 0.045), (0.05, 0.115, 0.03), (0.12, 0.090, 0.0), (0.155, 0.060, -0.02))]), thick=0.006)
part("Fork", "black", lambda bm: ball(bm, mask + AXIS * -0.022 + AHEAD * 0.052, (0.066, 0.034, 0.052), rot), ratio=0.6)
part("Fork", "lamp", lambda bm: ball(bm, mask + AXIS * -0.022 + AHEAD * 0.062, (0.056, 0.030, 0.043), rot), ratio=0.6)

# --- Frame and engine -----------------------------------------------------------
part("Body", "dark", cyl(FOOT + AXIS * 0.70, AXIS, 0.034, 0.17))
top = FOOT + AXIS * 0.72
for s in (1, -1):
    part("Body", "metal", lambda bm: tube(bm, [(top + V((s * 0.02, -0.02, -0.01)), 0.018, 0.036), (V((s * 0.085, 0.22, 0.80)), 0.017, 0.042), (V((s * 0.105, 0.02, 0.66)), 0.017, 0.044), (V((s * 0.098, -0.045, 0.52)), 0.018, 0.046), (V((s * 0.09, -0.03, 0.36)), 0.017, 0.040)], seg=16, up=V((0, 0.5, 0.86))))
    part("Body", "metal", pipe([top + V((0, 0.01, -0.09)), (s * 0.03, 0.40, 0.60), (s * 0.065, 0.33, 0.35), (s * 0.085, 0.18, 0.275), (s * 0.09, -0.03, 0.34)], 0.0155))
    part("Body", "dark", pipe([(s * 0.075, 0.02, 0.77), (s * 0.075, -0.25, 0.84), (s * 0.060, -0.60, 0.905)], 0.0115))
    part("Body", "dark", pipe([(s * 0.095, -0.06, 0.56), (s * 0.085, -0.28, 0.72), (s * 0.062, -0.52, 0.885)], 0.0105))
    # Foot pegs.
    part("Body", "steel", boxes([((s * 0.175, -0.035, 0.375), (0.105, 0.046, 0.014), None)] + [((s * (0.135 + 0.018 * q), -0.035 + e, 0.388), (0.008, 0.008, 0.014), None) for q in range(6) for e in (-0.018, 0.018)]))
    part("Body", "dark", boxes([((s * 0.115, -0.035, 0.36), (0.03, 0.05, 0.05), None)]), bevel=0.005)
    # Radiators behind the shrouds.
    part("Body", "dark", boxes([((s * 0.115, 0.335, 0.72), (0.075, 0.028, 0.23), Matrix.Rotation(0.18, 4, "X"))]), bevel=0.004)
    part("Body", "black", boxes([((s * 0.115, 0.358, 0.62 + 0.026 * q), (0.082, 0.026, 0.005), Matrix.Rotation(-0.5, 4, "X")) for q in range(8)]))
part("Body", "dark", lambda bm: (box(bm, V((0, 0.13, 0.40)), (0.15, 0.27, 0.19)), box(bm, V((0, 0.02, 0.47)), (0.13, 0.18, 0.14)), ball(bm, V((0, 0.22, 0.38)), (0.082, 0.11, 0.10))), voxel=0.008, smooth=6, ratio=0.5)
part("Body", "metal", lambda bm: (cyl((0.085, 0.10, 0.40), X, 0.078, 0.035)(bm), cyl((-0.085, 0.205, 0.385), X, 0.062, 0.035)(bm), cyl((-0.082, 0.05, 0.43), X, 0.045, 0.03)(bm)), voxel=0.006, smooth=3, ratio=0.4)
part("Body", "steel", lambda bm: [cyl((s * 0.108, y + math.cos(a) * r, z + math.sin(a) * r), X, 0.006, 0.012, 6)(bm) for s, y, z, r in ((0.95, 0.10, 0.40, 0.070), (-0.95, 0.205, 0.385, 0.055)) for a in (math.tau * q / 7 for q in range(7))])
lean = Matrix.Rotation(-0.16, 4, "X")
part("Body", "metal", boxes([(V((0, 0.185 + 0.16 * h, 0.50 + h)), (0.135 - 0.02 * (q % 2), 0.145 - 0.02 * (q % 2), 0.0085), lean) for q, h in ((q, 0.0125 * q) for q in range(13))]))
part("Body", "dark", boxes([(V((0, 0.215, 0.70)), (0.115, 0.15, 0.085), lean), (V((0, 0.222, 0.75)), (0.10, 0.11, 0.03), lean)]), bevel=0.012)
part("Body", "black", sheet([[(u * 0.085, y, z + 0.05 * u * u) for u in (-1, -0.5, 0, 0.5, 1)] for y, z in ((0.39, 0.42), (0.35, 0.31), (0.22, 0.255), (0.05, 0.265))]), thick=0.006)
# Exhaust: header on the right, silencer under the tail.
part("Body", "steel", pipe([(0.02, 0.285, 0.685), (0.05, 0.37, 0.64), (0.10, 0.375, 0.53), (0.128, 0.27, 0.47), (0.132, 0.10, 0.52), (0.128, -0.10, 0.615), (0.115, -0.25, 0.70)], lambda t: 0.020 + 0.005 * t, 16))
part("Body", "metal", pipe([(0.118, -0.24, 0.695), (0.122, -0.30, 0.725), (0.125, -0.48, 0.795), (0.122, -0.60, 0.842)], lambda t: 0.034 + 0.018 * min(1, t * 5) - 0.008 * max(0, t - 0.9) * 10, 20))
part("Body", "black", pipe([(0.122, -0.595, 0.84), (0.120, -0.64, 0.858)], 0.030, 16))
# Shock absorber.
part("Body", "accent", lambda bm: tube(bm, [(V((0.0, -0.105, 0.46)) + V((0, 0.05, 0.27)) * (q / 60) + V((math.cos(q * 0.75) * 0.031, math.sin(q * 0.75) * 0.031, 0)), 0.0052, 0.0052) for q in range(61)], seg=6, up=UP))
part("Body", "steel", cyl((0, -0.08, 0.595), (0, 0.05, 0.27), 0.014, 0.28))

# --- Bodywork -------------------------------------------------------------------
part("Body", "black", lambda bm: tube(bm, [(V((0, 0.33, 0.90)), 0.055, 0.045), (V((0, 0.24, 0.90)), 0.095, 0.078), (V((0, 0.10, 0.875)), 0.092, 0.070), (V((0, 0.0, 0.86)), 0.070, 0.048)], up=UP), voxel=0.009, smooth=5, ratio=0.4)
part("Body", "steel", cyl((0, 0.235, 0.985), (0, 0.05, 1), 0.030, 0.022, 20))
part("Body", "seat", lambda bm: tube(bm, [(V((0, 0.235, 0.965)), 0.042, 0.016), (V((0, 0.13, 0.945)), 0.062, 0.030), (V((0, -0.05, 0.922)), 0.078, 0.040), (V((0, -0.28, 0.932)), 0.092, 0.040), (V((0, -0.50, 0.958)), 0.082, 0.034), (V((0, -0.60, 0.970)), 0.058, 0.020)], up=UP), voxel=0.008, smooth=4, ratio=0.4)
for s in (1, -1):
    # Radiator shroud, swept forward and out.
    part("Body", "main", sheet([[(s * a, y0, z0) for a, y0, z0 in row] for row in (
        ((0.098, 0.02, 0.905), (0.128, 0.20, 0.945), (0.150, 0.36, 0.955), (0.148, 0.455, 0.930)),
        ((0.106, 0.01, 0.860), (0.146, 0.20, 0.870), (0.176, 0.37, 0.860), (0.176, 0.475, 0.850)),
        ((0.108, 0.04, 0.800), (0.150, 0.21, 0.780), (0.180, 0.36, 0.750), (0.178, 0.440, 0.745)),
        ((0.112, 0.12, 0.745), (0.142, 0.23, 0.700), (0.164, 0.33, 0.655), (0.160, 0.385, 0.640)))]), thick=0.005)
    # Side panel, also the number plate.
    part("Body", "white", sheet([[(s * a, y0, z0) for a, y0, z0 in row] for row in (
        ((0.090, -0.03, 0.880), (0.106, -0.20, 0.895), (0.112, -0.38, 0.915), (0.098, -0.55, 0.940)),
        ((0.106, -0.05, 0.790), (0.136, -0.20, 0.800), (0.150, -0.37, 0.830), (0.122, -0.54, 0.885)),
        ((0.108, -0.09, 0.690), (0.140, -0.20, 0.705), (0.156, -0.33, 0.755), (0.130, -0.50, 0.842)))]), thick=0.005)
part("Body", "main", fender([(-0.40, 0.905), (-0.56, 0.930), (-0.72, 0.962), (-0.88, 0.985), (-1.0, 0.985)], [0.100, 0.098, 0.088, 0.072, 0.045], 0.036), thick=0.005)
part("Body", "red", boxes([((0, -0.965, 0.957), (0.055, 0.03, 0.024), None)]), bevel=0.006)

# --- Swing arm and chain --------------------------------------------------------
for s in (1, -1):
    part("Swing", "metal", lambda bm: tube(bm, [(PIVOT + V((s * 0.078, 0.02, 0)), 0.016, 0.030), (V((s * 0.095, -0.25, 0.415)), 0.017, 0.041), (V((s * 0.108, -0.55, 0.362)), 0.015, 0.031), (REAR + V((s * 0.108, -0.055, -0.004)), 0.013, 0.024)], seg=16, up=UP))
    part("Swing", "dark", boxes([(REAR + V((s * 0.126, -0.02, 0)), (0.012, 0.075, 0.036), None)]), bevel=0.004)
part("Swing", "metal", boxes([((0, -0.135, 0.425), (0.17, 0.075, 0.075), None)]), bevel=0.012)
part("Swing", "steel", lambda bm: (cyl(REAR, X, 0.011, 0.27)(bm), cyl(PIVOT, X, 0.013, 0.22)(bm)))
part("WheelRear", "dark", lambda bm: [cyl(REAR + X * 0.066, X, 0.098, 0.005, 48)(bm)] + [box(bm, REAR + V((0.066, math.cos(a) * 0.102, math.sin(a) * 0.102)), (0.005, 0.007, 0.012), Matrix.Rotation(a - math.pi / 2, 4, "X")) for a in (math.tau * q / 48 for q in range(48))])
sprocket = V((0.066, 0.035, 0.435))


def chain(bm):
    d = (sprocket - (REAR + X * 0.066))
    n = V((0, -d.z, d.y)).normalized()
    path = [REAR + X * 0.066 + n * 0.102 + d * (q / 40) - n * 0.066 * (q / 40) for q in range(41)] + [REAR + X * 0.066 - n * 0.102 + d * (q / 40) + n * 0.066 * (q / 40) - UP * 0.012 * math.sin(q / 40 * math.pi) for q in range(41)]
    ang = math.atan2(d.z, d.y)
    for i, p in enumerate(path):
        box(bm, p, (0.011 if i % 2 else 0.007, 0.0145, 0.009), Matrix.Rotation(ang, 4, "X"))


part("Swing", "gold", chain)
part("Body", "dark", cyl(sprocket, X, 0.038, 0.006, 20))
part("Swing", "black", boxes([((0.066, -0.10, 0.462), (0.03, 0.16, 0.01), Matrix.Rotation(0.05, 4, "X"))]), bevel=0.003)

# --- Assembly -------------------------------------------------------------------
objects = {}
for group, obs in pieces.items():
    bpy.ops.object.select_all(action="DESELECT")
    for ob in obs:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = ob.data.name = group
    uv, uv2 = ob.data.uv_layers.new(name="UVMap"), ob.data.uv_layers.new(name="Rest")
    for loop in ob.data.loops:
        c = ob.data.vertices[loop.vertex_index].co
        uv.data[loop.index].uv = (c.x, c.z)
        uv2.data[loop.index].uv = (c.y, 0)
    ob.data.transform(Matrix.Translation(-PIVOTS[group]))
    ob.location = PIVOTS[group]
    m = ob.modifiers.new("split", "EDGE_SPLIT")
    m.split_angle = math.radians(40)
    bpy.ops.object.modifier_apply(modifier="split")
    objects[group] = ob
    print("PART", group, sum(len(p.vertices) - 2 for p in ob.data.polygons), "tris")


def attach(child, parent):
    child.parent = objects[parent]
    child.location = child.location - PIVOTS[parent]


attach(objects["WheelFront"], "Slider")
attach(objects["Slider"], "Fork")
attach(objects["WheelRear"], "Swing")
for s, k in ((1, "R"), (-1, "L")):
    for name, pos, parent in (("Grip" + k, GRIP[s], "Fork"), ("Peg" + k, V((s * 0.18, -0.035, 0.392)), "Body")):
        e = bpy.data.objects.new(name, None)
        scene.collection.objects.link(e)
        e.location = pos
        attach(e, parent)
bpy.ops.export_scene.gltf(filepath=argv[0], export_format="GLB", export_yup=True, export_animations=False)
if len(argv) > 1:
    preview(argv[1], [("a", (2.6, 1.7, 1.15), (0, 0.03, 0.56), 52), ("b", (-2.9, -0.4, 0.95), (0, 0.03, 0.56), 50)], size=(800, 560))
