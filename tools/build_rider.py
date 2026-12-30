"""Models the motocross rider and its skeleton, then exports a glTF binary.

Run: blender --background --python tools/build_rider.py -- <out.glb> [preview.png]
Rest pose: arms at 45 degrees, facing -Y (which becomes +Z in Godot).
UVMap stores the rest position (x, z) and UV2 (y, part) for the rider shader.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector as V, noise

argv = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from mesh_kit import ball, box, finish, preview, scene, tube  # noqa: E402

J = {
    "hips": V((0, 0.0, 0.98)), "spine": V((0, 0.005, 1.10)), "chest": V((0, 0.01, 1.27)),
    "neck": V((0, 0.02, 1.49)), "head": V((0, 0.0, 1.58)), "head_end": V((0, 0.0, 1.84)),
}
for s, k in ((1, "L"), (-1, "R")):
    J["arm" + k] = V((s * 0.185, 0.015, 1.43))
    J["fore" + k] = V((s * 0.385, 0.03, 1.23))
    J["hand" + k] = V((s * 0.565, 0.01, 1.05))
    J["hand_end" + k] = V((s * 0.635, 0.0, 0.98))
    J["thigh" + k] = V((s * 0.10, 0.0, 0.95))
    J["shin" + k] = V((s * 0.115, -0.012, 0.52))
    J["foot" + k] = V((s * 0.12, 0.025, 0.10))
    J["toe" + k] = V((s * 0.13, -0.19, 0.03))
BONES = [("hips", "hips", "spine", None), ("spine", "spine", "chest", "hips"), ("chest", "chest", "neck", "spine"),
         ("neck", "neck", "head", "chest"), ("head", "head", "head_end", "neck")]
for k in "LR":
    BONES += [("arm" + k, "arm" + k, "fore" + k, "chest"), ("fore" + k, "fore" + k, "hand" + k, "arm" + k),
              ("hand" + k, "hand" + k, "hand_end" + k, "fore" + k), ("thigh" + k, "thigh" + k, "shin" + k, "hips"),
              ("shin" + k, "shin" + k, "foot" + k, "thigh" + k), ("foot" + k, "foot" + k, "toe" + k, "shin" + k)]


def mix(a, b, t):
    return J[a].lerp(J[b], t) if isinstance(a, str) else a.lerp(b, t)


def crease(p, centre, axis, reach, wave, depth):
    """Rings of folds around a joint, broken up by noise."""
    d = p - centre
    fall = max(0.0, 1.0 - d.length / reach)
    n = noise.noise(p * 14.0)
    return depth * fall * math.sin((d.dot(axis) + 0.018 * n) * wave) * (0.6 + 0.8 * abs(noise.noise(p * 9.0 + V((3, 1, 2)))))


parts = {}

# Jersey: loose, over a chest protector.
bm = bmesh.new()
tube(bm, [(V((0, 0.005, 0.89)), 0.190, 0.146), (V((0, 0.005, 0.98)), 0.187, 0.140), (V((0, 0.0, 1.08)), 0.170, 0.126),
          (V((0, 0.0, 1.20)), 0.176, 0.128), (V((0, 0.0, 1.31)), 0.196, 0.140), (V((0, 0.01, 1.39)), 0.196, 0.130),
          (V((0, 0.015, 1.455)), 0.158, 0.104), (V((0, 0.018, 1.495)), 0.098, 0.084), (V((0, 0.018, 1.53)), 0.068, 0.070)])
for s, k in ((1, "L"), (-1, "R")):
    a, e, h = J["arm" + k], J["fore" + k], J["hand" + k]
    ball(bm, a + V((-s * 0.012, 0, -0.014)), (0.083, 0.084, 0.078))
    tube(bm, [(mix(a, e, 0.04), 0.068, 0.072), (mix(a, e, 0.25), 0.066, 0.068), (mix(a, e, 0.65), 0.056, 0.058), (e, 0.056, 0.058),
              (mix(e, h, 0.3), 0.055, 0.056), (mix(e, h, 0.7), 0.044, 0.045), (mix(e, h, 0.93), 0.036, 0.037)])


def jersey_folds(p):
    f = 0.0035 * noise.noise(p * 7.0) + crease(p, V((0, 0, 1.03)), V((0.25, 0, 1)), 0.20, 190, 0.006)
    for s, k in ((1, "L"), (-1, "R")):
        axis = V((s, 0, -1)).normalized()
        f += crease(p, J["fore" + k], axis, 0.13, 210, 0.006) + crease(p, J["arm" + k], axis, 0.12, 170, 0.004)
        f += crease(p, J["hand" + k], axis, 0.10, 260, 0.004)
    return f


parts["jersey"] = finish("jersey", bm, folds=jersey_folds)

# Pants with moulded knees, tucked into the boots.
bm = bmesh.new()
tube(bm, [(V((0, 0.005, 1.03)), 0.152, 0.106), (V((0, 0.005, 0.96)), 0.172, 0.124), (V((0, 0.01, 0.88)), 0.172, 0.126), (V((0, 0.01, 0.83)), 0.13, 0.10)])
for s, k in ((1, "L"), (-1, "R")):
    a, e, h = J["thigh" + k], J["shin" + k], J["foot" + k]
    ball(bm, a + V((s * 0.0, 0.045, -0.02)), (0.096, 0.095, 0.105))
    tube(bm, [(mix(a, e, 0.0), 0.090, 0.098), (mix(a, e, 0.3), 0.088, 0.096), (mix(a, e, 0.7), 0.074, 0.080), (e, 0.066, 0.072),
              (mix(e, h, 0.2), 0.064, 0.070), (mix(e, h, 0.5), 0.055, 0.060)])
    ball(bm, e + V((0, -0.030, 0.005)), (0.056, 0.052, 0.090))


def pants_folds(p):
    f = 0.003 * noise.noise(p * 7.0 + V((5, 5, 5)))
    for k in "LR":
        back = max(0.0, min(1.0, (p.y + 0.02) * 12))
        f += crease(p, J["shin" + k] + V((0, 0.03, 0)), V((0, 0, 1)), 0.13, 200, 0.006) * back
        f += crease(p, J["thigh" + k], V((0.3, 0, 1)), 0.15, 160, 0.005)
    return f


parts["pants"] = finish("pants", bm, folds=pants_folds)

# Boots: stiff shaft, shin plate, buckles and a thick sole.
bm = bmesh.new()
hard = bmesh.new()
for s, k in ((1, "L"), (-1, "R")):
    e, h, t = J["shin" + k], J["foot" + k], J["toe" + k]
    tube(bm, [(mix(e, h, 0.30), 0.072, 0.078), (mix(e, h, 0.45), 0.071, 0.077), (mix(e, h, 0.75), 0.058, 0.064), (h + V((0, 0.0, 0.03)), 0.053, 0.066), (h + V((0, 0.0, -0.05)), 0.048, 0.066)])
    fx = h.x + s * 0.004
    tube(bm, [(V((fx, 0.095, 0.065)), 0.036, 0.034), (V((fx, 0.05, 0.075)), 0.046, 0.052), (V((fx, -0.03, 0.078)), 0.050, 0.055),
              (V((fx + s * 0.004, -0.11, 0.062)), 0.053, 0.042), (V((fx + s * 0.004, -0.18, 0.052)), 0.047, 0.032), (V((fx, -0.215, 0.048)), 0.028, 0.022)], up=V((0, 0, 1)))
    ball(bm, mix(e, h, 0.55) + V((0, -0.030, 0)), (0.050, 0.046, 0.150))
    for z, y in ((0.36, 0.0), (0.28, 0.005), (0.20, 0.015), (0.115, -0.045)):
        box(hard, V((h.x + s * 0.060, y, z)), (0.014, 0.070, 0.017), Matrix.Rotation(s * 0.12, 4, "Y"))
        box(hard, V((h.x + s * 0.067, y - 0.018, z)), (0.012, 0.024, 0.026), Matrix.Rotation(s * 0.12, 4, "Y"))
    sole = [(V((fx, 0.105, 0.019)), 0.036, 0.018), (V((fx, 0.05, 0.018)), 0.043, 0.019), (V((fx, -0.03, 0.017)), 0.045, 0.017),
            (V((fx + s * 0.004, -0.12, 0.018)), 0.054, 0.018), (V((fx + s * 0.003, -0.19, 0.021)), 0.045, 0.016), (V((fx, -0.225, 0.026)), 0.026, 0.012)]
    tube(hard, sole, seg=16, up=V((0, 0, 1)))
parts["boots"] = finish("boots", bm, voxel=0.007, smooth=3)
parts["boot_trim"] = finish("boot_trim", hard, voxel=0, ratio=1, bevel=0.003)

# Gloves closed around a bar that runs along Y.
bm = bmesh.new()
GRIP = {}
for s, k in ((1, "L"), (-1, "R")):
    w = J["hand" + k]
    d = V((s, 0, -1)).normalized()
    n = V((-s, 0, -1)).normalized()
    bar = w + d * 0.082 + n * 0.036
    GRIP[k] = bar
    tube(bm, [(w - d * 0.035, 0.036, 0.030), (w - d * 0.005, 0.034, 0.027), (w + d * 0.025, 0.042, 0.024), (w + d * 0.072, 0.047, 0.021), (w + d * 0.092, 0.043, 0.016)], seg=20, up=-n)
    for q in range(4):
        y = -0.034 + q * 0.0225
        r = 0.0112 - 0.0008 * (q == 3)
        ring = []
        for a in range(0, 9):
            ang = math.radians(-20 + a * 32)
            ring.append((bar + V((0, y, 0)) + (-n * math.cos(ang) + d * math.sin(ang)) * 0.029, r, r))
        tube(bm, ring, seg=10, up=V((0, 1, 0)))
    tube(bm, [(w + d * 0.02 + V((0, -0.030, 0)), 0.016, 0.016), (w + d * 0.045 + n * 0.018 + V((0, -0.050, 0)), 0.0145, 0.0145),
              (bar - d * 0.028 + n * 0.012 + V((0, -0.046, 0)), 0.013, 0.013), (bar - d * 0.012 + n * 0.030 + V((0, -0.040, 0)), 0.011, 0.011)], seg=12, up=V((1, 0, 0)))
parts["gloves"] = finish("gloves", bm, voxel=0.0042, smooth=3, ratio=0.22)

# Helmet: shell with an eye port, chin bar, peak; goggles behind the port.
HC = V((0, 0.0, 1.685))
bm = bmesh.new()
bmesh.ops.create_uvsphere(bm, u_segments=64, v_segments=40, radius=1)
for v in bm.verts:
    c = v.co
    # Longer at the back, flatter on the sides, lower at the nape.
    v.co = V((c.x * 0.130, c.y * (0.148 if c.y < 0 else 0.160), c.z * (0.148 if c.z > 0 else 0.155)))
port = [f for f in bm.faces if f.calc_center_median().y < -0.055 and -0.052 < f.calc_center_median().z < 0.046]
neck = [f for f in bm.faces if f.calc_center_median().z < -0.118]
bmesh.ops.delete(bm, geom=list(set(port + neck)), context="FACES")
for v in bm.verts:
    v.co += HC
helmet = finish("helmet", bm, voxel=0, ratio=1)
m = helmet.modifiers.new("t", "SOLIDIFY")
m.thickness, m.offset = 0.012, 1
bpy.context.view_layer.objects.active = helmet
bpy.ops.object.modifier_apply(modifier="t")
bm = bmesh.new()
arc = []
for q in range(15):
    a = math.radians(-78 + q * 156 / 14)
    f = math.cos(a)
    arc.append((HC + V((math.sin(a) * 0.127, -0.040 - 0.158 * f ** 1.5, -0.094 - 0.010 * f)), 0.013 + 0.004 * f, 0.044 - 0.010 * f))
tube(bm, arc, seg=16, up=V((0, 0, 1)))
# Mouth vent, nose guard and side intakes.
box(bm, HC + V((0, -0.203, -0.098)), (0.060, 0.012, 0.030))
for s in (1, -1):
    tube(bm, [(HC + V((s * 0.118, -0.060, -0.060)), 0.010, 0.030), (HC + V((s * 0.128, 0.02, -0.065)), 0.012, 0.036), (HC + V((s * 0.112, 0.10, -0.050)), 0.008, 0.022)], seg=12, up=V((0, 0, 1)))
    tube(bm, [(HC + V((s * 0.062, -0.10, 0.108)), 0.012, 0.010), (HC + V((s * 0.070, 0.0, 0.132)), 0.016, 0.010), (HC + V((s * 0.050, 0.10, 0.112)), 0.008, 0.006)], seg=12, up=V((0, 0, 1)))
parts["chin"] = finish("chin", bm, voxel=0.006, smooth=5, ratio=0.4)
bm = bmesh.new()
grid = []
for i in range(9):
    row = []
    for j in range(17):
        u, w = i / 8, (j / 8 - 1)
        half = 0.104 - 0.018 * u - 0.014 * u * u
        y = -0.095 - 0.155 * u + 0.030 * w * w * (1 - 0.2 * u)
        z = 0.092 + 0.035 * u - 0.012 * u * u - 0.024 * w ** 4 - 0.014 * w * w + (0.007 if abs(w) < 0.3 else 0.0)
        row.append(bm.verts.new(HC + V((w * half, y, z))))
    grid.append(row)
for a, b in zip(grid, grid[1:]):
    for q in range(16):
        bm.faces.new((a[q], a[q + 1], b[q + 1], b[q]))
parts["peak"] = finish("peak", bm, voxel=0, ratio=1)
m = parts["peak"].modifiers.new("t", "SOLIDIFY")
m.thickness = 0.005
bpy.context.view_layer.objects.active = parts["peak"]
bpy.ops.object.modifier_apply(modifier="t")
parts["helmet"] = helmet


def visor(name, half, low, high, bulge, thick):
    bm = bmesh.new()
    rows = []
    for i in range(9):
        row = []
        for j in range(25):
            u, w = i / 8 * 2 - 1, j / 12 - 1
            a = w * math.radians(66)
            z = (low + high) / 2 + u * (high - low) / 2 * (1 - 0.18 * w ** 6) - (0.012 * (1 - abs(w) * 4) if u < 0 and abs(w) < 0.25 else 0) * u
            row.append(bm.verts.new(HC + V((math.sin(a) * half, -math.cos(a) * bulge + 0.004 * u * u, z))))
        rows.append(row)
    for a, b in zip(rows, rows[1:]):
        for q in range(24):
            bm.faces.new((a[q], a[q + 1], b[q + 1], b[q]))
    ob = finish(name, bm, voxel=0, ratio=1)
    m = ob.modifiers.new("t", "SOLIDIFY")
    m.thickness, m.offset = thick, 0
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.modifier_apply(modifier="t")
    return ob


parts["goggles"] = visor("goggles", 0.122, -0.056, 0.050, 0.138, 0.020)
parts["lens"] = visor("lens", 0.112, -0.040, 0.034, 0.153, 0.004)
bm = bmesh.new()
ball(bm, HC + V((0, 0.012, -0.015)), (0.112, 0.125, 0.128))
tube(bm, [(J["neck"] + V((0, 0, -0.04)), 0.062, 0.062), (J["head"] + V((0, 0, 0.03)), 0.060, 0.064)])
parts["balaclava"] = finish("balaclava", bm, voxel=0.012, ratio=0.3)

# --- Skeleton and weights -------------------------------------------------------
arm = bpy.data.armatures.new("Skeleton")
rig = bpy.data.objects.new("Rider", arm)
scene.collection.objects.link(rig)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode="EDIT")
for name, a, b, parent in BONES:
    eb = arm.edit_bones.new(name)
    eb.head, eb.tail = J[a], J[b]
    eb.roll = 0
    if parent:
        eb.parent = arm.edit_bones[parent]
bpy.ops.object.mode_set(mode="OBJECT")
ENDS = {n: (J[a], J[b]) for n, a, b, _ in BONES}
HEAD = ["head"]
ALLOWED = {
    "jersey": ["hips", "spine", "chest", "neck"] + [b + k for b in ("arm", "fore") for k in "LR"],
    "pants": ["hips", "spine"] + [b + k for b in ("thigh", "shin") for k in "LR"],
    "boots": [b + k for b in ("shin", "foot") for k in "LR"], "boot_trim": [b + k for b in ("shin", "foot") for k in "LR"],
    "gloves": ["handL", "handR"], "balaclava": ["neck", "head"],
}


def seg_dist(p, a, b):
    t = max(0.0, min(1.0, (p - a).dot(b - a) / (b - a).length_squared))
    return (p - a.lerp(b, t)).length


for index, (name, ob) in enumerate(parts.items()):
    bones = ALLOWED.get(name, HEAD)
    groups = {b: ob.vertex_groups.new(name=b) for b in bones}
    for v in ob.data.vertices:
        w = {}
        for b in bones:
            # Never let one side pull the other.
            if b[-1] in "LR" and v.co.x * (1 if b[-1] == "L" else -1) < -0.02:
                continue
            w[b] = 1.0 / (seg_dist(v.co, *ENDS[b]) + 0.012) ** (5 if name != "boot_trim" else 9)
        best = sorted(w.items(), key=lambda i: -i[1])[:4]
        total = sum(x for _, x in best)
        for b, x in best:
            groups[b].add([v.index], x / total, "REPLACE")
    uv = ob.data.uv_layers.new(name="UVMap") if not ob.data.uv_layers else ob.data.uv_layers[0]
    uv2 = ob.data.uv_layers.new(name="Rest")
    for loop in ob.data.loops:
        c = ob.data.vertices[loop.vertex_index].co
        uv.data[loop.index].uv = (c.x, c.z)
        uv2.data[loop.index].uv = (c.y, index)
    ob.parent = rig
    mod = ob.modifiers.new("Armature", "ARMATURE")
    mod.object = rig
    print("PART", name, len(ob.data.polygons), "faces")

COLOURS = {"jersey": (0.02, 0.12, 0.55), "pants": (0.03, 0.03, 0.035), "boots": (0.65, 0.65, 0.63), "boot_trim": (0.02, 0.02, 0.02), "gloves": (0.05, 0.05, 0.05),
           "helmet": (0.8, 0.8, 0.78), "chin": (0.8, 0.8, 0.78), "peak": (0.02, 0.12, 0.55), "goggles": (0.02, 0.02, 0.02), "lens": (0.25, 0.10, 0.02), "balaclava": (0.02, 0.02, 0.02)}
for name, ob in parts.items():
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*COLOURS[name], 1)
    bsdf.inputs["Roughness"].default_value = 0.12 if name == "lens" else 0.35 if name in ("helmet", "chin", "peak") else 0.8
    ob.data.materials.append(mat)
print("GRIP", {k: tuple(round(c, 4) for c in v) for k, v in GRIP.items()})
bpy.ops.export_scene.gltf(filepath=argv[0], export_format="GLB", export_yup=True, export_animations=False, export_apply=False)

if len(argv) > 1:
    preview(argv[1], [("a", (1.5, -3.6, 1.5), (0, 0, 0.93), 50), ("b", (0.55, -1.0, 1.75), (0, 0, 1.62), 50)])
