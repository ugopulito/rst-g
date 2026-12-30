"""Blender helpers shared by build_bike.py, build_rider.py and fit_twin.py."""
import math
import os

import bmesh
import bpy
from mathutils import Matrix, Vector as V

scene = bpy.context.scene


def tube(bm, rings, seg=28, up=V((0, -1, 0))):
    """Loft of ellipses: rings are (centre, half width, half depth); depth is along up."""
    loops = []
    for i, (c, rx, ry) in enumerate(rings):
        t = (rings[min(i + 1, len(rings) - 1)][0] - rings[max(i - 1, 0)][0]).normalized()
        d = (up - t * up.dot(t)).normalized()
        w = t.cross(d)
        loops.append([bm.verts.new(c + w * rx * math.cos(a) + d * ry * math.sin(a)) for a in (math.tau * q / seg for q in range(seg))])
    for a, b in zip(loops, loops[1:]):
        for q in range(seg):
            bm.faces.new((a[q], a[(q + 1) % seg], b[(q + 1) % seg], b[q]))
    bm.faces.new(loops[0][::-1])
    bm.faces.new(loops[-1])


def ball(bm, c, r, rot=None):
    m = Matrix.Translation(c) @ (rot or Matrix()) @ Matrix.Diagonal((*r, 1))
    bmesh.ops.create_uvsphere(bm, u_segments=28, v_segments=18, radius=1, matrix=m)


def box(bm, c, size, rot=None):
    bmesh.ops.create_cube(bm, size=1, matrix=Matrix.Translation(c) @ (rot or Matrix()) @ Matrix.Diagonal((*size, 1)))


def finish(name, bm, voxel=0.009, smooth=4, ratio=0.35, folds=None, bevel=0.0):
    """Fuses the volumes, adds the cloth folds and lightens the mesh."""
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    if voxel:
        m = ob.modifiers.new("r", "REMESH")
        m.mode, m.voxel_size = "VOXEL", voxel
        m = ob.modifiers.new("s", "SMOOTH")
        m.factor, m.iterations = 0.5, smooth
        for mod in list(ob.modifiers):
            bpy.ops.object.modifier_apply(modifier=mod.name)
    if folds:
        n = [v.normal.copy() for v in ob.data.vertices]
        for v, d in zip(ob.data.vertices, n):
            v.co += d * folds(v.co)
    if bevel:
        m = ob.modifiers.new("b", "BEVEL")
        m.width, m.segments = bevel, 2
        bpy.ops.object.modifier_apply(modifier="b")
    if ratio < 1:
        m = ob.modifiers.new("d", "DECIMATE")
        m.ratio = ratio
        bpy.ops.object.modifier_apply(modifier="d")
    for p in ob.data.polygons:
        p.use_smooth = True
    ob.select_set(False)
    return ob


def age(obs, alone=(), reach=0.12):
    """Vertex colours "Wear": red ambient light, green outer edges; parts named alone ignore the others."""
    scene.render.engine = "CYCLES"
    scene.cycles.device, scene.cycles.samples = "CPU", 48
    world = scene.world = bpy.data.worlds.new("bake")
    world.light_settings.distance = reach
    scene.render.bake.target = "VERTEX_COLORS"
    for ob in obs:
        me = ob.data
        me.color_attributes.active_color = me.color_attributes.new("Wear", "FLOAT_COLOR", "POINT")
        for o in obs:
            o.hide_render = o is not ob and (ob.name in alone or o.name in alone)
        bpy.ops.object.select_all(action="DESELECT")
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.bake(type="AO")
        bm = bmesh.new()
        bm.from_mesh(me)
        wear = me.color_attributes["Wear"].data
        for v in bm.verts:
            bend = max((e.calc_face_angle_signed(0.0) for e in v.link_edges), default=0.0)
            # Large faces would look worn all over: only finely cut edges count fully.
            wide = max((f.calc_area() for f in v.link_faces), default=0.0) ** 0.5
            rim = min(1.0, max(0.0, (bend - 0.22) / 0.6)) * min(1.0, 0.012 / max(wide, 1e-5))
            wear[v.index].color = (wear[v.index].color[0], rim, 0.0, 1.0)
        bm.free()
    for ob in obs:
        ob.hide_render = False


def preview(path, views, samples=20, size=(800, 640), sky=1.0):
    """CPU renders only: (tag, camera position, target, lens)."""
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.render.threads_mode, scene.render.threads = "FIXED", 8
    scene.view_settings.view_transform = "Standard"
    scene.render.resolution_x, scene.render.resolution_y = size
    world = bpy.data.worlds.new("w")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.45, 0.5, 0.58, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = sky
    # Studio picture shipped with Blender, for believable reflections.
    room = os.path.join(bpy.utils.system_resource("DATAFILES"), "studiolights", "world", "studio.exr")
    if os.path.exists(room):
        tex = world.node_tree.nodes.new("ShaderNodeTexEnvironment")
        tex.image = bpy.data.images.load(room)
        world.node_tree.links.new(tex.outputs[0], world.node_tree.nodes["Background"].inputs[0])
        world.node_tree.nodes["Background"].inputs[1].default_value = sky * 2.5
        # The camera sees a plain backdrop.
        t = world.node_tree
        plain, mix, rays = t.nodes.new("ShaderNodeBackground"), t.nodes.new("ShaderNodeMixShader"), t.nodes.new("ShaderNodeLightPath")
        plain.inputs[0].default_value = (0.62, 0.64, 0.67, 1)
        t.links.new(rays.outputs["Is Camera Ray"], mix.inputs[0])
        t.links.new(t.nodes["Background"].outputs[0], mix.inputs[1])
        t.links.new(plain.outputs[0], mix.inputs[2])
        t.links.new(mix.outputs[0], t.nodes["World Output"].inputs[0])
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3 * sky
    sun.rotation_euler = (0.9, 0.2, -0.6)
    scene.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    for tag, pos, look, lens in views:
        cam.location = V(pos)
        cam.rotation_euler = (V(look) - V(pos)).to_track_quat("-Z", "Y").to_euler()
        cam.data.lens = lens
        scene.render.filepath = path.replace(".png", f"_{tag}.png")
        bpy.ops.render.render(write_still=True)


def studio(path, views, samples=18, size=(1200, 780), floor=0.045):
    """Product shots on a grey floor with soft lights, rendered on the CPU."""
    ground = bpy.data.meshes.new("floor")
    ground.from_pydata([(-30, -30, 0), (30, -30, 0), (30, 30, 0), (-30, 30, 0)], [], [(0, 1, 2, 3)])
    scene.collection.objects.link(bpy.data.objects.new("floor", ground))
    grey = bpy.data.materials.new("floor")
    grey.use_nodes = True
    grey.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (floor, floor * 1.04, floor * 1.12, 1)
    grey.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.35
    ground.materials.append(grey)
    for k, (pos, power, wide) in enumerate((((3, 2.5, 3.5), 170, 3.0), ((-3.5, 1, 2.5), 110, 2.5), ((0, -3.5, 3), 130, 2.5))):
        light = bpy.data.lights.new(f"area{k}", "AREA")
        light.energy, light.size = power, wide
        ob = bpy.data.objects.new(light.name, light)
        ob.location = pos
        ob.rotation_euler = (V((0, 0, 0.5)) - V(pos)).to_track_quat("-Z", "Y").to_euler()
        scene.collection.objects.link(ob)
    preview(path, views, samples=samples, size=size, sky=0.22)
