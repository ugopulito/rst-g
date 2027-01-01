class_name GrassField
extends Node3D
## Rings of grass tiles centred on the camera. Each ring jumps by one tile when the
## camera changes tile; the shader places tufts on the ground.

## Mesh, tufts per 8 x 8 m, ring begin, ring end, leafy herbs or grass, tile size
## (metres). Far rings use wide tiles: fewer draw calls.
const RINGS := [
	["res://assets/generated/grass_lod0.res", 560, 0.0, 10.0, false, 4.0],
	["res://assets/generated/grass_lod1.res", 260, 7.0, 44.0, false, 8.0],
	["res://assets/generated/grass_lod2.res", 110, 39.0, 135.0, false, 32.0],
	["res://assets/generated/herb.res", 150, 0.0, 18.0, true, 6.0],
	["res://assets/generated/herb_far.res", 60, 14.0, 60.0, true, 24.0],
]

## Undergrowth of the forest: clumps of scanned plants. Fifth value: ferns or grass.
const FOREST := [
	["res://assets/generated/forest/tuft_0.res", 20, 0.0, 9.0, false, 3.0],
	["res://assets/generated/forest/tuft_1.res", 17, 7.0, 34.0, false, 6.0],
	["res://assets/generated/forest/fern_0.res", 9, 0.0, 12.0, true, 4.0],
	["res://assets/generated/forest/fern_1.res", 8, 10.0, 48.0, true, 8.0],
]

## Scanned tufts among the blades of the dry maps.
const SCANNED := [
	["res://assets/generated/forest/tuft_0.res", 20, 0.0, 9.0, false, 3.0],
	["res://assets/generated/forest/tuft_1.res", 17, 7.0, 34.0, false, 6.0],
]

## Tufts allocated, relative to the counts above; thin() picks how many are drawn.
const DENSEST := 1.8

@export var material: ShaderMaterial

var _rings: Array[Node3D] = []
var _tufts: Array[MultiMesh] = []
var materials: Array[ShaderMaterial] = []


func build(data: WorldData, height_tex: Texture2D, mask_tex: Texture2D, mud_tex: Texture2D, map := "savane") -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var rings: Array = FOREST if map == "forest" else RINGS + SCANNED
	for ring: Array in rings:
		var tile: float = ring[5]
		var parent := Node3D.new()
		parent.set_meta("tile", tile)
		_rings.append(parent)
		add_child(parent)
		var mat: ShaderMaterial = material.duplicate()
		var scanned: bool = "forest/" in (ring[0] as String)
		if map == "canyon":
			Terrain.tint(mat)
		if scanned:
			mat.shader = preload("res://shaders/undergrowth.gdshader")
			mat.set_shader_parameter("fern", ring[4])
			mat.set_shader_parameter("albedo_tex", load("res://assets/textures/forest/%s_diff.png" % ("fern_02" if ring[4] else "grass_medium_01")))
			if map != "forest":
				mat.set_shader_parameter("dry", 0.8)
				mat.set_shader_parameter("share", 0.5 if map == "savane" else 0.35)
				mat.set_shader_parameter("tint_a", Color(1.0, 0.80, 0.50))
				mat.set_shader_parameter("tint_b", Color(0.95, 0.90, 0.58))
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
		mm.instance_count = int(ring[1] * tile * tile / 64.0 * DENSEST)
		_tufts.append(mm)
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
				node.custom_aabb = AABB(Vector3(-1, -60, -1), Vector3(tile + 2, 380, tile + 2))
				node.layers = Waterhole.NO_REFLECTION
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				parent.add_child(node)


func follow(cam: Vector3) -> void:
	for ring in _rings:
		var tile: float = ring.get_meta("tile")
		var corner := Vector3(floorf(cam.x / tile) * tile, 0, floorf(cam.z / tile) * tile)
		if ring.position == corner:
			continue
		ring.position = corner
		# The grass itself did not move: no motion vectors, or FSR 2 smears it.
		for node: GeometryInstance3D in ring.get_children():
			RenderingServer.instance_teleport(node.get_instance())


## density: from 0 to DENSEST. Tufts are in random order, so any part is even.
func thin(density: float) -> void:
	for mm in _tufts:
		mm.visible_instance_count = int(mm.instance_count * density / DENSEST)
