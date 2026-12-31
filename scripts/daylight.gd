class_name Daylight
extends DirectionalLight3D
## Continuous day and night cycle. A single directional light plays the sun, then
## the moon; it changes role while its energy is zero.

## Real minutes for a full day.
@export var day_minutes := 24.0
@export var hour := 16.8
@export var world: WorldEnvironment

## Hours the T key jumps to.
const STOPS := [[6.9, "Aube"], [12.0, "Midi"], [16.8, "Fin d'après-midi"], [18.3, "Coucher du soleil"], [21.5, "Nuit"]]
## Keyframes: elevation and azimuth of the light (degrees), energy, colours, haze.
const KEYS := [
	{"h": 0.0, "el": 52.0, "az": 30.0, "energy": 0.85, "sun": Color(0.62, 0.74, 1.0), "zenith": Color(0.085, 0.125, 0.25), "horizon": Color(0.19, 0.25, 0.37), "glow": Color(0.10, 0.13, 0.20), "fog": Color(0.13, 0.18, 0.28), "haze": 0.0011, "ambient": 1.5, "night": 1.0},
	{"h": 4.7, "el": 24.0, "az": 100.0, "energy": 0.7, "sun": Color(0.62, 0.74, 1.0), "zenith": Color(0.09, 0.135, 0.26), "horizon": Color(0.21, 0.27, 0.38), "glow": Color(0.10, 0.13, 0.20), "fog": Color(0.15, 0.20, 0.30), "haze": 0.0018, "ambient": 1.5, "night": 1.0},
	{"h": 5.6, "el": 14.0, "az": 112.0, "energy": 0.0, "sun": Color(0.62, 0.74, 1.0), "zenith": Color(0.10, 0.16, 0.30), "horizon": Color(0.50, 0.38, 0.38), "glow": Color(0.3, 0.2, 0.18), "fog": Color(0.30, 0.28, 0.32), "haze": 0.0025, "ambient": 1.1, "night": 0.35},
	{"h": 5.61, "el": 1.0, "az": -70.0, "energy": 0.0, "sun": Color(1.0, 0.55, 0.35), "zenith": Color(0.10, 0.16, 0.30), "horizon": Color(0.50, 0.38, 0.38), "glow": Color(0.6, 0.3, 0.2), "fog": Color(0.30, 0.28, 0.32), "haze": 0.0025, "ambient": 1.1, "night": 0.35},
	{"h": 6.9, "el": 11.0, "az": -60.0, "energy": 1.8, "sun": Color(1.0, 0.70, 0.48), "zenith": Color(0.34, 0.46, 0.66), "horizon": Color(0.92, 0.78, 0.68), "glow": Color(1.0, 0.64, 0.42), "fog": Color(0.78, 0.72, 0.70), "haze": 0.0022, "ambient": 0.8, "night": 0.0},
	{"h": 9.0, "el": 40.0, "az": -20.0, "energy": 2.5, "sun": Color(1.0, 0.90, 0.75), "zenith": Color(0.20, 0.42, 0.72), "horizon": Color(0.76, 0.84, 0.90), "glow": Color(1.0, 0.88, 0.7), "fog": Color(0.62, 0.71, 0.80), "haze": 0.0009, "ambient": 0.8, "night": 0.0},
	{"h": 12.0, "el": 68.0, "az": 60.0, "energy": 2.7, "sun": Color(1.0, 0.95, 0.86), "zenith": Color(0.16, 0.38, 0.72), "horizon": Color(0.72, 0.82, 0.90), "glow": Color(1.0, 0.92, 0.78), "fog": Color(0.60, 0.70, 0.80), "haze": 0.0006, "ambient": 0.8, "night": 0.0},
	{"h": 16.8, "el": 24.0, "az": 118.0, "energy": 2.1, "sun": Color(1.0, 0.85, 0.65), "zenith": Color(0.28, 0.48, 0.70), "horizon": Color(0.80, 0.86, 0.86), "glow": Color(1.0, 0.80, 0.52), "fog": Color(0.55, 0.66, 0.76), "haze": 0.00075, "ambient": 0.75, "night": 0.0},
	{"h": 18.3, "el": 6.0, "az": 172.0, "energy": 1.8, "sun": Color(1.0, 0.56, 0.30), "zenith": Color(0.24, 0.32, 0.52), "horizon": Color(0.95, 0.62, 0.38), "glow": Color(1.0, 0.45, 0.16), "fog": Color(0.74, 0.50, 0.38), "haze": 0.0014, "ambient": 0.75, "night": 0.0},
	{"h": 19.1, "el": 0.5, "az": 180.0, "energy": 0.0, "sun": Color(1.0, 0.40, 0.20), "zenith": Color(0.09, 0.12, 0.26), "horizon": Color(0.46, 0.27, 0.27), "glow": Color(0.6, 0.22, 0.12), "fog": Color(0.26, 0.20, 0.25), "haze": 0.0014, "ambient": 1.1, "night": 0.4},
	{"h": 19.11, "el": 12.0, "az": -50.0, "energy": 0.0, "sun": Color(0.62, 0.74, 1.0), "zenith": Color(0.09, 0.12, 0.26), "horizon": Color(0.46, 0.27, 0.27), "glow": Color(0.2, 0.15, 0.18), "fog": Color(0.26, 0.20, 0.25), "haze": 0.0014, "ambient": 1.1, "night": 0.4},
	{"h": 20.4, "el": 24.0, "az": -30.0, "energy": 0.8, "sun": Color(0.62, 0.74, 1.0), "zenith": Color(0.085, 0.125, 0.25), "horizon": Color(0.20, 0.25, 0.37), "glow": Color(0.10, 0.13, 0.20), "fog": Color(0.14, 0.18, 0.28), "haze": 0.0011, "ambient": 1.5, "night": 1.0},
]

## Set for each map: where the sun runs, in degrees, and share of the haze.
var turn := 0.0
var haze := 1.0
## The sky is re-lit at this interval (s): its reflection map is costly to update.
const SKY_STEP := 0.4

var night := 0.0
var sky_colour := Color.WHITE
var _sky_wait := 0.0
var _skip: Tween


func _ready() -> void:
	apply()


func _process(delta: float) -> void:
	hour = fposmod(hour + delta * 24.0 / (day_minutes * 60.0), 24.0)
	_sky_wait -= delta
	apply(_sky_wait <= 0.0)


## Fast-forwards to the next stop and returns its name.
func next_hour() -> String:
	if _skip and _skip.is_running():
		_skip.custom_step(10.0)
	var stop: Array = STOPS[0]
	for s: Array in STOPS:
		if s[0] > hour + 0.05:
			stop = s
			break
	var goal: float = stop[0] if stop[0] > hour else stop[0] + 24.0
	_skip = create_tween()
	_skip.tween_property(self, "hour", goal, 3.0).set_trans(Tween.TRANS_SINE)
	return stop[1]


func apply(with_sky := true) -> void:
	var h := fposmod(hour, 24.0)
	var i := KEYS.size() - 1
	while KEYS[i].h > h:
		i -= 1
	var a: Dictionary = KEYS[i]
	var b: Dictionary = KEYS[(i + 1) % KEYS.size()]
	var end: float = b.h if b.h > a.h else b.h + 24.0
	var t: float = (h - a.h) / (end - a.h)
	rotation_degrees = Vector3(-lerpf(a.el, b.el, t), lerpf(a.az, b.az, t) + turn, 0)
	light_color = (a.sun as Color).lerp(b.sun, t)
	light_energy = lerpf(a.energy, b.energy, t)
	night = lerpf(a.night, b.night, t)
	if not with_sky:
		return
	_sky_wait = SKY_STEP
	var env := world.environment
	var sky: ShaderMaterial = env.sky.sky_material
	sky_colour = (a.horizon as Color).lerp(b.horizon, t)
	sky.set_shader_parameter("zenith", (a.zenith as Color).lerp(b.zenith, t))
	sky.set_shader_parameter("horizon", sky_colour)
	sky.set_shader_parameter("ground", Color(0.42, 0.31, 0.20) * sky_colour)
	sky.set_shader_parameter("sun_glow", (a.glow as Color).lerp(b.glow, t))
	sky.set_shader_parameter("night", night)
	env.ambient_light_energy = lerpf(a.ambient, b.ambient, t)
	env.fog_light_color = (a.fog as Color).lerp(b.fog, t)
	# Contrast crushes dark scenes, and colours fade in moonlight.
	env.adjustment_contrast = lerpf(1.12, 1.0, night)
	env.adjustment_saturation = lerpf(0.95, 0.72, night)
	env.fog_density = lerpf(a.haze, b.haze, t) * haze
