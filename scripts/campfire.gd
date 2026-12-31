class_name Campfire
extends Node3D
## Campfire that lights itself at dusk: flames, embers, flickering light, sound.

@export var flame_material: ShaderMaterial
var _light := OmniLight3D.new()
var _embers := CPUParticles3D.new()
var _flames := MeshInstance3D.new()
var _sound := AudioStreamPlayer3D.new()
var _heat := 0.0


func build(data: WorldData, at: Vector2) -> void:
	position.x = at.x
	position.z = at.y
	position.y = data.height_at(position.x, position.z)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	# Hearth stones and logs, from the meshes already used by the world.
	var stone := Scatter.prop_material("namaqualand_boulder_06", {"saturation": 0.4, "tint": Color(0.6, 0.6, 0.62)})
	for k in 11:
		var a := TAU * k / 11.0 + rng.randf_range(-0.1, 0.1)
		_piece("namaqualand_boulder_06_lod1", stone, Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, rng.randf_range(-0.3, 0.3))).scaled(Vector3.ONE * rng.randf_range(0.2, 0.28)), Vector3(cos(a), -0.02, sin(a)) * Vector3(0.62, 1, 0.62)))
	var wood := Scatter.prop_material("dead_tree_trunk_02", {"tint": Color(0.45, 0.38, 0.33)})
	for k in 6:
		var a := TAU * k / 6.0
		_piece("dead_tree_trunk_02_lod1", wood, Transform3D(Basis.from_euler(Vector3(0, -a, 0.55)).scaled(Vector3.ONE * 0.16), Vector3(cos(a) * 0.17, 0.05, sin(a) * 0.17)))
	# A log to sit on.
	_piece("dead_tree_trunk_02_lod1", wood, Transform3D(Basis(Vector3.UP, 0.4).scaled(Vector3.ONE * 0.5), Vector3(0.4, -0.05, 1.7)))

	var quad := QuadMesh.new()
	quad.size = Vector2(1.15, 1.6)
	quad.center_offset = Vector3(0, 0.78, 0)
	_flames.mesh = quad
	_flames.material_override = flame_material
	_flames.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_flames)
	_light.position.y = 1.05
	_light.light_color = Color(1.0, 0.60, 0.30)
	_light.omni_range = 18.0
	_light.omni_attenuation = 1.3
	_light.shadow_enabled = true
	add_child(_light)

	var ember := QuadMesh.new()
	ember.size = Vector2.ONE * 0.018
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	glow.albedo_color = Color(3.0, 1.1, 0.25)
	ember.material = glow
	_embers.mesh = ember
	_embers.amount = 26
	_embers.lifetime = 2.6
	_embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_embers.emission_sphere_radius = 0.18
	_embers.position.y = 0.3
	_embers.direction = Vector3.UP
	_embers.spread = 24.0
	_embers.gravity = Vector3(0.25, 0.7, 0.1)
	_embers.initial_velocity_min = 0.4
	_embers.initial_velocity_max = 1.3
	_embers.scale_amount_min = 0.4
	add_child(_embers)

	_sound.stream = preload("res://assets/sounds/fire.wav")
	_sound.unit_size = 3.0
	_sound.max_distance = 40.0
	_sound.position.y = 0.3
	add_child(_sound)
	_sound.play()


func _piece(mesh: String, mat: Material, t: Transform3D) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = load("res://assets/generated/%s.res" % mesh)
	mi.material_override = mat
	mi.transform = t
	add_child(mi)


func burn(night: float, delta: float) -> void:
	_heat = move_toward(_heat, smoothstep(0.0, 0.3, night), delta * 0.5)
	var t := Time.get_ticks_msec() / 1000.0
	var flicker := 0.82 + 0.10 * sin(t * 11.0) + 0.07 * sin(t * 23.7 + 1.0) + 0.05 * sin(t * 5.1)
	_light.light_energy = 9.0 * _heat * flicker
	_light.visible = _heat > 0.01
	_flames.visible = _heat > 0.01
	flame_material.set_shader_parameter("heat", _heat)
	_embers.emitting = _heat > 0.5
	_sound.volume_db = linear_to_db(maxf(_heat * 0.9, 0.0001))
