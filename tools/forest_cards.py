"""Second step of the forest: photographs the sprays (from above and from the side)
and whole trees, as colour and normal pictures for flat cards.

Run: blender -b --factory-startup --disable-autoexec -P tools/forest_cards.py -- <work folder> <sprays | trees>
"""
import json
import pathlib
import sys

import bpy
import numpy as np
from mathutils import Matrix

OUT, WHAT = pathlib.Path(sys.argv[-2]), sys.argv[-1]
SPECIES = {"pine": "pine_branch", "fir": "Cylinder"}
TREES = ["pine_01", "pine_02", "pine_03", "pine_05", "pine_sapling_medium_c",
         "silver_fir_01", "silver_fir_03", "silver_fir_05", "fir_sapling_medium_a", "fir_sapling_medium_b"]
with bpy.data.libraries.load(str(OUT / "twigs.blend")) as (src, dst):
    dst.meshes = [m for m in src.meshes if m.startswith("spray_")]
sprays = {m["source"]: m for m in dst.meshes}
scene = bpy.context.scene
for o in list(scene.objects):
    bpy.data.objects.remove(o)
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 24
scene.cycles.use_denoising = False
scene.cycles.transparent_max_bounces = 32
scene.render.threads_mode = "FIXED"
scene.render.threads = 6
scene.render.film_transparent = True
scene.render.filter_size = 0.8
scene.display_settings.display_device = "sRGB"
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
cam.data.type = "ORTHO"
scene.collection.objects.link(cam)
scene.camera = cam

looks = {}


def look(mat, normals):
    """Same colours and cut-outs, without light; or the normals, as colours."""
    key = (mat.name, normals)
    if key in looks:
        return looks[key]
    m = mat.copy()
    t = m.node_tree
    out = next(n for n in t.nodes if n.bl_idname == "ShaderNodeOutputMaterial" and n.is_active_output)
    bsdf = next((n for n in t.nodes if n.bl_idname == "ShaderNodeBsdfPrincipled"), None)
    glow, clear, mix = (t.nodes.new(k) for k in ("ShaderNodeEmission", "ShaderNodeBsdfTransparent", "ShaderNodeMixShader"))
    if normals:
        geo, half = t.nodes.new("ShaderNodeNewGeometry"), t.nodes.new("ShaderNodeVectorMath")
        half.operation = "MULTIPLY_ADD"
        half.inputs[1].default_value = half.inputs[2].default_value = (0.5, 0.5, 0.5)
        t.links.new(geo.outputs["Normal"], half.inputs[0])
        t.links.new(half.outputs[0], glow.inputs["Color"])
    else:
        ao, mul = t.nodes.new("ShaderNodeAmbientOcclusion"), t.nodes.new("ShaderNodeVectorMath")
        ao.samples = 4
        ao.inputs["Distance"].default_value = 0.25
        mul.operation = "SCALE"
        up = t.nodes.new("ShaderNodeMapRange")
        up.inputs["To Min"].default_value = 0.45
        base = bsdf.inputs["Base Color"]
        if base.links:
            t.links.new(base.links[0].from_socket, mul.inputs[0])
        t.links.new(ao.outputs["AO"], up.inputs["Value"])
        t.links.new(up.outputs[0], mul.inputs["Scale"])
        t.links.new(mul.outputs[0], glow.inputs["Color"])
    alpha = bsdf.inputs["Alpha"]
    mix.inputs[0].default_value = 1.0
    if alpha.links:
        t.links.new(alpha.links[0].from_socket, mix.inputs[0])
    t.links.new(clear.outputs[0], mix.inputs[1])
    t.links.new(glow.outputs[0], mix.inputs[2])
    t.links.new(mix.outputs[0], out.inputs["Surface"])
    for k in list(out.inputs["Displacement"].links):
        t.links.remove(k)
    looks[key] = m
    return m


def shoot(name, w, h):
    """Two pictures of the scene: colour with coverage, then normals. Colours bleed under the cut-outs."""
    scene.render.resolution_x, scene.render.resolution_y, scene.render.resolution_percentage = w, h, 100
    meshes = {o.data for o in scene.objects if o.type == "MESH"}
    real = {m: list(m.materials) for m in meshes}
    alpha = None
    for normals in (False, True):
        for m in meshes:
            for k, mat in enumerate(real[m]):
                if mat:
                    m.materials[k] = look(mat, normals)
        scene.view_settings.view_transform = "Raw" if normals else "Standard"
        path = str(OUT / f"{name}_{'nor' if normals else 'diff'}.png")
        scene.render.image_settings.file_format = "PNG"
        scene.render.image_settings.color_mode = "RGBA"
        scene.render.filepath = path
        bpy.ops.render.render(write_still=True)
        img = bpy.data.images.load(path)
        img.colorspace_settings.name = "Non-Color"
        px = np.empty(w * h * 4, np.float32)
        img.pixels.foreach_get(px)
        px = px.reshape(h, w, 4)
        rgb, a = px[..., :3] * (px[..., 3:] > 0.3), (px[..., 3] > 0.3).astype(np.float32)
        for _ in range(24):
            s = sum(np.roll(rgb, d, ax) for d in (-1, 1) for ax in (0, 1))
            c = sum(np.roll(a, d, ax) for d in (-1, 1) for ax in (0, 1))
            new = (a == 0) & (c > 0)
            rgb[new] = s[new] / c[new][:, None]
            a[new] = 1
        rgb[a == 0] = rgb[px[..., 3] > 0.3].mean(0)
        alpha = px[..., 3].copy() if alpha is None else alpha
        px[..., :3], px[..., 3] = rgb, alpha
        img.pixels.foreach_set(px.ravel())
        img.save()
        print("SAVED", path)
    for m in meshes:
        for k, mat in enumerate(real[m]):
            m.materials[k] = mat


def put(mesh, matrix):
    o = bpy.data.objects.new("o", mesh)
    o.matrix_world = matrix
    scene.collection.objects.link(o)
    return o


def clean():
    for o in list(scene.objects):
        if o != cam:
            bpy.data.objects.remove(o)


# Seen from the side: X of the picture stays the length of the spray.
SIDE = Matrix(((0, 1, 0, 0), (0, 0, 1, 0), (1, 0, 0, 0), (0, 0, 0, 1)))
TOP = Matrix(((0, 1, 0, 0), (-1, 0, 0, 0), (0, 0, 1, 0), (0, 0, 0, 1)))
if WHAT == "sprays":
    cards = {}
    for sp, prefix in SPECIES.items():
        clean()
        keys = sorted(k for k in sprays if k.startswith(prefix))
        for n, key in enumerate(keys):
            co = np.empty(len(sprays[key].vertices) * 3, np.float32)
            sprays[key].vertices.foreach_get("co", co)
            co = co.reshape(-1, 3)
            lo, hi = co.min(0), co.max(0)
            size = max(hi[1] - lo[1], hi[0] - lo[0], hi[2] - lo[2]) * 1.02
            mid = (lo + hi) / 2
            for side, view in enumerate((TOP, SIDE)):
                col, row = (n % 4) , (n // 4) * 2 + side
                put(sprays[key], Matrix.Translation((col + 0.5, row + 0.5, 0)) @ Matrix.Scale(1 / size, 4) @ view @ Matrix.Translation(-mid.astype(float)))
            # Mean height of the spray over a 3 x 3 grid (across, along), to bend the card.
            grid = [[float(co[(np.abs(co[:, 0] - x) < (hi[0] - lo[0]) / 3) & (np.abs(co[:, 1] - y) < (hi[1] - lo[1]) / 3)][:, 2].mean()) if ((np.abs(co[:, 0] - x) < (hi[0] - lo[0]) / 3) & (np.abs(co[:, 1] - y) < (hi[1] - lo[1]) / 3)).any() else float(mid[2])
                     for x in (lo[0], mid[0], hi[0])] for y in (lo[1], mid[1], hi[1])]
            cards[key] = dict(species=sp, col=n % 4, row=(n // 4) * 2, size=float(size), mid=[float(v) for v in mid], lo=[float(v) for v in lo], hi=[float(v) for v in hi], grid=grid)
        cam.location, cam.rotation_euler, cam.data.ortho_scale = (2, 2, 20), (0, 0, 0), 4
        shoot(f"{sp}_sprays", 2048, 2048)
    (OUT / "cards.json").write_text(json.dumps(cards))
else:
    info = {}
    for n, t in enumerate(TREES):
        d = np.load(OUT / f"{t}.npz")
        co = d["co"]
        me = bpy.data.meshes.new(t)
        me.from_pydata(co, [], np.arange(len(co)).reshape(-1, 3).tolist())
        uv = me.uv_layers.new(name="UVMap")
        uv.data.foreach_set("uv", d["uv"].ravel())
        names = sorted(set(d["mat"]))
        # Plain wood colours are enough at this distance.
        for k in names:
            m = bpy.data.materials.new("wood_" + k)
            m.use_nodes = True
            pine = "pine" in t
            m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.20, 0.115, 0.07, 1) if pine else (0.12, 0.10, 0.085, 1)
            rgb = m.node_tree.nodes.new("ShaderNodeRGB")
            rgb.outputs[0].default_value = m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value
            m.node_tree.links.new(rgb.outputs[0], m.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
            me.materials.append(m)
        me.polygons.foreach_set("material_index", np.array([names.index(k) for k in d["mat"]], np.int32))
        ends = np.array([[*m[:3, 3]] for m in d["at"]])
        reach = max(np.abs(np.concatenate([co, ends])[:, 0]).max(), 1.0) + (0.4 if "pine" in t else 1.2)
        top = max(co[:, 2].max(), ends[:, 2].max()) + 0.5
        # Tiles of 512 x 1024: 1 wide, 2 high.
        size = max(reach * 2, top / 2)
        at = Matrix.Translation((n % 5 + 0.5, (n // 5) * 2, 0)) @ Matrix.Scale(1 / size, 4) @ Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, -1, 0, 0), (0, 0, 0, 1)))
        put(me, at)
        for k, m in zip(d["kind"], d["at"]):
            put(sprays[str(k)], at @ Matrix(m.tolist()))
        info[t] = dict(col=n % 5, row=n // 5, width=float(size), height=float(size * 2))
    cam.location, cam.rotation_euler, cam.data.ortho_scale = (2.5, 2, 20), (0, 0, 0), 5
    shoot("trees_far", 2560, 2048)
    (OUT / "trees_far.json").write_text(json.dumps(info))
