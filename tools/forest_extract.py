"""First step of the forest: takes the Poly Haven "Pine Forest" scene (CC0) apart.

Run: blender -b --factory-startup --disable-autoexec polyhaven_pine_fir_forest.blend -P tools/forest_extract.py -- <work folder>
Writes one .npz per tree (wood, and the place of every spray), and twigs.blend with
the sprays, ready to be photographed by tools/forest_cards.py.
"""
import pathlib
import sys

import bpy
import numpy as np

OUT = pathlib.Path(sys.argv[sys.argv.index("--") + 1])
OUT.mkdir(parents=True, exist_ok=True)
TREES = ["pine_01", "pine_02", "pine_03", "pine_05", "silver_fir_01", "silver_fir_03", "silver_fir_05",
         "fir_sapling_medium_a", "fir_sapling_medium_b", "pine_sapling_medium_c"]
scene = bpy.data.scenes["trees"]
bpy.context.window.scene = scene


def show(layer):
    layer.exclude = layer.hide_viewport = layer.collection.hide_viewport = False
    for c in layer.children:
        show(c)


def split(group):
    """Mutes the last "Realize Instances" of a node group, to get the sprays one by one."""
    seen, todo = set(), [n for n in group.nodes if n.bl_idname == "NodeGroupOutput"]
    while todo:
        n = todo.pop()
        if n in seen:
            continue
        seen.add(n)
        if n.bl_idname == "GeometryNodeRealizeInstances":
            n.mute = True
            continue
        todo += [k.from_node for i in n.inputs if i.type == "GEOMETRY" for k in i.links]


def arrays(mesh, m=None):
    """Corners of the triangles: place, normal, texture place, material."""
    mesh.calc_loop_triangles()
    n = len(mesh.loop_triangles)
    loops, poly = np.empty(n * 3, np.int32), np.empty(n, np.int32)
    mesh.loop_triangles.foreach_get("loops", loops)
    mesh.loop_triangles.foreach_get("polygon_index", poly)
    vert = np.empty(len(mesh.loops), np.int32)
    mesh.loops.foreach_get("vertex_index", vert)
    co, nor = np.empty(len(mesh.vertices) * 3, np.float32), np.empty(len(mesh.loops) * 3, np.float32)
    mesh.vertices.foreach_get("co", co)
    mesh.corner_normals.foreach_get("vector", nor)
    co, nor = co.reshape(-1, 3)[vert][loops], nor.reshape(-1, 3)[loops]
    uv = np.zeros((len(mesh.loops), 2), np.float32)
    for a in [mesh.attributes["UVMap"]] if "UVMap" in mesh.attributes else mesh.attributes:
        if a.domain == "CORNER" and a.data_type in ("FLOAT2", "FLOAT_VECTOR") and not a.name.startswith((".", "custom")):
            k = 2 if a.data_type == "FLOAT2" else 3
            d = np.empty(len(mesh.loops) * k, np.float32)
            a.data.foreach_get("vector", d)
            uv = d.reshape(-1, k)[:, :2]
            break
    mat = np.empty(len(mesh.polygons), np.int32)
    mesh.polygons.foreach_get("material_index", mat)
    if m is not None:
        m = np.array(m)
        co = co @ m[:3, :3].T + m[:3, 3]
        nor = nor @ np.linalg.inv(m[:3, :3])
        nor /= np.maximum(np.linalg.norm(nor, axis=1, keepdims=True), 1e-9)
    names = np.array([x.name if x else "" for x in mesh.materials] or [""])
    # Share of the scanned foot of the trunk, painted by the artist.
    col = np.zeros(len(mesh.loops), np.float32)
    a = mesh.attributes.get("Col")
    if a:
        d = np.empty(len(a.data) * 4, np.float32)
        a.data.foreach_get("color", d)
        d = d[::4]
        col = d[vert] if a.domain == "POINT" else d
    return co, nor, uv[loops], names[np.clip(mat[poly], 0, len(names) - 1)], col[loops]


show(scene.view_layers[0].layer_collection)
for o in scene.objects:
    o.hide_viewport = o.name not in TREES
    if o.name in TREES:
        for m in o.modifiers:
            split(m.node_group)
graph = bpy.context.evaluated_depsgraph_get()
sprays, wood, places, kinds = {}, {t: [] for t in TREES}, {t: [] for t in TREES}, {}
for i in graph.object_instances:
    o = i.object
    if not i.is_instance:
        continue
    tree = i.parent.original
    if tree.name not in TREES:
        continue
    local = tree.matrix_world.inverted() @ i.matrix_world
    key = o.data.name
    if key not in kinds:
        me = bpy.data.meshes.new_from_object(o)
        mats = [m.name for m in me.materials if m]
        # The skeleton itself comes as an instance, named after its curve.
        kinds[key] = "twig" if any("twig" in m for m in mats) and not key.startswith("NurbsPath") else "wood"
        me["source"] = key
        sprays[key] = me
        box = np.array([v.co for v in me.vertices]) if len(me.vertices) else np.zeros((1, 3))
        print("KIND", key, kinds[key], len(me.polygons), mats, box.min(0).round(2), box.max(0).round(2))
    if kinds[key] == "twig":
        places[tree.name].append((key, np.array(local)))
    else:
        wood[tree.name].append(arrays(sprays[key], local))
for t in TREES:
    co, nor, uv, mat, col = (np.concatenate([w[k] for w in wood[t]]) for k in range(5))
    np.savez(OUT / f"{t}.npz", co=co, nor=nor, uv=uv, mat=mat, col=col, kind=[p[0] for p in places[t]], at=np.array([p[1] for p in places[t]]))
    print("TREE", t, "wood", len(mat), {m: int((mat == m).sum()) for m in np.unique(mat)}, "sprays", len(places[t]), "box", co.min(0).round(1), co.max(0).round(1))
store = set()
for key, me in sprays.items():
    if kinds[key] == "twig":
        me.name = "spray_" + key
        me.use_fake_user = True
        store.add(me)
bpy.data.libraries.write(str(OUT / "twigs.blend"), store, path_remap="ABSOLUTE")
# Things on the ground: the detailed version of each, and the ruins where they stand.
main = bpy.data.scenes["main_scene"]
bpy.context.window.scene = main
for o in main.objects:
    if o.type != "MESH" or not o.data.materials or not o.data.materials[0]:
        continue
    print("THING", o.name, len(o.data.polygons), [m.name for m in o.data.materials if m], [round(v, 2) for v in o.dimensions], [round(v, 1) for v in o.matrix_world.translation], [c.name for c in o.users_collection])
    if o.name.endswith("_lod1") or o.name.startswith("terrain"):
        continue
    co, nor, uv, mat, col = arrays(o.data, o.matrix_world if "ruin" in o.data.name else o.matrix_world.to_3x3().to_4x4())
    np.savez(OUT / f"thing_{o.name}.npz", co=co, nor=nor, uv=uv, mat=mat)
