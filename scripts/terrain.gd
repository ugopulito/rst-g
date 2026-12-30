class_name Terrain
extends Node3D
## Terrain rendering (GPU displaced chunks) and collision, from the baked maps.

const CHUNK := 64
const NEAR_RANGE := 110.0
const MIDDLE_RANGE := 300.0

@export var material: ShaderMaterial
@export var outer_mesh: Mesh


func build(data: WorldData, height_tex: Texture2D, mask_tex: Texture2D, mud_tex: Texture2D) -> void:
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
	var outer := MeshInstance3D.new()
	outer.mesh = outer_mesh
	outer.material_override = material.duplicate()
	(outer.material_override as ShaderMaterial).set_shader_parameter("outer", true)
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(outer)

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
