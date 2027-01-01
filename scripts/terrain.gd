class_name Terrain
extends Node3D
## Terrain rendering (GPU displaced chunks) and collision, from the baked maps.

const CHUNK := 64
const NEAR_RANGE := 110.0
const MIDDLE_RANGE := 300.0

@export var material: ShaderMaterial
@export var outer_mesh: Mesh


func build(data: WorldData, height_tex: Texture2D, mask_tex: Texture2D, mud_tex: Texture2D, map := "savane") -> void:
	# The scene keeps its materials between two maps: work on a copy.
	material = material.duplicate()
	var outer: Array[Mesh] = [outer_mesh]
	# Stony tracks on every map.
	for k: String in ["diff", "nor"]:
		material.set_shader_parameter("sand_" + k, load("res://assets/textures/forest/rocky_trail_%s.jpg" % k))
	if map == "canyon":
		var dir: String = WorldData.MAPS[map].dir
		material.shader = preload("res://shaders/terrain_canyon.gdshader")
		_stone(material)
		var soil := "res://assets/textures/red_dirt_mud_01/red_dirt_mud_01_%s.jpg"
		for k: String in ["diff", "nor", "arm"]:
			material.set_shader_parameter("soil_" + k, load(soil % k))
		tint(material)
		outer = [load(dir + "far_0.res"), load(dir + "far_1.res")]
		_cliffs(dir)
	elif map == "forest":
		material.shader = preload("res://shaders/terrain_forest.gdshader")
		var layers := {"grass": "forest_ground_04", "soil": "forest_leaves_04", "sand": "rocky_trail"}
		for layer: String in layers:
			for k: String in ["diff", "nor"]:
				material.set_shader_parameter("%s_%s" % [layer, k], load("res://assets/textures/forest/%s_%s.jpg" % [layers[layer], k]))
		material.set_shader_parameter("soil_arm", load("res://assets/textures/forest/forest_leaves_04_arm.jpg"))
		outer = [load(WorldData.MAPS[map].dir + "far_0.res")]
	material.set_shader_parameter("height_map", height_tex)
	material.set_shader_parameter("mask_map", mask_tex)
	material.set_shader_parameter("mud_map", mud_tex)
	material.set_shader_parameter("pond", data.pond)
	var fine := _chunk_mesh(1)
	var middle := _chunk_mesh(2)
	var coarse := _chunk_mesh(4)
	for j in WorldData.SIZE / CHUNK:
		for i in WorldData.SIZE / CHUNK:
			var pos := Vector3(WorldData.ORIGIN + i * CHUNK, 0, WorldData.ORIGIN + j * CHUNK)
			var bounds := _bounds(data.height, i * CHUNK, j * CHUNK)
			_add_chunk(fine, pos, bounds, 0.0, NEAR_RANGE)
			_add_chunk(middle, pos, bounds, NEAR_RANGE, MIDDLE_RANGE)
			_add_chunk(coarse, pos, bounds, MIDDLE_RANGE, 0.0)
	var away: ShaderMaterial = material.duplicate()
	away.set_shader_parameter("outer", true)
	for mesh in outer:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = away
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

	var shape := HeightMapShape3D.new()
	shape.map_width = WorldData.SIZE
	shape.map_depth = WorldData.SIZE
	shape.map_data = data.height.get_data().to_float32_array()
	var col := CollisionShape3D.new()
	col.shape = shape
	var body := StaticBody3D.new()
	body.add_child(col)
	# Own layer: the motorcycle reads the height map and only collides with props.
	body.collision_layer = 2
	add_child(body)


## Paler, greyer grass of the high desert.
static func tint(m: ShaderMaterial) -> void:
	m.set_shader_parameter("tint_gold", Vector3(0.47, 0.37, 0.22))
	m.set_shader_parameter("tint_rust", Vector3(0.36, 0.27, 0.17))
	m.set_shader_parameter("tint_olive", Vector3(0.25, 0.26, 0.15))


func _stone(m: ShaderMaterial) -> void:
	for k: String in ["diff", "nor"]:
		m.set_shader_parameter("rock_" + k, load("res://assets/textures/cliff_side/cliff_side_%s.jpg" % k))
		m.set_shader_parameter("slab_" + k, load("res://assets/textures/rock_face/rock_face_%s.jpg" % k))


## Walls with real ledges and cracks, in front of the height map.
func _cliffs(dir: String) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/cliff.gdshader")
	mat.set_shader_parameter("macro_noise", material.get_shader_parameter("macro_noise"))
	_stone(mat)
	var k := 0
	while ResourceLoader.exists(dir + "cliff_%d.res" % k):
		var mi := MeshInstance3D.new()
		mi.mesh = load(dir + "cliff_%d.res" % k)
		mi.material_override = mat
		add_child(mi)
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = mi.mesh.create_trimesh_shape()
		body.add_child(shape)
		add_child(body)
		k += 1


func _add_chunk(mesh: Mesh, pos: Vector3, bounds: Vector2, begin: float, end: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.custom_aabb = AABB(Vector3(0, bounds.x - 2.0, 0), Vector3(CHUNK, bounds.y - bounds.x + 2.0, CHUNK))
	mi.visibility_range_begin = begin
	mi.visibility_range_end = end
	add_child(mi)


func _bounds(img: Image, x: int, z: int) -> Vector2:
	var b := Vector2(INF, -INF)
	for j in range(0, CHUNK + 1, 4):
		for i in range(0, CHUNK + 1, 4):
			var h := img.get_pixel(mini(x + i, WorldData.SIZE - 1), mini(z + j, WorldData.SIZE - 1)).r
			b = Vector2(minf(b.x, h), maxf(b.y, h))
	return Vector2(b.x - 1.0, b.y + 1.0)


## Flat grid with a skirt: border vertices are doubled 1.5 m lower (VERTEX.y).
func _chunk_mesh(step: int) -> ArrayMesh:
	var n := CHUNK / step
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	for j in range(-1, n + 2):
		for i in range(-1, n + 2):
			var ci := clampi(i, 0, n)
			var cj := clampi(j, 0, n)
			v.append(Vector3(ci * step, -1.5 if ci != i or cj != j else 0.0, cj * step))
	var row := n + 3
	for j in n + 2:
		for i in n + 2:
			var q := j * row + i
			idx.append_array([q, q + 1, q + row, q + row, q + 1, q + row + 1])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	var nor := PackedVector3Array()
	nor.resize(v.size())
	nor.fill(Vector3.UP)
	a[Mesh.ARRAY_NORMAL] = nor
	a[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return mesh
