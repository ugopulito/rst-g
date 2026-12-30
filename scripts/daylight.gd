class_name Daylight
extends DirectionalLight3D
## Sun, sky and haze presets, blended when the player changes the hour.

## Sun elevation and azimuth (degrees), energy, colours, haze density.
const HOURS := [
	{"name": "Fin d'après-midi", "el": 24.0, "az": 118.0, "energy": 2.1, "sun": Color(1.0, 0.85, 0.65), "zenith": Color(0.28, 0.48, 0.70), "horizon": Color(0.80, 0.86, 0.86), "glow": Color(1.0, 0.80, 0.52), "fog": Color(0.55, 0.66, 0.76), "haze": 0.00075, "ambient": 0.75},
	{"name": "Coucher du soleil", "el": 6.0, "az": 172.0, "energy": 2.0, "sun": Color(1.0, 0.50, 0.22), "zenith": Color(0.24, 0.32, 0.52), "horizon": Color(0.95, 0.62, 0.38), "glow": Color(1.0, 0.45, 0.16), "fog": Color(0.80, 0.52, 0.36), "haze": 0.0014, "ambient": 0.7},
	{"name": "Aube", "el": 11.0, "az": -60.0, "energy": 1.8, "sun": Color(1.0, 0.70, 0.48), "zenith": Color(0.34, 0.46, 0.66), "horizon": Color(0.92, 0.78, 0.68), "glow": Color(1.0, 0.64, 0.42), "fog": Color(0.78, 0.72, 0.70), "haze": 0.0024, "ambient": 0.8},
	{"name": "Midi", "el": 68.0, "az": 60.0, "energy": 3.0, "sun": Color(1.0, 0.95, 0.86), "zenith": Color(0.16, 0.38, 0.72), "horizon": Color(0.72, 0.82, 0.90), "glow": Color(1.0, 0.92, 0.78), "fog": Color(0.66, 0.75, 0.83), "haze": 0.0006, "ambient": 0.8},
]

@export var world: WorldEnvironment
var hour := 0
var _now: Dictionary = HOURS[0].duplicate()


func _ready() -> void:
	_apply()


func next_hour() -> String:
	hour = (hour + 1) % HOURS.size()
	var from := _now.duplicate()
	create_tween().tween_method(func(t: float) -> void:
		for k: String in from:
			if k != "name":
				_now[k] = lerp(from[k], HOURS[hour][k], t)
		_apply(), 0.0, 1.0, 2.5).set_trans(Tween.TRANS_SINE)
	return HOURS[hour].name


func _apply() -> void:
	rotation_degrees = Vector3(-_now.el, _now.az, 0)
	light_color = _now.sun
	light_energy = _now.energy
	var env := world.environment
	var sky: ShaderMaterial = env.sky.sky_material
	sky.set_shader_parameter("zenith", _now.zenith)
	sky.set_shader_parameter("horizon", _now.horizon)
	sky.set_shader_parameter("sun_glow", _now.glow)
	env.ambient_light_energy = _now.ambient
	env.fog_light_color = _now.fog
	env.fog_density = _now.haze
