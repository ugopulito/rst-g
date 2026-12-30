"""Blender helpers shared by build_bike.py and build_rider.py."""
import math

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


def preview(path, views, samples=20, size=(800, 640)):
    """CPU renders only: (tag, camera position, target, lens)."""
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.render.threads_mode, scene.render.threads = "FIXED", 8
    scene.render.resolution_x, scene.render.resolution_y = size
    world = bpy.data.worlds.new("w")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.45, 0.5, 0.58, 1)
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3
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
