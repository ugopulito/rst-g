class_name RideSound
extends Node3D
## Sound of the motorcycle: four recordings of a real engine at rising revs, mixed
## and tuned to the revs of the moment, plus tyres, wind, landings and falls.

const DIR := "res://assets/sounds/ride/"
const TAKES := 4
## Firing rate in Hz, two crank turns each: 14.3 is 1700 rpm, 78 is 9400 rpm.
const IDLE := 14.3
const LIMIT := 78.0
const SHIFT_UP := 70.0
const SHIFT_DOWN := 33.0
## Speed at the limiter in each gear, in m/s.
const GEARS: Array[float] = [10.0, 17.0, 25.0, 34.0, 47.0]
const BUS := &"Engine"

var playing := false
var _revs := IDLE
var _gear := 0
var _cut := 0.0
var _load := 0.0
var _wet := false
var _engine: Array[AudioStreamPlayer3D] = []
var _hz: Array[float] = []
var _slide: AudioStreamPlayer3D
var _roll: AudioStreamPlayer3D
var _hits := {}
var _wind := AudioStreamPlayer.new()
var _filter := AudioEffectLowPassFilter.new()


func _ready() -> void:
	if AudioServer.get_bus_index(BUS) < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, BUS)
		AudioServer.add_bus_effect(AudioServer.bus_count - 1, _filter)
	else:
		_filter = AudioServer.get_bus_effect(AudioServer.get_bus_index(BUS), 0)
	for k in TAKES:
		var p := _player("engine_%d" % k)
		p.bus = BUS
		_engine.append(p)
		_hz.append(p.stream.get_meta("hz"))
	_slide = _player("slide")
	_roll = _player("roll")
	for id: String in ["thud", "crash", "splash"]:
		_hits[id] = _player(id)
	_wind.stream = load("res://assets/sounds/wind.wav")
	_wind.pitch_scale = 1.5
	add_child(_wind)


func _player(id: String) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = load(DIR + id + ".res")
	p.unit_size = 5.0
	p.max_distance = 120.0
	p.attenuation_filter_cutoff_hz = 20500.0
	add_child(p)
	return p


func play() -> void:
	playing = true
	_revs = IDLE
	_gear = 0
	for p: Node in _engine + [_slide, _roll, _wind]:
		p.volume_db = -80.0
		p.play()


func stop() -> void:
	playing = false
	for p: Node in _engine + [_slide, _roll, _wind]:
		p.stop()


## strength: 0 to 1.
func hit(id: String, strength: float) -> void:
	var p: AudioStreamPlayer3D = _hits[id]
	p.volume_db = linear_to_db(clampf(strength, 0.02, 1.0))
	p.pitch_scale = randf_range(0.88, 1.1)
	p.play()


func update(bike: Motorcycle, throttle: float, delta: float) -> void:
	if not playing:
		return
	var v := absf(bike.speed)
	_turn(bike, v, throttle, delta)
	_load = lerpf(_load, throttle, minf(delta * 12.0, 1.0))
	# Off the throttle the exhaust is quieter and duller.
	_filter.cutoff_hz = lerpf(2600.0, 16000.0, _load)
	var level := lerpf(0.30, 0.75, _load) * lerpf(0.75, 1.0, _revs / LIMIT) * (0.35 if _cut > 0.0 else 1.0)
	# Place of the revs between two neighbouring takes, by musical interval.
	var place := 0.0
	for k in TAKES - 1:
		place += clampf(log(_revs / _hz[k]) / log(_hz[k + 1] / _hz[k]), 0.0, 1.0)
	for k in TAKES:
		var near := maxf(1.0 - absf(place - k), 0.0)
		_engine[k].pitch_scale = _revs / _hz[k]
		_engine[k].volume_db = linear_to_db(maxf(level * sin(near * PI * 0.5), 0.0001))
	var pace := clampf(v / Motorcycle.TOP_PATH, 0.0, 1.0)
	var touching := float(bike.grounded)
	var drag := clampf(bike.velocity.length() / 8.0, 0.0, 1.0) if bike.crashed else bike.slip * clampf(v / 8.0 + 0.4, 0.0, 1.0)
	_fade(_slide, 1.5 * drag * touching, delta)
	_slide.pitch_scale = lerpf(1.1, 0.75, bike.softness)
	_fade(_roll, 1.3 * sqrt(pace) * touching, delta)
	_roll.pitch_scale = 0.85 + 0.5 * pace
	_wind.volume_db = linear_to_db(maxf(0.8 * pace * pace, 0.0001))
	var wet := bike.water_depth > 0.12
	if wet and not _wet and v > 2.5:
		hit("splash", v / 14.0)
	_wet = wet


## Revs from the wheel through the gearbox, or free when the wheel is in the air.
func _turn(bike: Motorcycle, v: float, throttle: float, delta: float) -> void:
	_cut = maxf(_cut - delta, 0.0)
	var goal := IDLE
	if bike.crashed:
		_gear = 0
	elif bike.grounded:
		goal = LIMIT * v / GEARS[_gear]
		if _cut <= 0.0:
			if goal > SHIFT_UP and _gear < GEARS.size() - 1:
				_gear += 1
				_cut = 0.11
			elif goal < SHIFT_DOWN and _gear > 0:
				_gear -= 1
		# The clutch slips when pulling away, and a spinning wheel revs up.
		goal = maxf(goal, IDLE + 24.0 * throttle) + 26.0 * bike.slip * throttle
	else:
		goal = lerpf(24.0, LIMIT, throttle)
	goal = clampf(goal, IDLE, LIMIT)
	if goal >= LIMIT - 1.0:
		# Bouncing on the limiter.
		goal -= 4.0 * float(Time.get_ticks_msec() % 110 < 45)
	_revs = lerpf(_revs, goal, 1.0 - exp(-delta * (14.0 if goal > _revs else 8.0)))


func _fade(p: AudioStreamPlayer3D, level: float, delta: float) -> void:
	p.volume_db = linear_to_db(lerpf(db_to_linear(p.volume_db), maxf(level, 0.0001), minf(delta * 14.0, 1.0)))
