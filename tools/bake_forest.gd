extends SceneTree
## Last step of the forest: packs the files of tools/forest_meshes.py and
## tools/forest_world.py. Run: godot --headless --path . -s tools/bake_forest.gd -- <work folder> [world]

const OUT := "res://assets/generated/forest/"
const SIZE := WorldData.SIZE
## Floats per corner: place, normal, two texture places, colour.
const WIDTH := 14

var dir := ""
var _raw := {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	dir = args[0] + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_world()
	if args.size() < 2:
		for job: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(dir + "jobs.json")):
			_mesh(job)
		_far_trees()
	quit()


func _bytes(file: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(dir + file)


func _world() -> void:
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "world.json"))
	var data := WorldData.new()
	data.height = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RF, _bytes("height.bin"))
	data.mask = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, _bytes("mask.bin"))
	data.mud = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_R8, _bytes("mud.bin"))
	data.pond = Vector4(info.pond[0], info.pond[1], info.pond[2], info.pond[3])
	for kind: String in info.items:
		data.items[kind] = _bytes("items_%s.bin" % kind).to_float32_array()
	ResourceSaver.save(data, OUT + "world.res", ResourceSaver.FLAG_COMPRESS)
	var raw := _bytes("far_0.v").to_float32_array()
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	for o in range(0, raw.size(), 7):
		v.append(Vector3(raw[o], raw[o + 1], raw[o + 2]))
		n.append(Vector3(raw[o + 3], raw[o + 4], raw[o + 5]))
		c.append(Color(raw[o + 6], 0, 0))
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_INDEX] = _bytes("far_0.i").to_int32_array()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	ResourceSaver.save(mesh, OUT + "far_0.res", ResourceSaver.FLAG_COMPRESS)


## Indexed arrays of a raw file, and its simplified index lists.
func _read(id: String, lods: bool) -> Dictionary:
	if _raw.has(id):
		return _raw[id]
	var raw := _bytes(id + ".v").to_float32_array()
	var count := raw.size() / WIDTH
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var t := PackedVector2Array()
	var t2 := PackedVector2Array()
	var c := PackedColorArray()
	v.resize(count)
	n.resize(count)
	t.resize(count)
	t2.resize(count)
	c.resize(count)
	for k in count:
		var o := k * WIDTH
		v[k] = Vector3(raw[o], raw[o + 1], raw[o + 2])
		n[k] = Vector3(raw[o + 3], raw[o + 4], raw[o + 5])
		t[k] = Vector2(raw[o + 6], raw[o + 7])
		t2[k] = Vector2(raw[o + 8], raw[o + 9])
		c[k] = Color(raw[o + 10], raw[o + 11], raw[o + 12], raw[o + 13])
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_TEX_UV] = t
	a[Mesh.ARRAY_TEX_UV2] = t2
	a[Mesh.ARRAY_COLOR] = c
	var st := SurfaceTool.new()
	st.create_from_arrays(a)
	st.index()
	a = st.commit_to_arrays()
	var lists: Array[PackedInt32Array] = [a[Mesh.ARRAY_INDEX]]
	if lods:
		var im := ImporterMesh.new()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a)
		im.generate_lods(180.0, 0.0, [])
		for l in im.get_surface_lod_count(0):
			lists.append(im.get_surface_lod_indices(0, l))
	var out := {"arrays": a, "lists": lists}
	# One raw file feeds several levels in a row.
	_raw = {id: out} if lods else _raw
	return out


func _mesh(job: Dictionary) -> void:
	var mesh := ArrayMesh.new()
	var tris := []
	for part: Array in job.parts:
		var target := int(part[1])
		var src := _read(part[0], target > 0)
		var idx: PackedInt32Array = src.lists[0]
		if target > 0:
			for l: PackedInt32Array in src.lists:
				if absi(l.size() / 3 - target) < absi(idx.size() / 3 - target):
					idx = l
		var a: Array = src.arrays
		var remap := {}
		var b := []
		b.resize(Mesh.ARRAY_MAX)
		var order := PackedInt32Array()
		var list := PackedInt32Array()
		for i in idx:
			if not remap.has(i):
				remap[i] = order.size()
				order.append(i)
			list.append(remap[i])
		for k: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_COLOR]:
			var from: Variant = a[k]
			var to: Variant = from.duplicate()
			to.resize(order.size())
			for j in order.size():
				to[j] = from[order[j]]
			b[k] = to
		b[Mesh.ARRAY_INDEX] = list
		var st := SurfaceTool.new()
		st.create_from_arrays(b)
		st.generate_tangents()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays())
		tris.append(list.size() / 3)
	ResourceSaver.save(mesh, OUT + job.out + ".res", ResourceSaver.FLAG_COMPRESS)
	print("  ", job.out, " ", tris)


## One upright picture per tree; the shader turns it towards the camera.
func _far_trees() -> void:
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "trees_far.json"))
	for id: String in info:
		var t: Dictionary = info[id]
		var w: float = t.width
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-w / 2, 0, 0), Vector3(w / 2, 0, 0), Vector3(w / 2, w * 2, 0), Vector3(-w / 2, w * 2, 0)])
		a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
		a[Mesh.ARRAY_TANGENT] = PackedFloat32Array([1, 0, 0, 1, 1, 0, 0, 1, 1, 0, 0, 1, 1, 0, 0, 1])
		var x := float(t.col) / 5.0
		var y := 1.0 - float(t.row) / 2.0
		const E := 0.002
		a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(x + E, y - E), Vector2(x + 0.2 - E, y - E), Vector2(x + 0.2 - E, y - 0.5 + E), Vector2(x + E, y - 0.5 + E)])
		a[Mesh.ARRAY_TEX_UV2] = PackedVector2Array([Vector2(-w / 2, 0), Vector2(w / 2, 0), Vector2(w / 2, w * 2), Vector2(-w / 2, w * 2)])
		a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		mesh.custom_aabb = AABB(Vector3(-w / 2, 0, -w / 2), Vector3(w, w * 2, w))
		ResourceSaver.save(mesh, OUT + id + "_lod3.res", ResourceSaver.FLAG_COMPRESS)
