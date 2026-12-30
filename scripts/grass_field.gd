class_name GrassField
extends Node3D
## Three rings of grass tiles centred on the camera. The whole node jumps by one
## tile when the camera changes tile; the shader places tufts on the ground.

const TILE := 8.0
## Mesh, tufts per tile, ring begin, ring end (metres).
const RINGS := [
	["res://assets/generated/grass_lod0.res", 560, 0.0, 14.0],
	["res://assets/generated/grass_lod1.res", 250, 11.0, 45.0],
	["res://assets/generated/grass_lod2.res", 85, 40.0, 120.0],
]

@export var material: ShaderMaterial

var materials: Array[ShaderMaterial] = []


func build(data: WorldData, height_tex: Texture2D, mask_tex: Texture2D, mud_tex: Texture2D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for ring: Array in RINGS:
		var mat: ShaderMaterial = material.duplicate()
		mat.set_shader_parameter("height_map", height_tex)
		mat.set_shader_parameter("mask_map", mask_tex)
		mat.set_shader_parameter("mud_map", mud_tex)
		materials.append(mat)
		mat.set_shader_parameter("pond", data.pond)
		mat.set_shader_parameter("ring_begin", ring[2])
		mat.set_shader_parameter("ring_end", ring[3])
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = load(ring[0])
		mm.instance_count = ring[1]
		for k in mm.instance_count:
			var b := Basis(Vector3.UP, rng.randf() * TAU)
			mm.set_instance_transform(k, Transform3D(b, Vector3(rng.randf() * TILE, 0, rng.randf() * TILE)))
		var reach := ceili(float(ring[3]) / TILE)
		for j in range(-reach, reach + 1):
			for i in range(-reach, reach + 1):
				# Distance range from any camera position inside the centre tile.
				var c := Vector2(i, j).length() * TILE
				if c - TILE * 1.5 > float(ring[3]) or c + TILE * 1.5 < float(ring[2]):
					continue
				var node := MultiMeshInstance3D.new()
				node.multimesh = mm
				node.material_override = mat
				node.position = Vector3(i * TILE, 0, j * TILE)
				node.custom_aabb = AABB(Vector3(-1, -60, -1), Vector3(TILE + 2, 120, TILE + 2))
				node.layers = Waterhole.NO_REFLECTION
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(node)


func follow(cam: Vector3) -> void:
	position = Vector3(floorf(cam.x / TILE) * TILE, 0, floorf(cam.z / TILE) * TILE)
