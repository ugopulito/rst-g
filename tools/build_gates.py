"""Models the gates of the time trial: stake, pennant, start arch and its banner.

blender --background --python tools/build_gates.py -- assets/props/gates.glb [preview.png]
Across the track is x, up is z. UVs are in metres for the tiling textures; the
second set covers a cloth from 0 to 1, for its dyed pattern and its sway.
"""
import math
import pathlib
import random
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import bpy
import bmesh
from mathutils import Vector as V, noise
from mesh_kit import preview, scene

argv = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete()
random.seed(5)
materials = {}
BURIED = 0.9


class Part:
    """Mesh under construction, with its UVs and one material per face."""

    def __init__(self, name):
        self.name, self.bm, self.slots = name, bmesh.new(), []
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.uv2 = self.bm.loops.layers.uv.new("Cloth")

    def face(self, verts, uvs, mat, uvs2=None):
        if mat not in self.slots:
            self.slots.append(mat)
        f = self.bm.faces.new(verts)
        f.material_index, f.smooth = self.slots.index(mat), True
        for i, loop in enumerate(f.loops):
            loop[self.uv].uv = uvs[i]
            loop[self.uv2].uv = (uvs2 or uvs)[i]

    def tube(self, pts, radius, mat, seg=12, caps=None, rough=0.0):
        """Tube along pts; caps is the material of the sawn ends."""
        rings, run = [], 0.0
        side = None
        for i, p in enumerate(pts):
            t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            if side is None:
                side = t.orthogonal().normalized()
            side = (side - t * side.dot(t)).normalized()
            up = t.cross(side)
            run += (p - pts[i - 1]).length if i else 0.0
            r = radius(run) if callable(radius) else radius
            ring = []
            for q in range(seg):
                a = math.tau * q / seg
                d = side * math.cos(a) + up * math.sin(a)
                k = 1.0 + rough * noise.noise(p * 2.3 + d * 0.9)
                ring.append(self.bm.verts.new(p + d * r * k))
            rings.append((ring, run, r))
        for (a, va, ra), (b, vb, _) in zip(rings, rings[1:]):
            w = math.tau * ra / seg
            for q in range(seg):
                n = (q + 1) % seg
                self.face((a[q], a[n], b[n], b[q]), ((q * w, va), ((q + 1) * w, va), ((q + 1) * w, vb), (q * w, vb)), mat)
        if caps:
            for ring, flip in ((rings[0][0], True), (rings[-1][0], False)):
                loop = ring[::-1] if flip else ring
                c = sum((v.co for v in loop), V()) / seg
                new = [self.bm.verts.new(v.co) for v in loop]
                self.face(new, [((v.co - c).length * math.cos(math.tau * i / seg), (v.co - c).length * math.sin(math.tau * i / seg)) for i, v in enumerate(new)], caps)

    def log(self, a, b, r0, r1, bow=0.03, seg=14):
        """Crooked trunk with knots, thinner towards b."""
        n = max(int((b - a).length / 0.16), 4)
        seed = V((random.random() * 50, 0, 0))
        pts = []
        for i in range(n + 1):
            t = i / n
            off = V((noise.noise(seed + V((t * 2.6, 0, 0))), noise.noise(seed + V((t * 2.6, 9, 0))), noise.noise(seed + V((t * 2.6, 0, 9)))))
            pts.append(a.lerp(b, t) + off * bow * math.sin(math.pi * min(t * 1.2, 1.0)) * 2.0)
        length = (b - a).length
        knots = [random.random() * length for _ in range(int(length * 0.8))]
        self.tube(pts, lambda s: (r0 + (r1 - r0) * s / length) * (1 + sum(0.13 * math.exp(-((s - k) / 0.05) ** 2) for k in knots)), "bark", seg, "rope", 0.18)

    def lashing(self, c, axis, r, turns=6, thick=0.010):
        """Rope wound around a log, slightly uneven."""
        axis = axis.normalized()
        u = axis.orthogonal().normalized()
        w = axis.cross(u)
        pts = []
        for i in range(turns * 14 + 1):
            a = math.tau * i / 14
            h = (i / 14 - turns / 2) * thick * 1.9
            pts.append(c + axis * h + (u * math.cos(a) + w * math.sin(a)) * (r + thick * 0.6 + 0.004 * noise.noise(V((a * 0.7, h * 30, 1)))))
        end = pts[-1]
        pts += [end + V((0.012, 0.01, -0.06)), end + V((0.02, 0.012, -0.15))]
        self.tube(pts, thick, "rope", 6)

    def cloth(self, at, across, down, size, shape, folds, mat="cloth"):
        """Sheet hanging from at; shape(u) is its height, folds(u, v) its relief."""
        nu, nv = max(int(size[0] / 0.05), 8), max(int(size[1] / 0.05), 8)
        out = across.cross(down).normalized()
        grid = [[self.bm.verts.new(at + across * u * size[0] + down * v * size[1] * shape(u) + out * folds(u, v))
                 for v in (j / nv for j in range(nv + 1))] for u in (i / nu for i in range(nu + 1))]
        for i in range(nu):
            for j in range(nv):
                q = ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))
                self.face([grid[a][b] for a, b in q], [(a / nu * size[0], b / nv * size[1] * shape(a / nu)) for a, b in q], mat, [(a / nu, b / nv) for a, b in q])

    def done(self):
        me = bpy.data.meshes.new(self.name)
        bmesh.ops.remove_doubles(self.bm, verts=[v for v in self.bm.verts if not v.link_faces], dist=0)
        self.bm.to_mesh(me)
        ob = bpy.data.objects.new(self.name, me)
        scene.collection.objects.link(ob)
        for s in self.slots:
            if s not in materials:
                materials[s] = bpy.data.materials.new(s)
            me.materials.append(materials[s])
        print("PART", self.name, sum(len(p.vertices) - 2 for p in me.polygons), "tris")
        return ob


Z = V((0, 0, 1))
# --- Stake and pennant: the origin is on the ground, the pennant flies towards +x.
stake = Part("Stake")
stake.log(V((0, 0, -BURIED)), V((0.02, 0, 2.55)), 0.052, 0.036)
for h in (2.40, 1.90):
    stake.lashing(V((0.015, 0, h)), Z, 0.042, 4, 0.007)
stake.done()
flag = Part("Flag")
flag.cloth(V((0.05, 0, 2.43)), V((1, 0, 0)), V((0, 0, -1)), (0.95, 0.56), lambda u: 1.0 - 0.72 * u,
           lambda u, v: 0.055 * u * math.sin(u * 8.0 + v * 1.5) + 0.012 * noise.noise(V((u * 5, v * 5, 0))))
flag.done()
# --- Start arch: two forked trunks, a cross beam, braces and lashings.
H, W = 4.55, 4.2
arch = Part("Arch")
for s in (-1, 1):
    arch.log(V((s * (W + 0.12), 0.0, -BURIED)), V((s * (W - 0.06), 0.02, H + 0.32)), 0.125, 0.085, 0.05, 18)
    arch.log(V((s * (W + 0.75), 0.75, -BURIED * 0.5)), V((s * W, 0.10, H * 0.62)), 0.065, 0.05)
    arch.log(V((s * W, -0.03, H * 0.70)), V((s * (W - 0.85), -0.12, H - 0.02)), 0.055, 0.045)
    arch.lashing(V((s * (W - 0.045), 0.0, H - 0.17)), Z, 0.105, 7, 0.013)
    arch.lashing(V((s * (W - 0.045), 0.0, H + 0.13)), Z, 0.100, 5, 0.013)
    arch.lashing(V((s * (W - 0.24), -0.13, H)), V((1, 0, 0)), 0.090, 6, 0.012)
    arch.lashing(V((s * (W - 0.01), 0.05, H * 0.62)), Z, 0.120, 6, 0.012)
arch.log(V((-W - 0.55, -0.13, H)), V((W + 0.6, -0.13, H + 0.03)), 0.088, 0.068, 0.045, 16)
for i in range(9):
    arch.lashing(V((-3.1 + i * 0.775, -0.13, H + 0.01)), V((1, 0, 0)), 0.083, 2, 0.007)
arch.done()
banner = Part("Banner")
banner.cloth(V((-3.15, -0.14, H - 0.08)), V((1, 0, 0)), V((0, 0, -1)), (6.3, 0.95),
             lambda u: 1.0 + 0.05 * math.sin(u * 23.0),
             lambda u, v: 0.05 * v * math.sin(u * 40.0 + 2.0 * noise.noise(V((u * 6, 0, 3)))) + 0.05 * math.sin(v * 2.6) + 0.02 * noise.noise(V((u * 20, v * 4, 0))))
banner.done()
bpy.ops.export_scene.gltf(filepath=argv[0], export_format="GLB", export_yup=True, export_animations=False)

if len(argv) > 1:
    tex = pathlib.Path(argv[0]).resolve().parent.parent / "textures"
    for slot, name, scale in (("bark", "eucalyptus_bark", 1.2), ("rope", "hessian_230", 6.0), ("cloth", "rough_linen", 2.0)):
        materials[slot].use_nodes = True
        nodes, links = materials[slot].node_tree.nodes, materials[slot].node_tree.links
        img, uv, size = nodes.new("ShaderNodeTexImage"), nodes.new("ShaderNodeUVMap"), nodes.new("ShaderNodeVectorMath")
        img.image, uv.uv_map = bpy.data.images.load(str(tex / name / f"{name}_diff.jpg")), "UVMap"
        size.operation, size.inputs[1].default_value = "SCALE", (0, 0, 0)
        size.inputs["Scale"].default_value = scale
        links.new(uv.outputs[0], size.inputs[0])
        links.new(size.outputs[0], img.inputs[0])
        links.new(img.outputs[0], nodes["Principled BSDF"].inputs["Base Color"])
    for name in ("Stake", "Flag"):
        bpy.data.objects[name].location = (1.5, -3.0, 0)
    preview(argv[1], [("arch", (2.5, -12.0, 2.0), (0.3, 0, 2.3), 38), ("near", (2.2, -4.2, 3.3), (3.6, 0, 4.1), 35)], samples=16, size=(800, 520))
