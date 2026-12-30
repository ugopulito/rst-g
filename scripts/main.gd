extends Node3D
## Loads the baked world, wires the systems together and drives the HUD.

const DATA: WorldData = preload("res://assets/generated/world.res")

@onready var player: Player = $Player
@onready var grass: GrassField = $Grass
@onready var daylight: Daylight = $Sun
@onready var water: Waterhole = $Waterhole
@onready var fire: Campfire = $Campfire
@onready var sound: Soundscape = $Soundscape
@onready var moto: Motorcycle = $Motorcycle
@onready var hint: Label = $HUD/Hint
@onready var gauge: Label = $HUD/Gauge
@onready var help: Label = $HUD/Help
@onready var toast: Label = $HUD/Toast


func _ready() -> void:
	var height_tex := ImageTexture.create_from_image(DATA.height)
	var mask_tex := ImageTexture.create_from_image(DATA.mask)
	($Terrain as Terrain).build(DATA, height_tex, mask_tex)
	($Scatter as Scatter).build(DATA)
	grass.build(DATA, height_tex, mask_tex)
	water.build(DATA, height_tex)
	fire.build(DATA)
	player.stepped.connect(_on_step)
	player.looked.connect(moto.looked)
	moto.position.y = DATA.height_at(moto.position.x, moto.position.z) + 0.05
	player.position.y = DATA.height_at(player.position.x, player.position.z) + 0.1


func _process(delta: float) -> void:
	_drive(delta)
	var eye := get_viewport().get_camera_3d()
	var cam := eye.global_position
	RenderingServer.global_shader_parameter_set("view_pos", cam)
	grass.follow(cam)
	var feet := player.global_position
	var ground := DATA.height_at(feet.x, feet.z)
	player.water_depth = water.depth_at(feet, ground) if feet.y < DATA.pond.y else 0.0
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	water.set_wader(feet, minf(speed / Player.WALK, 1.5) if player.water_depth > 0.02 else 0.0)
	water.update_mirror(eye)
	water.material.set_shader_parameter("sky_tint", daylight.sky_colour)
	fire.burn(daylight.night, delta)
	sound.mix(daylight.hour, daylight.night, cam.y - ground)


## Feeds the motorcycle with the ground under it and shows its prompts.
func _drive(delta: float) -> void:
	var p := moto.global_position
	var m := _ground(p)
	moto.grip_path = clampf(maxf(m.a, m.g * 0.7), 0.0, 1.0)
	moto.water_depth = water.depth_at(p, DATA.height_at(p.x, p.z))
	moto.night = daylight.night
	moto.update_view(DATA, delta)
	hint.visible = not player.riding and not player.flying and moto.near(player.global_position)
	gauge.visible = player.riding
	gauge.text = "%d km/h" % roundi(absf(moto.speed) * 3.6)


func _ground(p: Vector3) -> Color:
	return DATA.mask.get_pixel(clampi(int(p.x - WorldData.ORIGIN), 0, WorldData.SIZE - 1), clampi(int(p.z - WorldData.ORIGIN), 0, WorldData.SIZE - 1))


func _on_step(running: bool) -> void:
	var m := _ground(player.global_position)
	sound.footstep("water" if player.water_depth > 0.02 else "path" if maxf(m.a, m.g) > 0.5 else "grass", running)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo:
		return
	match (event as InputEventKey).physical_keycode:
		KEY_T:
			_say(daylight.next_hour())
		KEY_E:
			if player.riding:
				if absf(moto.speed) < 4.0:
					moto.dismount()
				else:
					_say("Ralentis pour descendre")
			elif hint.visible:
				moto.mount(player)
		KEY_F when not player.riding:
			_say("Vol libre" if not player.flying else "À pied")
		KEY_H:
			help.visible = not help.visible


func _say(text: String) -> void:
	toast.text = text
	toast.modulate.a = 1.0
	create_tween().tween_property(toast, "modulate:a", 0.0, 1.2).set_delay(1.4)
