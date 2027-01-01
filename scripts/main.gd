extends Node3D
## Loads the baked world, wires the systems together and drives the HUD.

## Map in use: it follows the circuit chosen in the garage.
var map := "savane"
var DATA: WorldData

## Frames given to each of the map's views behind the black cover, so shaders compile
## before the ride starts.
const WARM_FRAMES := 3
const HELP_KEYS := "ZQSD marcher ou conduire   Maj courir ou wheelie   S + Ctrl stoppie   en l'air : Espace + Q / D whip, A salto   Espace sauter ou freiner   E moto   C vue   F vol libre
R course chronométrée   T changer l'heure   Tab garage   G qualité d'image   Échap souris   H masquer l'aide"
const HELP_PAD := "Moto : RT gaz   LT frein   stick gauche tourner   bas wheelie, haut + LT stoppie   B déraper   en l'air : A + stick whip, X salto   Y monter ou descendre   LB vue
À pied : stick gauche marcher   RB courir   A sauter   Croix : gauche course chronométrée, haut heure, bas qualité, droite vol libre   Back garage   Start masquer l'aide"

var _frames := 0
var _fading := false
var _scout := Camera3D.new()
## Circuit in use when the garage was opened.
var _circuit := 0

@onready var cover: ColorRect = $HUD/Cover
@onready var player: Player = $Player
@onready var grass: GrassField = $Grass
@onready var daylight: Daylight = $Sun
@onready var water: Waterhole = $Waterhole
@onready var fire: Campfire = $Campfire
@onready var sound: Soundscape = $Soundscape
@onready var tracks: GroundDeform = $Tracks
@onready var moto: Motorcycle = $Motorcycle
@onready var graphics: Graphics = $Graphics
@onready var trial: TimeTrial = $TimeTrial
@onready var lap: Label = $HUD/Lap
@onready var hint: Label = $HUD/Hint
@onready var gauge: Label = $HUD/Gauge
@onready var help: Label = $HUD/Help
@onready var toast: Label = $HUD/Toast
@onready var garage: Garage = $HUD/Garage
@onready var minimap: Minimap = $HUD/Minimap


func _ready() -> void:
	garage.restore()
	map = WorldData.map_of(garage.choice.circuit)
	var place: Dictionary = WorldData.MAPS[map]
	DATA = load(place.dir + "world.res")
	moto.position = Vector3(place.bike.x, 0, place.bike.y)
	moto.rotation.y = deg_to_rad(place.bike.z)
	player.position = Vector3(place.walker.x, 0, place.walker.y)
	player.rotation.y = deg_to_rad(place.walker.z)
	daylight.hour = place.hour
	graphics.reach = place.reach
	daylight.turn = place.turn
	daylight.haze = place.haze
	var height_tex := ImageTexture.create_from_image(DATA.height)
	var mask_tex := ImageTexture.create_from_image(DATA.mask)
	var mud_tex := ImageTexture.create_from_image(DATA.mud)
	var terrain: Terrain = $Terrain
	terrain.build(DATA, height_tex, mask_tex, mud_tex, map)
	($Scatter as Scatter).build(DATA, map)
	grass.build(DATA, height_tex, mask_tex, mud_tex, map)
	tracks.build(DATA, terrain.material, grass.materials)
	water.build(DATA, height_tex, map)
	fire.build(DATA, place.camp)
	trial.build(DATA, moto)
	trial.told.connect(_say)
	garage.changed.connect(_on_choice)
	garage.closed.connect(_leave_garage)
	trial.choose(garage.choice.circuit, garage.choice.bike)
	moto.equip(garage.choice.bike)
	_paint()
	minimap.setup(trial, moto)
	graphics.restore()
	_show_keys()
	player.stepped.connect(_on_step)
	player.looked.connect(moto.looked)
	moto.setup(DATA, tracks)
	moto.told.connect(_say)
	player.position.y = DATA.height_at(player.position.x, player.position.z) + 0.1


func _process(delta: float) -> void:
	_drive(delta)
	if _scout:
		_warm_up()
	var eye := get_viewport().get_camera_3d()
	var cam := eye.global_position
	RenderingServer.global_shader_parameter_set("view_pos", cam)
	grass.follow(cam)
	tracks.follow(cam)
	var feet := player.global_position
	var ground := DATA.height_at(feet.x, feet.z)
	player.water_depth = water.depth_at(feet, ground) if feet.y < DATA.pond.y else 0.0
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	water.set_wader(feet, minf(speed / Player.WALK, 1.5) if player.water_depth > 0.02 else 0.0)
	water.update_mirror(eye, _scout != null)
	water.material.set_shader_parameter("sky_tint", daylight.sky_colour)
	fire.burn(daylight.night, delta)
	sound.mix(daylight.hour, daylight.night, cam.y - ground)


func _warm_up() -> void:
	if _frames == 0:
		add_child(_scout)
		_scout.make_current()
	var k := _frames / WARM_FRAMES
	_frames += 1
	var views: Array = WorldData.MAPS[map].views
	if k >= views.size():
		trial.stop()
		_scout.queue_free()
		_scout = null
		player.camera.make_current()
		create_tween().tween_property(cover, "modulate:a", 0.0, 0.8)
		return
	moto.warm_up()
	trial.warm_up()
	var v: Vector3 = views[k]
	_scout.global_position = Vector3(v.x, DATA.height_at(v.x, v.y) + 2.0, v.y)
	_scout.rotation_degrees = Vector3(0, v.z, 0)


## Feeds the motorcycle with the ground under it and shows its prompts.
func _drive(delta: float) -> void:
	var p := moto.global_position
	var m := _ground(p)
	moto.grip_path = clampf(maxf(m.a, m.g * 0.7), 0.0, 1.0)
	moto.water_depth = water.depth_at(p, DATA.height_at(p.x, p.z))
	moto.night = daylight.night
	moto.update_view(delta)
	if moto.crashed and moto.down > 3.6:
		_remount()
	if garage.visible:
		garage.watch(p, DATA.height_at, delta)
	hint.visible = not garage.visible and not player.riding and not player.flying and moto.near(player.global_position)
	gauge.visible = player.riding and not garage.visible
	minimap.visible = gauge.visible
	_show_lap()
	gauge.text = "%d km/h" % roundi(absf(moto.speed) * 3.6)


## Clock, gap at the last gate, then the best lap.
func _show_lap() -> void:
	lap.visible = gauge.visible and (trial.running or trial.best > 0.0)
	if not lap.visible:
		return
	var lines := PackedStringArray()
	if trial.running:
		lines.append(TimeTrial.clock(trial.time))
	if trial.gap != INF:
		lines.append(TimeTrial.signed(trial.gap))
	if trial.best > 0.0:
		lines.append("Record " + TimeTrial.clock(trial.best))
	lap.text = "\n".join(lines)
	lap.modulate = Color.WHITE if trial.gap == INF else Color(0.6, 1.0, 0.6) if trial.gap <= 0.0 else Color(1.0, 0.72, 0.6)


## Opens the menu, at a standstill: it holds the bike and the rider where they are.
func _enter_garage() -> void:
	if moto.crashed or player.riding and absf(moto.speed) > 4.0:
		_say("Arrête-toi pour ouvrir le garage")
		return
	trial.stop()
	player.held = true
	moto.shown = true
	moto.hold()
	help.hide()
	_circuit = garage.choice.circuit
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	garage.open(Pad.used)


func _leave_garage() -> void:
	player.held = false
	moto.shown = false
	moto.set_physics_process(true)
	player.camera.make_current()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if WorldData.map_of(garage.choice.circuit) != map:
		# Another map: load everything again behind the cover.
		cover.modulate.a = 1.0
		_reload.call_deferred()
		return
	# Another circuit starts elsewhere on the map.
	if garage.choice.circuit != _circuit:
		_restart()


func _reload() -> void:
	await RenderingServer.frame_post_draw
	get_tree().reload_current_scene()


func _on_choice(id: String) -> void:
	if (id == "circuit" or id == "bike") and WorldData.map_of(garage.choice.circuit) == map:
		trial.choose(garage.choice.circuit, garage.choice.bike)
	if id == "bike":
		moto.equip(garage.choice.bike)
	_paint()


func _paint() -> void:
	Gear.paint(moto, garage.looks())


## Fades to black while the rider gets back on.
func _remount() -> void:
	_behind_cover(moto.remount)


## Back to the start line, mounting first when on foot.
func _restart() -> void:
	_behind_cover(func() -> void:
		if not player.riding:
			moto.mount(player)
		trial.restart())


func _behind_cover(action: Callable) -> void:
	if _fading:
		return
	_fading = true
	var t := create_tween()
	t.tween_property(cover, "modulate:a", 1.0, 0.25)
	t.tween_callback(action)
	t.tween_interval(0.1)
	t.tween_property(cover, "modulate:a", 0.0, 0.35)
	t.tween_callback(func() -> void: _fading = false)


func _ground(p: Vector3) -> Color:
	return DATA.mask.get_pixel(clampi(int(p.x - WorldData.ORIGIN), 0, WorldData.SIZE - 1), clampi(int(p.z - WorldData.ORIGIN), 0, WorldData.SIZE - 1))


func _on_step(running: bool) -> void:
	var m := _ground(player.global_position)
	sound.footstep("water" if player.water_depth > 0.02 else "path" if maxf(m.a, m.g) > 0.5 else "grass", running)


func _input(event: InputEvent) -> void:
	if Pad.watch(event):
		_show_keys()


## Prompts for the device in use.
func _show_keys() -> void:
	hint.text = "%s : monter sur la moto" % ("Y" if Pad.used else "E")
	help.text = HELP_PAD if Pad.used else HELP_KEYS


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("garage"):
		if garage.visible:
			garage.close()
		elif not _scout and not _fading:
			_enter_garage()
	elif garage.visible:
		return
	elif event.is_action_pressed("next_hour"):
		_say(daylight.next_hour())
	elif event.is_action_pressed("mount"):
		if moto.crashed:
			if moto.down > 0.8:
				_remount()
		elif player.riding:
			if absf(moto.speed) < 4.0:
				moto.dismount()
			else:
				_say("Ralentis pour descendre")
		elif hint.visible:
			moto.mount(player)
	elif event.is_action_pressed("restart") and not _scout:
		_restart()
	elif event.is_action_pressed("view") and player.riding:
		moto.chase = not moto.chase
	elif event.is_action_pressed("fly") and not player.riding:
		_say("Vol libre" if not player.flying else "À pied")
	elif event.is_action_pressed("quality"):
		_say("Qualité : " + graphics.next())
	elif event.is_action_pressed("help"):
		help.visible = not help.visible


func _say(text: String) -> void:
	toast.text = text
	toast.modulate.a = 1.0
	create_tween().tween_property(toast, "modulate:a", 0.0, 1.2).set_delay(1.4)
