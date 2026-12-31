extends SceneTree
## Second half of the canyon bake: packs the files of tools/bake_canyon.py and grows
## the trees. Run: godot --headless --path . -s tools/bake_canyon.gd -- <work folder>

const PlantGen := preload("res://tools/plant_gen.gd")
const OUT := "res://assets/generated/canyon/"
const SIZE := WorldData.SIZE

var dir := ""


func _initialize() -> void:
	dir = OS.get_cmdline_user_args()[0] + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "canyon.json"))
	var data := WorldData.new()
	data.height = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RF, _bytes("height.bin"))
	data.mask = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, _bytes("mask.bin"))
	data.mud = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_R8, _bytes("mud.bin"))
	data.pond = Vector4(info.pond[0], info.pond[1], info.pond[2], info.pond[3])
	for kind: String in info.items:
		data.items[kind] = _bytes("items_%s.bin" % kind).to_float32_array()
	ResourceSaver.save(data, OUT + "world.res", ResourceSaver.FLAG_COMPRESS)
	for old in DirAccess.get_files_at(OUT):
		if old.begins_with("cliff_"):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(OUT + old))
	for id: String in info.tiles + ["far_0", "far_1"]:
		_save(_mesh(id), id)
	_trees()
	quit()


func _bytes(file: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(dir + file)


func _save(mesh: Mesh, file: String) -> void:
	ResourceSaver.save(mesh, OUT + file + ".res", ResourceSaver.FLAG_COMPRESS)


## Seven floats per vertex: place, normal, occlusion.
func _mesh(id: String) -> ArrayMesh:
	var raw := _bytes(id + ".v").to_float32_array()
	var n := raw.size() / 7
	var v := PackedVector3Array()
	var nor := PackedVector3Array()
	var c := PackedColorArray()
	v.resize(n)
	nor.resize(n)
	c.resize(n)
	for k in n:
		var o := k * 7
		v[k] = Vector3(raw[o], raw[o + 1], raw[o + 2])
		nor[k] = Vector3(raw[o + 3], raw[o + 4], raw[o + 5])
		c[k] = Color(raw[o + 6], 0, 0)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = nor
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_INDEX] = _bytes(id + ".i").to_int32_array()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return mesh


func _trees() -> void:
	var gen := PlantGen.new()
	var rng := RandomNumberGenerator.new()
	# Seed, height, radius, tufts, trunk share, lowest tuft, size of the sprays.
	var kinds := {
		"juniper": [[301, 3.6, 1.6, 30, 0.16, 0.16, 0.50], [302, 4.6, 1.7, 36, 0.20, 0.20, 0.50], [303, 2.7, 1.7, 26, 0.12, 0.10, 0.46]],
		"cottonwood": [[311, 11.0, 4.6, 74, 0.26, 0.30, 0.95], [312, 8.5, 3.6, 56, 0.24, 0.26, 0.90]],
	}
	for kind: String in kinds:
		for v in (kinds[kind] as Array).size():
			var p: Array = kinds[kind][v]
			rng.seed = p[0]
			var pads := []
			for k in int(p[3]):
				# Even spread over an egg, denser near its skin.
				var u := (k + 0.5) / float(p[3])
				var y := lerpf(p[5], 1.0, u)
				var wide := pow(sin(PI * clampf(0.16 + 0.80 * u, 0.0, 1.0)), 0.75)
				var r: float = p[2] * wide * lerpf(0.55, 1.0, rng.randf()) * 0.85
				var ang := k * 2.39996 + rng.randf_range(-0.4, 0.4)
				pads.append(Vector3(cos(ang) * r, y * p[1] + rng.randf_range(-0.1, 0.1), sin(ang) * r))
			var lods := gen.acacia(p[0], p[1], p[2], pads.size(), p[4], pads, p[6])
			var tris := []
			for l in lods.size():
				_save(lods[l], "%s_%d_lod%d" % [kind, v, l])
				tris.append((lods[l].surface_get_array_index_len(0) + lods[l].surface_get_array_index_len(1)) / 3)
			print("  ", kind, " ", v, " tris ", tris)
