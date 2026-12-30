class_name GrassField
extends Node3D
## Rings of grass tiles centred on the camera. Each ring jumps by one tile when the
## camera changes tile; the shader places tufts on the ground.

## Mesh, tufts per 8 x 8 m, ring begin, ring end, leafy herbs or grass, tile size
## (metres). Far rings use wide tiles: fewer draw calls.
const RINGS := [
	["res://assets/generated/grass_lod0.res", 640, 0.0, 13.0, false, 8.0],
	["res://assets/generated/grass_lod1.res", 300, 10.0, 44.0, false, 16.0],
	["res://assets/generated/grass_lod2.res", 110, 39.0, 135.0, false, 32.0],
	["res://assets/generated/herb.res", 190, 0.0, 22.0, true, 8.0],
	["res://assets/generated/herb_far.res", 80, 18.0, 70.0, true, 24.0],
]

@export var material: ShaderMaterial

var _rings: Array[Node3D] = []
var materials: Array[ShaderMaterial] = []


func build(data: WorldData, height_tex: Texture2D, mask_tex: Texture2D, mud_tex: Texture2D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for ring: Array in RINGS:
		var tile: float = ring[5]
		var parent := Node3D.new()
		parent.set_meta("tile", tile)
		_rings.append(parent)
		add_child(parent)
		var mat: ShaderMaterial = material.duplicate()
		mat.set_shader_parameter("height_map", height_tex)
		mat.set_shader_parameter("mask_map", mask_tex)
		mat.set_shader_parameter("mud_map", mud_tex)
		materials.append(mat)
		mat.set_shader_parameter("pond", data.pond)
		mat.set_shader_parameter("herb", ring[4])
		mat.set_shader_parameter("ring_begin", ring[2])
		mat.set_shader_parameter("ring_end", ring[3])
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = load(ring[0])
		mm.instance_count = int(ring[1] * tile * tile / 64.0)
		for k in mm.instance_count:
			var b := Basis(Vector3.UP, rng.randf() * TAU)
			mm.set_instance_transform(k, Transform3D(b, Vector3(rng.randf() * tile, 0, rng.randf() * tile)))
		var reach := ceili(float(ring[3]) / tile)
		for j in range(-reach, reach + 1):
			for i in range(-reach, reach + 1):
				# Distance range from any camera position inside the centre tile.
				var c := Vector2(i, j).length() * tile
				if c - tile * 1.5 > float(ring[3]) or c + tile * 1.5 < float(ring[2]):
					continue
				var node := MultiMeshInstance3D.new()
				node.multimesh = mm
				node.material_override = mat
				node.position = Vector3(i * tile, 0, j * tile)
				node.custom_aabb = AABB(Vector3(-1, -60, -1), Vector3(tile + 2, 120, tile + 2))
				node.layers = Waterhole.NO_REFLECTION
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				parent.add_child(node)


func follow(cam: Vector3) -> void:
	for ring in _rings:
		var tile: float = ring.get_meta("tile")
		ring.position = Vector3(floorf(cam.x / tile) * tile, 0, floorf(cam.z / tile) * tile)
