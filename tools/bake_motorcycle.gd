extends SceneTree
## Splits the one-piece motorcycle scan into body, steering and wheels, turned to
## face -Z at real size. Run: godot --headless --path . -s tools/bake_motorcycle.gd

const PlantGen := preload("res://tools/plant_gen.gd")
const OUT := "res://assets/generated/moto_"
const SCALE := 0.87
## In source units (front is +X): axles, wheel radius, steering head.
const FRONT := Vector2(1.0, 0.38)
const REAR := Vector2(-0.80, 0.38)
const WHEEL := 0.39
const HEAD := Vector3(0.62, 1.10, 0.0)

var parent := PackedInt32Array()


func _find(i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene: Node = load("res://assets/vehicles/flh1200/flh1200.fbx").instantiate()
	root.add_child(scene)
	var mi: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
	var a := mi.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = mi.global_transform * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var nb := mi.global_basis.orthonormalized()
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	# Connected parts, vertices welded by position.
	var weld := {}
	parent.resize(v.size())
	for i in v.size():
		parent[i] = weld.get_or_add(v[i].snappedf(0.0005), i)
	for t in range(0, idx.size(), 3):
		parent[_find(idx[t + 1])] = _find(idx[t])
		parent[_find(idx[t + 2])] = _find(idx[t])
	var box := {}
	var reach := {}
	for i in idx:
		var r := _find(i)
		var p := v[i]
		box[r] = (box[r] as AABB).expand(p) if box.has(r) else AABB(p, Vector3.ZERO)
		var far: Vector2 = reach.get(r, Vector2.ZERO)
		reach[r] = Vector2(maxf(far.x, FRONT.distance_to(Vector2(p.x, p.y))), maxf(far.y, REAR.distance_to(Vector2(p.x, p.y))))

	var pivots := {"body": Vector3.ZERO, "fork": HEAD, "wheel_front": Vector3(FRONT.x, FRONT.y, 0), "wheel_rear": Vector3(REAR.x, REAR.y, 0)}
	var bufs := {}
	var maps := {}
	for k: String in pivots:
		bufs[k] = PlantGen.Buf.new()
		maps[k] = {}
	for i in idx:
		var r := _find(i)
		var c := (box[r] as AABB).get_center()
		var kind := "body"
		if reach[r].x < WHEEL and absf(c.z) < 0.03:
			kind = "wheel_front"
		elif reach[r].y < WHEEL and absf(c.z) < 0.03 and (box[r] as AABB).size.z < 0.4:
			kind = "wheel_rear"
		elif c.x > 0.7 or c.y > 1.12:
			kind = "fork"
		var m: Dictionary = maps[kind]
		var b: PlantGen.Buf = bufs[kind]
		if not m.has(i):
			var q: Vector3 = (v[i] - pivots[kind]) * SCALE
			var w := (nb * n[i]).normalized()
			m[i] = b.add(Vector3(q.z, q.y, -q.x), Vector3(w.z, w.y, -w.x), uv[i], Color.WHITE)
		b.i.append(m[i])
	for k: String in bufs:
		var mesh := ArrayMesh.new()
		(bufs[k] as PlantGen.Buf).commit(mesh, true)
		ResourceSaver.save(mesh, OUT + k + ".res", ResourceSaver.FLAG_COMPRESS)
		print(k, " ", (bufs[k] as PlantGen.Buf).i.size() / 3, " tris ", mesh.get_aabb())
	quit()
