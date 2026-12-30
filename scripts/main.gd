extends Node3D
## Loads the baked world, wires the systems together and drives the HUD.

const DATA: WorldData = preload("res://assets/generated/world.res")

@onready var player: Player = $Player
@onready var grass: GrassField = $Grass
@onready var daylight: Daylight = $Sun
@onready var help: Label = $HUD/Help
@onready var toast: Label = $HUD/Toast


func _ready() -> void:
	var height_tex := ImageTexture.create_from_image(DATA.height)
	var mask_tex := ImageTexture.create_from_image(DATA.mask)
	($Terrain as Terrain).build(DATA, height_tex, mask_tex)
	($Scatter as Scatter).build(DATA)
	grass.build(height_tex, mask_tex)
	player.position.y = DATA.height_at(player.position.x, player.position.z) + 0.1


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d().global_position
	RenderingServer.global_shader_parameter_set("view_pos", cam)
	grass.follow(cam)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo:
		return
	match (event as InputEventKey).physical_keycode:
		KEY_T:
			_say(daylight.next_hour())
		KEY_F:
			_say("Vol libre" if not player.flying else "À pied")
		KEY_H:
			help.visible = not help.visible


func _say(text: String) -> void:
	toast.text = text
	toast.modulate.a = 1.0
	create_tween().tween_property(toast, "modulate:a", 0.0, 1.2).set_delay(1.4)
