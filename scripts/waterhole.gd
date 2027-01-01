class_name Waterhole
extends MeshInstance3D
## Water surface with a planar reflection, rendered only when the player is near.

## Render layer of what the mirror ignores (grass, water): layer 2.
const NO_REFLECTION := 2
const MIRROR_RANGE := 55.0

@export var material: ShaderMaterial
var _view := SubViewport.new()
var _camera := Camera3D.new()
var _level := 0.0
## Resolution of the reflection, relative to the window.
var mirror_scale := 0.35


## Reads the relief to find water near the camera, on maps with a stream.
var _data: WorldData


func build(data: WorldData, height_tex: Texture2D, map := "savane") -> void:
	if map == "forest":
		_data = data
		material = material.duplicate()
		material.set_shader_parameter("mud", Color(0.20, 0.17, 0.11))
		material.set_shader_parameter("deep", Color(0.030, 0.045, 0.035))
		material.set_shader_parameter("murkiness", 1.3)
	_level = data.pond.y
	position = Vector3(data.pond.x, _level, data.pond.z)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * (data.pond.w * 2.0 + 14.0)
	mesh = plane
	material_override = material
	layers = NO_REFLECTION
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_view.positional_shadow_atlas_size = 0
	_camera.cull_mask = 0xFFFFF & ~NO_REFLECTION
	_camera.far = 160.0 if _data else 3000.0
	_view.add_child(_camera)
	add_child(_view)
	material.set_shader_parameter("height_map", height_tex)
	material.set_shader_parameter("mirror", _view.get_texture())


func depth_at(p: Vector3, ground: float) -> float:
	if Vector2(p.x - position.x, p.z - position.z).length() > (mesh as PlaneMesh).size.x * 0.5:
		return 0.0
	return maxf(_level - ground, 0.0)


## force: render the mirror even from afar, to compile its shaders at start-up.
func update_mirror(cam: Camera3D, force := false) -> void:
	var away := Vector2(cam.global_position.x - position.x, cam.global_position.z - position.z).length() if not _data else _away(cam.global_position)
	var on := force or (away < MIRROR_RANGE and cam.global_position.y > _level)
	material.set_shader_parameter("mirror_mix", 1.0 - smoothstep(MIRROR_RANGE * 0.7, MIRROR_RANGE, away) if on else 0.0)
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	if not on:
		return
	var size := Vector2i(Vector2(cam.get_viewport().get_visible_rect().size) * mirror_scale)
	if _view.size != size:
		_view.size = size
	# Reflect the camera, then flip its up axis to keep a right-handed basis:
	# the picture comes out upside down and the shader flips it back.
	var b := cam.global_basis
	var r := func(v: Vector3) -> Vector3: return Vector3(v.x, -v.y, v.z)
	var p := cam.global_position
	_camera.global_transform = Transform3D(Basis(r.call(b.x), -r.call(b.y), r.call(b.z)), Vector3(p.x, 2.0 * _level - p.y, p.z))
	_camera.fov = cam.fov


## Rough distance to the stream.
func _away(p: Vector3) -> float:
	for r: float in [0.0, 7.0, 14.0, 22.0, 30.0]:
		for k in 8:
			var q := Vector2(p.x, p.z) + Vector2.from_angle(k * TAU / 8.0) * r
			if _data.height_at(q.x, q.y) < _level - 0.1:
				return r + 8.0
	return 1e6


## step: strength of the rings around the walker, 0 when out of the water.
func set_wader(p: Vector3, strength: float) -> void:
	material.set_shader_parameter("wader", Vector3(p.x, p.z, strength))
