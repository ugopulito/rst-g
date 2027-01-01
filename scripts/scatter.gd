class_name Scatter
extends Node3D
## Instances everything listed in WorldData.items: one MultiMesh per chunk,
## variant and level of detail, plus collision bodies for solid items.

const CHUNK := 128.0
const GEN := "res://assets/generated/"
const MODELS := "res://assets/models/"
const FOLIAGE: Shader = preload("res://shaders/foliage.gdshader")
const PROP: Shader = preload("res://shaders/prop.gdshader")

var _materials := {}


func build(data: WorldData, map := "savane") -> void:
	if map == "canyon":
		_build_canyon(data, WorldData.MAPS[map].dir)
		return
	if map == "forest":
		_build_forest(data, WorldData.MAPS[map].dir)
		return
	var bark := _prop("res://assets/textures/bark_willow_02/bark_willow_02_%s.jpg", {"tint": Color(0.70, 0.68, 0.64), "saturation": 0.6, "wind_strength": 0.05, "dust_height": 0.35})
	var twig := _prop("res://assets/textures/bark_willow_02/bark_willow_02_%s.jpg", {"tint": Color(0.75, 0.6, 0.45), "wind_strength": 0.03})
	var crown := shader_mat(FOLIAGE, {"albedo_tex": load(GEN + "acacia_spray.res"), "packed_alpha": true, "alpha_boost": 0.2, "cutoff": 0.4, "tint_a": Color(0.50, 0.60, 0.33), "tint_b": Color(0.92, 0.88, 0.48), "translucency": Color(0.42, 0.44, 0.12), "wind_strength": 0.07})
	var broad := _leaf("searsia_lucida_diffuse", "searsia_lucida_alpha", {"tint_a": Color(0.46, 0.66, 0.26), "tint_b": Color(0.86, 0.94, 0.42), "translucency": Color(0.36, 0.46, 0.08), "wind_strength": 0.05})
	var soil := _prop("res://assets/textures/dry_ground_rocks/dry_ground_rocks_%s.jpg", {"tint": Color(0.95, 0.60, 0.40), "normal_depth": 1.6})

	for v in 5:
		var pts := _select(data.items["acacia"], v)
		var ranges := [[0.0, 20.0], [20.0, 62.0], [62.0, 170.0], [170.0, 1500.0]]
		for l in 4:
			_place(load(GEN + "acacia_%d_lod%d.res" % [v, l]), [bark, crown], pts, ranges[l], [0.0, 0.0, CHUNK, 256.0][l], l == 1)
		_place(load(GEN + "acacia_%d_lod1.res" % v), [bark, crown], pts, ranges[0], 0.0, true, Transform3D.IDENTITY, true)
		_trunk_bodies(pts, [0.42, 0.45, 0.4, 0.22, 0.13][v])
	for v in 3:
		_place(load(GEN + "acacia_%d_lod3.res" % v), [bark, crown], _select(data.items["acacia_far"], v), [0.0, 0.0], 320.0, false)
		var shrubs := _select(data.items["shrub"], v)
		_place(load(GEN + "shrub_%d_lod0.res" % v), [twig, broad], shrubs, [0.0, 12.0], 0.0, false)
		_place(load(GEN + "shrub_%d_lod1.res" % v), [twig, broad], shrubs, [0.0, 22.0], 0.0, true, Transform3D.IDENTITY, true)
		_place(load(GEN + "shrub_%d_lod1.res" % v), [twig, broad], shrubs, [12.0, 34.0], 0.0, false)
		_place(load(GEN + "shrub_%d_lod2.res" % v), [twig, broad], shrubs, [34.0, 210.0], CHUNK, false)
		var mounds := _select(data.items["termite"], v)
		var mound: Mesh = load(GEN + "termite_%d.res" % v)
		_place(mound, [soil], mounds, [0.0, 400.0], 0.0, true)
		_mesh_bodies(mound.create_trimesh_shape(), Transform3D.IDENTITY, mounds)

	for v in 3:
		_rock(["namaqualand_boulder_03", "namaqualand_boulder_04", "namaqualand_boulder_06"][v], _select(data.items["boulder"], v), 28.0, 0.35)
	_rock("dead_tree_trunk_02", data.items["log"], 28.0, 0.2)
	_model("dry_branches_medium_01", data.items["branch"], 30.0, {})
	_model("namaqualand_stones_01", data.items["stone"], 22.0, {"saturation": 0.7})
	_model("wild_rooibos_bush", data.items["bush"], 32.0, {})


func _build_canyon(data: WorldData, dir: String) -> void:
	var bark := _prop("res://assets/textures/bark_willow_02/bark_willow_02_%s.jpg", {"tint": Color(0.66, 0.58, 0.50), "saturation": 0.5, "wind_strength": 0.03, "dust_height": 0.3})
	var twig := _prop("res://assets/textures/bark_willow_02/bark_willow_02_%s.jpg", {"tint": Color(0.62, 0.55, 0.47), "saturation": 0.5, "wind_strength": 0.03})
	var needles := shader_mat(FOLIAGE, {"albedo_tex": load(GEN + "acacia_spray.res"), "packed_alpha": true, "alpha_boost": 0.2, "cutoff": 0.4, "tint_a": Color(0.30, 0.40, 0.22), "tint_b": Color(0.52, 0.56, 0.32), "translucency": Color(0.07, 0.09, 0.03), "wind_strength": 0.03})
	var crown := shader_mat(FOLIAGE, {"albedo_tex": load(GEN + "acacia_spray.res"), "packed_alpha": true, "alpha_boost": 0.2, "cutoff": 0.4, "tint_a": Color(0.52, 0.66, 0.28), "tint_b": Color(0.98, 0.90, 0.38), "translucency": Color(0.26, 0.28, 0.06), "wind_strength": 0.09})
	var sage := _leaf("searsia_lucida_diffuse", "searsia_lucida_alpha", {"tint_a": Color(0.62, 0.74, 0.58), "tint_b": Color(0.95, 0.98, 0.78), "translucency": Color(0.24, 0.28, 0.16), "wind_strength": 0.04})
	for v in 3:
		var pts := _select(data.items["juniper"], v)
		var ranges := [[0.0, 14.0], [14.0, 42.0], [42.0, 130.0], [130.0, 1600.0]]
		for l in 4:
			_place(load(dir + "juniper_%d_lod%d.res" % [v, l]), [bark, needles], pts, ranges[l], [32.0, 64.0, CHUNK, 256.0][l], l == 2)
		_place(load(dir + "juniper_%d_lod1.res" % v), [bark, needles], pts, [0.0, 42.0], 64.0, true, Transform3D.IDENTITY, true)
		_place(load(dir + "juniper_%d_lod3.res" % v), [bark, needles], _select(data.items["juniper_far"], v), [0.0, 0.0], 500.0, false)
		_trunk_bodies(pts, 0.16)
		var brush := _select(data.items["sage"], v)
		_place(load(GEN + "shrub_%d_lod0.res" % v), [twig, sage], brush, [0.0, 10.0], 32.0, false)
		_place(load(GEN + "shrub_%d_lod1.res" % v), [twig, sage], brush, [10.0, 32.0], 64.0, true)
		_place(load(GEN + "shrub_%d_lod2.res" % v), [twig, sage], brush, [32.0, 260.0], CHUNK, false)
		var id: String = ["namaqualand_boulder_03", "namaqualand_boulder_04", "namaqualand_boulder_06"][v]
		var red := {"saturation": 0.9, "dust_height": 0.35, "dust": Color(0.50, 0.29, 0.18), "tint": Color(1.0, 0.70, 0.52)}
		_rock(id, _select(data.items["boulder"], v), 28.0, 0.35, red)
		var rubble := _select(data.items["rubble"], v)
		_place(load(GEN + id + "_lod1.res"), [prop_material(id, red)], rubble, [0.0, 320.0], CHUNK, true)
	for v in 2:
		var pts := _select(data.items["cottonwood"], v)
		var ranges := [[0.0, 22.0], [22.0, 70.0], [70.0, 190.0], [190.0, 1600.0]]
		for l in 4:
			_place(load(dir + "cottonwood_%d_lod%d.res" % [v, l]), [bark, crown], pts, ranges[l], [0.0, 64.0, CHUNK, 256.0][l], l == 1 or l == 2)
		_place(load(dir + "cottonwood_%d_lod1.res" % v), [bark, crown], pts, ranges[0], 0.0, true, Transform3D.IDENTITY, true)
		_trunk_bodies(pts, 0.32)
	_model("namaqualand_stones_01", data.items["stone"], 22.0, {"saturation": 0.8, "tint": Color(1.0, 0.74, 0.58)}, 32.0)


func _build_forest(data: WorldData, dir: String) -> void:
	const TEX := "res://assets/textures/forest/"
	# Tree, picture of its foot, radius of the trunk.
	var kinds := [["pine_01", "pine_trunk_01", 0.24], ["pine_02", "pine_trunk_02", 0.24], ["pine_03", "pine_trunk_03", 0.22], ["pine_05", "pine_trunk_02", 0.24], ["pine_sapling_medium_c", "", 0.08],
		["silver_fir_01", "pine_trunk_01", 0.24], ["silver_fir_03", "pine_trunk_03", 0.22], ["silver_fir_05", "pine_trunk_02", 0.24], ["fir_sapling_medium_a", "", 0.07], ["fir_sapling_medium_b", "", 0.07]]
	var green := {
		"pine": {"tint_a": Color(0.86, 0.95, 0.72), "tint_b": Color(1.0, 1.0, 0.78), "translucency": Color(0.16, 0.19, 0.05)},
		"fir": {"tint_a": Color(0.85, 0.98, 0.78), "tint_b": Color(1.0, 1.0, 0.80), "translucency": Color(0.11, 0.16, 0.04)},
	}
	var leaves := {}
	var far := {}
	for sp: String in green:
		var p: Dictionary = green[sp].duplicate()
		p["albedo_tex"] = load(TEX + sp + "_sprays_diff.png")
		p["normal_tex"] = load(TEX + sp + "_sprays_nor.jpg")
		leaves[sp] = shader_mat(preload("res://shaders/needles.gdshader"), p)
		far[sp] = shader_mat(preload("res://shaders/tree_far.gdshader"), {"albedo_tex": load(TEX + "trees_far_diff.png"), "normal_tex": load(TEX + "trees_far_nor.jpg"), "tint_a": p.tint_a, "tint_b": p.tint_b})
	for v in kinds.size():
		var id: String = kinds[v][0]
		var sp := "pine" if id.begins_with("pine") else "fir"
		var scan: String = kinds[v][1] if kinds[v][1] else sp + "_bark"
		var bark := shader_mat(preload("res://shaders/bark.gdshader"), {
			"scan_diff": load(TEX + scan + "_diff.jpg"), "scan_nor": load(TEX + scan + "_nor.jpg"), "bark_diff": load(TEX + sp + "_bark_diff.jpg"), "bark_nor": load(TEX + sp + "_bark_nor.jpg"),
			"high_tint": Color(1.25, 0.92, 0.70) if sp == "pine" else Color(1, 1, 1)})
		var pts := _select(data.items["tree"], v)
		var mats := [bark, leaves[sp]]
		_place(load(dir + id + "_lod0.res"), mats, pts, [0.0, 15.0], 32.0, false)
		_place(load(dir + id + "_lod1.res"), mats, pts, [15.0, 44.0], 64.0, false)
		_place(load(dir + id + "_lod2.res"), mats, pts, [44.0, 100.0], CHUNK, false)
		_place(load(dir + id + "_lod2.res"), mats, pts, [0.0, 110.0], 64.0, true, Transform3D.IDENTITY, true)
		_place(load(dir + id + "_lod3.res"), [far[sp]], pts, [100.0, 1500.0], 256.0, false)
		_place(load(dir + id + "_lod3.res"), [far[sp]], _select(data.items["tree_far"], v), [0.0, 0.0], 400.0, false)
		_trunk_bodies(pts, kinds[v][2])
	var thing := func(tex: String, look := {}) -> ShaderMaterial:
		return _prop(TEX + tex + "_%s.jpg", look)
	# Name, item kind, variant, picture, ranges of the levels, solid.
	var things := []
	for v in 13:
		things.append(["rock_%s%d" % ["a" if v < 6 else "b", v if v < 6 else v - 6], "rock", v, "rock_moss_set_0%d" % (1 if v < 6 else 2), [9.0, 34.0, 170.0], true])
	for v in 2:
		things.append(["roots_%d" % v, "root", v, "tree_roots_0%d" % (v + 1), [7.0, 36.0], false])
	for v in 3:
		things.append(["branch_%d" % v, "branch", v, "dry_branches_medium_01", [8.0, 40.0], false])
	things.append(["stump", "stump", 0, "tree_trunk", [12.0, 90.0], true])
	things.append(["log", "log", 0, "dead_tree", [12.0, 110.0], true])
	for v in 4:
		things.append(["ruin_%d" % v, "ruin", v, "montaigle_ruins_0%d" % [3, 2, 1, 1][v], [70.0, 190.0, 1500.0], false])
	for t: Array in things:
		var mat: ShaderMaterial = thing.call(t[3], {"dust_height": 0.0})
		var pts := _select(data.items[t[1]], t[2])
		var from := 0.0
		for l in (t[4] as Array).size():
			_place(load(dir + "%s_lod%d.res" % [t[0], l]), [mat], pts, [from, t[4][l]], 0.0 if t[1] == "ruin" else [32.0, 64.0, CHUNK][l], t[1] in ["ruin", "rock", "log", "stump"])
			from = t[4][l]
		if t[5]:
			_mesh_bodies((load(dir + "%s_lod%d.res" % [t[0], (t[4] as Array).size() - 1]) as Mesh).create_convex_shape(true, false), Transform3D.IDENTITY, pts)
		elif t[1] == "ruin":
			_mesh_bodies((load(dir + t[0] + "_lod1.res") as Mesh).create_trimesh_shape(), Transform3D.IDENTITY, pts)
	for v in 13:
		var name := "rock_%s%d" % ["a" if v < 6 else "b", v if v < 6 else v - 6]
		_place(load(dir + name + "_lod1.res"), [thing.call("rock_moss_set_0%d" % (1 if v < 6 else 2), {})], _select(data.items["stone"], v), [0.0, 30.0], 64.0, false)


# --- Materials ----------------------------------------------------------------

static func shader_mat(shader: Shader, params: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m


static func _prop(pattern: String, params: Dictionary) -> ShaderMaterial:
	var m := shader_mat(PROP, params)
	m.set_shader_parameter("albedo_tex", load(pattern % "diff"))
	m.set_shader_parameter("normal_tex", load(pattern % "nor"))
	m.set_shader_parameter("arm_tex", load(pattern % "arm"))
	return m


## Tiling material from a texture set of assets/textures.
static func textured(id: String, params: Dictionary) -> ShaderMaterial:
	return _prop("res://assets/textures/%s/%s_%%s.jpg" % [id, id], params)


func _leaf(diff: String, alpha: String, params: Dictionary) -> ShaderMaterial:
	var m := shader_mat(FOLIAGE, params)
	m.set_shader_parameter("albedo_tex", load("res://assets/maps/%s.jpg" % diff))
	m.set_shader_parameter("alpha_tex", load("res://assets/maps/%s.jpg" % alpha))
	return m


## Same material with another distance range; cached to keep draw calls batched.
func _ranged(m: ShaderMaterial, dist: Array) -> ShaderMaterial:
	var key := [m, dist[0], dist[1]]
	if not _materials.has(key):
		var d: ShaderMaterial = m.duplicate()
		d.set_shader_parameter("lod_begin", dist[0])
		d.set_shader_parameter("lod_end", dist[1] if dist[1] > 0.0 else 1e6)
		_materials[key] = d
	return _materials[key]


# --- Placement ------------------------------------------------------------------

func _select(src: PackedFloat32Array, variant: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for k in range(0, src.size(), WorldData.STRIDE):
		if int(src[k + 7]) == variant:
			out.append_array(src.slice(k, k + WorldData.STRIDE))
	return out


func _xform(a: PackedFloat32Array, k: int) -> Transform3D:
	var b := Basis.from_euler(Vector3(a[k + 5], a[k + 3], a[k + 6])).scaled(Vector3.ONE * a[k + 4])
	return Transform3D(b, Vector3(a[k], a[k + 1], a[k + 2]))


## dist: [begin, end] in metres, end 0 means always visible.
## chunk 0 places one node per item: exact culling and no GPU buffer, for heavy
## meshes seen up close. Otherwise items are grouped in one MultiMesh per chunk;
## keep those chunks large, every MultiMesh costs a GPU allocation at load.
## shadow_only: cheap stand-in casting the shadow of a more detailed mesh.
func _place(mesh: Mesh, mats: Array, pts: PackedFloat32Array, dist: Array, chunk: float, shadow: bool, local := Transform3D.IDENTITY, shadow_only := false) -> void:
	# Surface materials on a private copy: the same mesh serves several ranges.
	var m: Mesh = mesh.duplicate()
	for s in m.get_surface_count():
		m.surface_set_material(s, _ranged(mats[mini(s, mats.size() - 1)], dist))
	var cast := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if shadow_only:
		cast = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	if chunk <= 0.0:
		for k in range(0, pts.size(), WorldData.STRIDE):
			var mi := MeshInstance3D.new()
			mi.mesh = m
			mi.transform = _xform(pts, k) * local
			_add_ranged(mi, dist, 12.0, cast)
		return
	var cells := {}
	for k in range(0, pts.size(), WorldData.STRIDE):
		cells.get_or_add(Vector2i(floori(pts[k] / chunk), floori(pts[k + 2] / chunk)), []).append(_xform(pts, k))
	for cell: Vector2i in cells:
		var list: Array = cells[cell]
		var centre := Vector3((cell.x + 0.5) * chunk, list[0].origin.y, (cell.y + 0.5) * chunk)
		var buf := PackedFloat32Array()
		for t: Transform3D in list:
			t.origin -= centre
			t *= local
			var b := t.basis
			buf.append_array([b.x.x, b.y.x, b.z.x, t.origin.x, b.x.y, b.y.y, b.z.y, t.origin.y, b.x.z, b.y.z, b.z.z, t.origin.z])
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = m
		mm.instance_count = list.size()
		mm.buffer = buf
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.position = centre
		_add_ranged(node, dist, chunk * 0.71 + 7.0, cast)


## Coarse culling per node; the shader does the exact cut per instance.
func _add_ranged(node: GeometryInstance3D, dist: Array, margin: float, cast: GeometryInstance3D.ShadowCastingSetting) -> void:
	node.cast_shadow = cast
	if dist[1] > 0.0:
		node.visibility_range_end = dist[1] + margin
	if dist[0] > margin:
		node.visibility_range_begin = dist[0] - margin
	add_child(node)


## Simplified scan in two levels of detail, with convex collision.
func _rock(id: String, pts: PackedFloat32Array, near: float, dust: float, look := {}) -> void:
	var mat := prop_material(id, look if look else {"saturation": 0.75, "dust_height": dust})
	var low: Mesh = load(GEN + id + "_lod1.res")
	_place(load(GEN + id + "_lod0.res"), [mat], pts, [0.0, near], 0.0, true)
	_place(low, [mat], pts, [near, 700.0], CHUNK, true)
	_mesh_bodies(low.create_convex_shape(true, false), Transform3D.IDENTITY, pts)


## Solid material of a scanned model, for the meshes simplified by the bake tool.
static func prop_material(id: String, params: Dictionary) -> ShaderMaterial:
	var scene: Node = (load(MODELS + "%s/%s.gltf" % [id, id]) as PackedScene).instantiate()
	var mi: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
	var src: BaseMaterial3D = mi.mesh.surface_get_material(0)
	var out := shader_mat(PROP, params)
	out.set_shader_parameter("albedo_tex", src.albedo_texture)
	out.set_shader_parameter("normal_tex", src.normal_texture)
	out.set_shader_parameter("arm_tex", src.roughness_texture)
	scene.free()
	return out


## Every mesh of an imported model is a variant, recentred on its base.
func _model(id: String, pts: PackedFloat32Array, reach: float, params: Dictionary, chunk := 0.0) -> void:
	var scene: Node = (load(MODELS + "%s/%s.gltf" % [id, id]) as PackedScene).instantiate()
	var meshes := scene.find_children("*", "MeshInstance3D", true, false)
	for v in meshes.size():
		var mi: MeshInstance3D = meshes[v]
		var sel := pts if meshes.size() == 1 else _select(pts, v)
		var basis := mi.transform.basis
		var box := Transform3D(basis, Vector3.ZERO) * mi.mesh.get_aabb()
		var c := box.get_center()
		var local := Transform3D(basis, -Vector3(c.x, box.position.y, c.z))
		var mats := []
		for s in mi.mesh.get_surface_count():
			mats.append(_convert(id, mi.mesh.surface_get_material(s), params))
		_place(mi.mesh, mats, sel, [0.0, reach], chunk, false, local)
	scene.free()


func _convert(id: String, src: BaseMaterial3D, params: Dictionary) -> ShaderMaterial:
	if src.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		var leaf := _leaf(id + "_alpha", id + "_alpha", {"tint_a": Color(0.85, 0.7, 0.5), "tint_b": Color(1.1, 0.95, 0.65), "translucency": Color(0.25, 0.2, 0.07), "wind_strength": 0.03})
		leaf.set_shader_parameter("albedo_tex", src.albedo_texture)
		return leaf
	var m := shader_mat(PROP, params)
	m.set_shader_parameter("albedo_tex", src.albedo_texture)
	m.set_shader_parameter("normal_tex", src.normal_texture)
	m.set_shader_parameter("arm_tex", src.roughness_texture)
	return m


# --- Collision ------------------------------------------------------------------

## One body per 48 m square: the physics engine takes 10240 bodies at most.
func _trunk_bodies(pts: PackedFloat32Array, radius: float) -> void:
	var cells := {}
	for k in range(0, pts.size(), WorldData.STRIDE):
		var shape := CylinderShape3D.new()
		shape.radius = radius * pts[k + 4]
		shape.height = 4.0
		var col := CollisionShape3D.new()
		col.shape = shape
		col.position = Vector3(pts[k], pts[k + 1] + 1.5, pts[k + 2])
		var cell := Vector2i(floori(pts[k] / 48.0), floori(pts[k + 2] / 48.0))
		if not cells.has(cell):
			cells[cell] = StaticBody3D.new()
		cells[cell].add_child(col)
	# Once complete, so that each body is built only once.
	for body: StaticBody3D in cells.values():
		add_child(body)


func _mesh_bodies(shape: Shape3D, local: Transform3D, pts: PackedFloat32Array) -> void:
	var scaled := {}
	for k in range(0, pts.size(), WorldData.STRIDE):
		var t := _xform(pts, k) * local
		# Bodies cannot be scaled: bake the scale into the shape points instead.
		var b := t.basis.orthonormalized()
		var stretch := b.inverse() * t.basis
		var s: Shape3D = scaled.get(snappedf(pts[k + 4], 0.05))
		if s == null:
			s = shape.duplicate()
			var xf := Transform3D(stretch, Vector3.ZERO)
			if s is ConvexPolygonShape3D:
				s.points = xf * (shape as ConvexPolygonShape3D).points
			else:
				s.set_faces(xf * (shape as ConcavePolygonShape3D).get_faces())
			scaled[snappedf(pts[k + 4], 0.05)] = s
		_body(s, Transform3D(b, t.origin))


func _body(shape: Shape3D, t: Transform3D) -> void:
	var col := CollisionShape3D.new()
	col.shape = shape
	var body := StaticBody3D.new()
	body.add_child(col)
	body.transform = t
	add_child(body)
