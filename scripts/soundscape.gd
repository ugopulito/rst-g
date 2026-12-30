class_name Soundscape
extends Node
## Ambience mixed from the hour, and footsteps from the ground under the player.

const STEPS := {
	"grass": [preload("res://assets/sounds/leaves01.ogg"), preload("res://assets/sounds/leaves02.ogg")],
	"path": [preload("res://assets/sounds/gravel.ogg")],
	"water": [preload("res://assets/sounds/mud02.ogg")],
}
const STEP_DB := {"grass": -17.0, "path": -20.0, "water": -10.0}

var _loops := {}
var _step := AudioStreamPlayer.new()


func _ready() -> void:
	for id: String in ["birds", "wind", "crickets"]:
		var p := AudioStreamPlayer.new()
		p.stream = load("res://assets/sounds/%s.%s" % [id, "mp3" if id == "crickets" else "wav"])
		p.volume_db = -80.0
		add_child(p)
		p.play(randf() * 5.0)
		_loops[id] = p
	add_child(_step)


func mix(hour: float, night: float, height_above: float) -> void:
	# Loudest at dawn, thinner in the heat of the day.
	var birds := (1.0 - night) * (0.55 + 0.45 * exp(-pow((hour - 7.0) / 1.8, 2.0)))
	var gust := 0.7 + 0.3 * sin(Time.get_ticks_msec() * 0.00031)
	_level("birds", birds * 0.17 * clampf(1.0 - height_above / 60.0, 0.2, 1.0))
	_level("crickets", smoothstep(0.1, 0.8, night) * 0.30)
	_level("wind", (0.10 + 0.05 * (1.0 - night)) * gust * (1.0 + clampf(height_above / 40.0, 0.0, 1.5)))


func _level(id: String, level: float) -> void:
	(_loops[id] as AudioStreamPlayer).volume_db = linear_to_db(maxf(level, 0.0001))


func footstep(ground: String, running: bool) -> void:
	var set_: Array = STEPS[ground]
	_step.stream = set_[randi() % set_.size()]
	_step.pitch_scale = randf_range(0.86, 1.12)
	_step.volume_db = STEP_DB[ground] + randf_range(-2.0, 1.0) + (4.0 if running else 0.0)
	_step.play()
