"""Prepares the downloaded Africa Twin for the game: parts, size, pivots, markers.

Run: blender --background --python tools/fit_twin.py -- <source.glb> assets/vehicles/local/twin.glb [preview.png]
The source is not in the repository: its licence forbids commercial use.
Same nodes as the other bikes: Body, Fork > Slider > WheelFront, Swing > WheelRear, Grip*, Peg*.
"""
import os
import sys

import bpy
from mathutils import Matrix, Vector as V

argv = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=argv[0])
bpy.context.view_layer.update()
scene = bpy.context.scene
# Source metres to game metres: true wheelbase, tyres on z = 0.
SIZE, SHIFT = 0.95, V((0, -0.05, 0.5605))
FIT = Matrix.Translation(SHIFT) @ Matrix.Scale(SIZE, 4)
PIVOT = {"Body": V((0, 0, 0)), "Fork": FIT @ V((0, 0.530, 0.420)), "Slider": FIT @ V((0, 0.935, -0.229)), "WheelFront": FIT @ V((0, 0.935, -0.229)), "Swing": FIT @ V((0, -0.080, -0.190)), "WheelRear": FIT @ V((0, -0.7245, -0.2435))}
GROUPS = {"wheel_lf": "WheelFront", "bikedisc_f": "WheelFront", "wheel_lr": "WheelRear", "bikedisc_r": "WheelRear", "handlebars": "Fork", "misc_a": "Fork", "misc_f": "Fork", "forks_l": "Slider", "swingarm": "Swing"}
pieces = {k: [] for k in PIVOT}
for ob in list(scene.objects):
    if ob.type != "MESH" or ob.name.startswith("Icosphere") or not ob.parent or ob.parent.name not in ("africat", "africat.mesh"):
        continue
    pieces[GROUPS.get(ob.name.split(".")[0], "Body")].append(ob)
grip = [ob.matrix_world @ v.co for ob in pieces["Fork"] if ob.name == "handlebars.010" for v in ob.data.vertices]
grip = FIT @ (sum((p for p in grip if p.x > 0), V()) / sum(p.x > 0 for p in grip))
pegs = [p for ob in pieces["Body"] for p in (ob.matrix_world @ v.co for v in ob.data.vertices) if 0.19 < p.x < 0.32 and -0.25 < p.y < 0.10 and -0.36 < p.z < -0.18]
print("PEG VERTS", len(pegs), [tuple(round(f(p[i] for p in pegs), 3) for i in range(3)) for f in (min, max)] if pegs else "")
# The file came with white textures: finishes by material name (colour, metal, roughness).
DARK, STEEL = ((0.055, 0.055, 0.058), 0.7, 0.42), ((0.50, 0.47, 0.43), 1.0, 0.30)
FINISH = {"tyre": ((0.018, 0.018, 0.019), 0.0, 0.85), "gray56": ((0.030, 0.030, 0.032), 0.6, 0.42), "gray80": DARK, "gray128": ((0.21, 0.21, 0.22), 0.8, 0.4), "gold": ((0.72, 0.46, 0.14), 1.0, 0.30),
          "plastics_d": ((0.016, 0.016, 0.017), 0.0, 0.55), "plastic": ((0.016, 0.016, 0.017), 0.0, 0.5), "leather5": ((0.014, 0.014, 0.015), 0.0, 0.72),
          "dinghyblack": ((0.010, 0.010, 0.010), 0.0, 0.7), "black": ((0.010, 0.010, 0.010), 0.0, 0.5), "wheeltexture": ((0.75, 0.75, 0.76), 1.0, 0.14),
          "tits": ((0.15, 0.135, 0.115), 0.9, 0.38), "exhaust": STEEL, "vehicle_licenseplate": ((0.7, 0.7, 0.68), 0.0, 0.5),
          "vehicle_generic_smallspecmap [PRIMARY]": ((0.8, 0.8, 0.8), 0.0, 0.22), "remap [SECONDARY]": ((0.75, 0.75, 0.74), 0.0, 0.25)}
GLASS = {"glass_500px": 0.10, "glass_500ox": 0.30}
exhaust = bpy.data.materials["tits.001"]
exhaust.name = "exhaust"
for ob in pieces["Body"]:
    if ob.name.startswith("misc_b") and ob.data.materials[0].name == "gray80":
        ob.data.materials[0] = exhaust
for m in bpy.data.materials:
    node = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None) if m.node_tree else None
    if node is None:
        continue
    key = m.name if m.name in FINISH else m.name.split(".")[0]

    def fix(socket, value):
        for l in list(node.inputs[socket].links):
            m.node_tree.links.remove(l)
        node.inputs[socket].default_value = value
    if key in FINISH:
        colour, metal, rough = FINISH[key]
        fix("Base Color", (*colour, 1))
        fix("Metallic", metal)
        fix("Roughness", rough)
        fix("Alpha", 1.0)
    elif key in GLASS:
        fix("Base Color", (0.02, 0.022, 0.025, 1))
        fix("Roughness", 0.04)
        fix("Alpha", GLASS[key])
    elif key in ("headlight", "lights", "foglights") and node.inputs["Emission Color"].is_linked:
        # The picture of the lamp was only kept as its glow.
        glow = node.inputs["Emission Color"].links[0].from_socket
        fix("Alpha", 1.0)
        m.node_tree.links.new(glow, node.inputs["Base Color"])
        node.inputs["Emission Strength"].default_value = 0.35
    elif key not in ("Material", "badge"):
        fix("Alpha", 1.0)
    # Specular tints made for another engine.
    for socket in ("Specular IOR Level", "Specular Tint"):
        fix(socket, 0.5 if socket == "Specular IOR Level" else (1, 1, 1, 1))
done = {}
for group, obs in pieces.items():
    for ob in obs:
        world = ob.matrix_world.copy()
        ob.modifiers.clear()
        ob.vertex_groups.clear()
        ob.parent = None
        ob.data = ob.data.copy()
        while ob.data.color_attributes:
            ob.data.color_attributes.remove(ob.data.color_attributes[0])
        ob.data.transform(Matrix.Translation(-PIVOT[group]) @ FIT @ world)
        ob.matrix_world = Matrix()
    with bpy.context.temp_override(active_object=obs[0], selected_editable_objects=obs, selected_objects=obs):
        bpy.ops.object.join()
    obs[0].name = obs[0].data.name = group
    obs[0].location = PIVOT[group]
    done[group] = obs[0]
    print("PART", group, sum(len(p.vertices) - 2 for p in obs[0].data.polygons), [m.name for m in obs[0].data.materials])
for ob in list(scene.objects):
    if ob not in done.values():
        bpy.data.objects.remove(ob)
for m in bpy.data.materials:
    if "[PRIMARY]" in m.name:
        m.name = "twin_paint"
    elif "[SECONDARY]" in m.name:
        m.name = "twin_trim"


sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from mesh_kit import age, studio  # noqa: E402

bpy.context.view_layer.update()
age(list(done.values()), alone=("WheelFront", "WheelRear"))
for ob in done.values():
    for c in ob.data.color_attributes["Wear"].data:
        c.color = (*[0.30 + 0.70 * c.color[0]] * 3, 1.0)


def attach(child, parent):
    child.parent = done[parent]
    child.location = child.location - PIVOT[parent]


attach(done["WheelFront"], "Slider")
attach(done["Slider"], "Fork")
attach(done["WheelRear"], "Swing")
for s, k in ((1, "R"), (-1, "L")):
    for name, at, parent in (("Grip" + k, V((s * grip.x, grip.y, grip.z)), "Fork"), ("Peg" + k, V((s * 0.21, -0.13, 0.325)), "Body")):
        e = bpy.data.objects.new(name, None)
        scene.collection.objects.link(e)
        e.location = at
        attach(e, parent)
        print("MARK", name, tuple(round(x, 3) for x in at))
os.makedirs(os.path.dirname(argv[1]), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=argv[1], export_format="GLB", export_yup=True, export_animations=False, export_vertex_color="ACTIVE")
if len(argv) > 2:
    studio(argv[2], [("a", (2.75, 2.45, 1.05), (0, 0.05, 0.70), 42)], samples=10, size=(1000, 650), floor=0.18)
