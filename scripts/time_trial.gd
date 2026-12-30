class_name TimeTrial
extends Node3D
## Timed laps of the chosen circuit: gates to pass in order, a flying start, the
## gap at each gate, and the best lap replayed by a ghost bike. The clock starts
## by itself when the start line is crossed the right way.

signal told(text: String)

## Distance from the middle of the track to a post, and still counted, in metres.
const HALF := 4.2
const REACH := 6.0
## Restart distance before the line, in metres.
const RUN_UP := 22.0
## Ghost: seconds between two samples, floats per sample (position, quaternion).
const STEP := 0.05
const STRIDE := 7

## Best lap kept between runs, one file per circuit and bike; tests use their own.
var file := "user://best_lap.dat"
var circuit := 0
## The circuit as points two metres apart, for the map.
var trace := PackedVector2Array()
var running := false
var time := 0.0
var last := 0.0
var best := 0.0
## Gate to pass next, 0 being the line.
var next := 0
## Gap to the best lap at the last gate, INF when unknown.
var gap := INF
var _bike: Motorcycle
var _data: WorldData
var _gates: Array[Transform3D] = []
var _posts: Array[Array] = []
var _splits := PackedFloat32Array()
var _best_splits := PackedFloat32Array()
var _track := PackedFloat32Array()
var _best_track := PackedFloat32Array()
var _before := Vector3.INF
var _ghost: Node3D
## Holds the gates of the circuit in use.
var _stage: Node3D
var _ghost_mat := StandardMaterial3D.new()
var _meshes := {}
var _idle: ShaderMaterial
var _lit: ShaderMaterial
var _beep := AudioStreamPlayer.new()


func build(data: WorldData, bike: Motorcycle) -> void:
	_bike = bike
	_data = data
	_load_parts()
	_ghost = Node3D.new()
	_stage = Node3D.new()
	add_child(_ghost)
	add_child(_stage)
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_mat.albedo_color = Color(0.55, 0.85, 1.0, 0.3)
	_beep.stream = _tone()
	_beep.volume_db = -12.0
	add_child(_beep)
	choose(circuit, 0)


## Sets the gates of a circuit up and finds the best lap done there with a bike.
func choose(c: int, bike: int) -> void:
	circuit = c
	trace = WorldData.trace(c)
	for old in _stage.get_children():
		_stage.remove_child(old)
		old.free()
	_gates.clear()
	_posts.clear()
	for k in (WorldData.CIRCUITS[c].gates as Array).size():
		var at := WorldData.loop_at(k, 0.0, c)
		var way := (WorldData.loop_at(k, 0.02, c) - WorldData.loop_at(k - 1, 0.98, c)).normalized()
		# Local -Z points along the lap.
		var gate := Transform3D(Basis.looking_at(Vector3(way.x, 0, way.y)), Vector3(at.x, 0, at.y))
		gate.origin.y = _data.height_at(at.x, at.y)
		_gates.append(gate)
		_posts.append(_build_gate(_data, gate, k == 0))
	for old in _ghost.get_children():
		old.free()
	var model: Node3D = (load("res://assets/vehicles/enduro.glb") as PackedScene).instantiate()
	_ghost.add_child(model)
	Bikes.fit(model, bike)
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = _ghost_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The first pair keeps the name used before there was a choice.
	file = "user://best_lap%s.dat" % ("" if c + bike == 0 else "_%d_%d" % [c, bike])
	last = 0.0
	best = 0.0
	_best_splits.clear()
	_best_track.clear()
	_load()
	stop()


## Place of the ghost, or INF when there is none.
func ghost_at() -> Vector3:
	return _ghost.global_position if _ghost.visible else Vector3.INF


func gate_at(k: int) -> Transform3D:
	return _gates[k]


## Shows the ghost during the start-up views, to compile its shader.
func warm_up() -> void:
	_ghost.visible = true
	_ghost.global_position = _gates[0].origin


## Back before the line, clock at zero.
func restart() -> void:
	var line := _gates[0]
	# Follow the circuit backwards from the line.
	var left := RUN_UP
	var t := 1.0
	var p := WorldData.loop_at(0, 0.0, circuit)
	while left > 0.0:
		t -= 0.005
		var q := WorldData.loop_at(-1, t, circuit)
		left -= p.distance_to(q)
		p = q
	var way := WorldData.loop_at(-1, t + 0.02, circuit) - p
	_bike.place(Vector3(p.x, line.origin.y, p.y), atan2(-way.x, -way.y))
	stop()


func stop() -> void:
	running = false
	time = 0.0
	next = 0
	gap = INF
	_before = Vector3.INF
	_ghost.visible = false
	_light()


func _physics_process(delta: float) -> void:
	if _bike == null or _bike.rider == null:
		if running:
			stop()
		_before = Vector3.INF
		return
	var now := _bike.global_position
	if running:
		time += delta
		if _track.size() / STRIDE * STEP <= time:
			var q := _bike.model.global_basis.get_rotation_quaternion()
			var p := _bike.model.global_position
			_track.append_array([p.x, p.y, p.z, q.x, q.y, q.z, q.w])
		_replay()
	# A jump in position is a restart or a remount, not a crossing.
	if _before != Vector3.INF and _before.distance_to(now) < 3.0:
		var a := _gates[next].affine_inverse() * _before
		var b := _gates[next].affine_inverse() * now
		if _crossed(a, b):
			_pass(delta * b.z / (a.z - b.z))
		elif running:
			var after := _gates[(next + 1) % _gates.size()].affine_inverse()
			if _crossed(after * _before, after * now):
				told.emit("Porte manquée : fais demi-tour, ou recommence")
	_before = now


## From before a gate to past it, in its own space.
func _crossed(a: Vector3, b: Vector3) -> bool:
	return a.z > 0.0 and b.z <= 0.0 and absf(b.x) < REACH


## late: time since the line itself, zero or negative.
func _pass(late: float) -> void:
	var at := time + late
	if next == 0:
		if running:
			_finish(at)
		running = true
		time = -late
		_splits.clear()
		_track.clear()
		_beep.pitch_scale = 1.5
	else:
		_splits.append(at)
		gap = at - _best_splits[next - 1] if best > 0.0 else INF
		_beep.pitch_scale = 1.0
	_beep.play()
	next = (next + 1) % _gates.size()
	_light()


func _finish(lap: float) -> void:
	last = lap
	gap = lap - best if best > 0.0 else INF
	if best > 0.0 and lap >= best:
		told.emit("Tour : %s  (%s)" % [clock(lap), signed(gap)])
		return
	told.emit("Record !  %s" % clock(lap) if best > 0.0 else "Premier tour : %s" % clock(lap))
	best = lap
	_best_splits = _splits.duplicate()
	_best_track = _track.duplicate()
	var f := FileAccess.open(file, FileAccess.WRITE)
	if f:
		f.store_var({"gates": WorldData.CIRCUITS[circuit].gates, "time": best, "splits": _best_splits, "track": _best_track})


func _load() -> void:
	if not FileAccess.file_exists(file):
		return
	var d: Variant = FileAccess.open(file, FileAccess.READ).get_var()
	# A lap of another circuit means nothing.
	if d is Dictionary and d.get("gates") == WorldData.CIRCUITS[circuit].gates:
		best = d.time
		_best_splits = d.splits
		_best_track = d.track


func _replay() -> void:
	var at := time / STEP
	var i := int(at)
	_ghost.visible = (i + 2) * STRIDE <= _best_track.size()
	if not _ghost.visible:
		return
	var a := _sample(i)
	_ghost.global_transform = a.interpolate_with(_sample(i + 1), at - i)
	# Fades out when it would hide the player.
	_ghost_mat.albedo_color.a = 0.34 * smoothstep(1.0, 5.0, _ghost.global_position.distance_to(_bike.global_position))


func _sample(i: int) -> Transform3D:
	var k := i * STRIDE
	return Transform3D(Basis(Quaternion(_best_track[k + 3], _best_track[k + 4], _best_track[k + 5], _best_track[k + 6]).normalized()), Vector3(_best_track[k], _best_track[k + 1], _best_track[k + 2]))


static func clock(t: float) -> String:
	return "%d:%05.2f" % [int(t / 60.0), fmod(t, 60.0)]


static func signed(t: float) -> String:
	return "%+.2f" % t


# --- Gates --------------------------------------------------------------------

func _light() -> void:
	for k in _posts.size():
		for mi: MeshInstance3D in _posts[k]:
			mi.material_override = _lit if k == next else _idle


## Stakes with a pennant, planted through old tyres; an arch over the line.
func _build_gate(data: WorldData, gate: Transform3D, line: bool) -> Array:
	var lit := []
	if line:
		_part("Arch", gate)
		_part("Banner", gate)
	for s: float in [-1.0, 1.0]:
		var foot := gate * Vector3((HALF + 0.9 if line else HALF) * s, 0, 0)
		foot.y = data.height_at(foot.x, foot.z)
		# The pennants point outwards.
		var turned := gate.basis if s > 0.0 else gate.basis * Basis(Vector3.UP, PI)
		if line:
			for k in 2:
				var spot := gate * Vector3((HALF + 0.75 + 0.5 * k) * s, 0, 0.95 + 0.35 * k)
				spot.y = data.height_at(spot.x, spot.z)
				_part("Barrel_01", Transform3D(turned * Basis(Vector3.UP, k * 1.9 + s), spot))
			foot = gate * Vector3((HALF + 0.12) * s, 0, 0)
			foot.y = data.height_at(foot.x, foot.z)
		else:
			_part("Stake", Transform3D(turned, foot))
			lit.append(_part("Flag", Transform3D(turned, foot)))
		for k in 2 if line else 1:
			_part("old_tyre", Transform3D(turned * Basis(Vector3.UP, k * 0.8) * Basis(Vector3.RIGHT, PI * 0.5 + 0.03), foot + Vector3(0.02 * k, 0.07 + 0.15 * k, 0)))
	return lit


## Loads the meshes and dresses them, once for all the gates.
func _load_parts() -> void:
	var props: Node = (load("res://assets/props/gates.glb") as PackedScene).instantiate()
	for mi: MeshInstance3D in props.find_children("*", "MeshInstance3D", true, false):
		_meshes[mi.name] = mi.mesh
	props.free()
	for id: String in ["old_tyre", "Barrel_01"]:
		var scan: Node = (load("res://assets/models/%s/%s.gltf" % [id, id]) as PackedScene).instantiate()
		_meshes[id] = (scan.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh.duplicate()
		scan.free()
		(_meshes[id] as Mesh).surface_set_material(0, Scatter.prop_material(id, {"dust_height": 0.3}))
	_idle = _cloth({"dye": Color(0.72, 0.30, 0.12)})
	_lit = _cloth({"dye": Color(1.0, 0.74, 0.02), "glow": 0.55})
	var looks := {
		"bark": Scatter.textured("eucalyptus_bark", {"dust_height": 0.5}), "rope": Scatter.textured("hessian_230", {"tint": Color(0.95, 0.85, 0.68)}),
		"cloth": _idle,
	}
	for id: String in ["Stake", "Arch", "Flag", "Banner"]:
		var mesh: Mesh = _meshes[id]
		for s in mesh.get_surface_count():
			mesh.surface_set_material(s, looks[mesh.surface_get_material(s).resource_name])
	_meshes["Banner"].surface_set_material(0, _cloth({"dye": Color(0.85, 0.82, 0.74), "checker": Vector2(20, 3), "hung": true, "sway": 0.035}))


func _cloth(params: Dictionary) -> ShaderMaterial:
	params["albedo_tex"] = load("res://assets/textures/rough_linen/rough_linen_diff.jpg")
	params["normal_tex"] = load("res://assets/textures/rough_linen/rough_linen_nor.jpg")
	return Scatter.shader_mat(preload("res://shaders/cloth.gdshader"), params)


func _part(id: String, t: Transform3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _meshes[id]
	mi.visibility_range_end = 320.0
	_stage.add_child(mi)
	mi.global_transform = t
	return mi


## Short pip, 660 Hz.
func _tone() -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	var data := PackedByteArray()
	data.resize(5292)
	for i in 2646:
		var t := i / 22050.0
		data.encode_s16(i * 2, int(sin(TAU * 660.0 * t) * exp(-t * 28.0) * minf(t * 400.0, 1.0) * 26000.0))
	wav.data = data
	return wav
