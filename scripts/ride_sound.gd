class_name RideSound
extends Node3D
## Sound of the motorcycle: recordings of real engines at rising revs, throttle
## open and closed, mixed and tuned to the revs of the moment, plus tyres, wind,
## landings and falls.

const DIR := "res://assets/sounds/ride/"
## Same idle, then three takes each at rising revs.
const PULL: Array[String] = ["idle", "pull_0", "pull_1", "pull_2"]
const COAST: Array[String] = ["idle", "coast_0", "coast_1", "coast_2"]
## Firing rate in Hz, two crank turns each: 14.3 is 1700 rpm, 78 is 9400 rpm.
const IDLE := 14.3
const LIMIT := 78.0
const SHIFT_UP := 70.0
const SHIFT_DOWN := 38.0
## Speed at the limiter in each gear, in m/s.
const GEARS: Array[float] = [14.0, 21.5, 29.5, 38.0, 47.0]
const BUS := &"Engine"

var playing := false
var _revs := IDLE
var _gear := 0
var _cut := 0.0
## Seconds since the wheels left the ground, and engine note of the bike.
var _air := 0.0
var _tone := 1.0
var _load := 0.0
var _wet := false
var _pull: Array[AudioStreamPlayer3D] = []
var _coast: Array[AudioStreamPlayer3D] = []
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
	for k in PULL.size():
		_pull.append(_player(PULL[k], BUS))
		_coast.append(_player(COAST[k], BUS))
	_slide = _player("earth_slide")
	_roll = _player("earth_roll")
	_hits = {"landing": _player("thud"), "bike": _player("thud"), "body": _player("thud"), "splash": _player("splash")}
	_wind.stream = load("res://assets/sounds/wind.wav")
	_wind.pitch_scale = 1.5
	add_child(_wind)


func _player(id: String, bus := &"Master") -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = load(DIR + id + ".res")
	p.bus = bus
	p.unit_size = 5.0
	p.max_distance = 120.0
	p.attenuation_filter_cutoff_hz = 20500.0
	add_child(p)
	return p


func play() -> void:
	playing = true
	_revs = IDLE
	_gear = 0
	for p: Node in _pull + _coast + [_slide, _roll, _wind]:
		p.volume_db = -80.0
		p.play()


func stop() -> void:
	playing = false
	for p: Node in _pull + _coast + [_slide, _roll, _wind]:
		p.stop()


## strength: 0 to 1.
func hit(id: String, strength: float, pitch := 1.0) -> void:
	var p: AudioStreamPlayer3D = _hits[id]
	p.volume_db = linear_to_db(clampf(strength, 0.02, 1.0))
	p.pitch_scale = pitch * randf_range(0.92, 1.08)
	p.play()


func update(bike: Motorcycle, throttle: float, delta: float) -> void:
	if not playing:
		return
	var v := absf(bike.speed)
	_tone = bike.spec.tone
	_air = 0.0 if bike.grounded else _air + delta
	_turn(bike, v, throttle, delta)
	_load = lerpf(_load, throttle, minf(delta * 12.0, 1.0))
	# Off the throttle the exhaust is quieter and duller.
	_filter.cutoff_hz = lerpf(3200.0, 20000.0, _load)
	var level := lerpf(0.75, 1.0, _revs / LIMIT) * (0.3 if _cut > 0.0 else 1.0)
	_mix(_pull, level * 0.72 * sin(_load * PI * 0.5))
	_mix(_coast, level * 0.28 * cos(_load * PI * 0.5))
	var pace := clampf(v / float(bike.spec.top_path), 0.0, 1.0)
	# The ground is still heard over a short hop, instead of cutting in and out.
	var touching := 1.0 - smoothstep(0.12, 0.35, _air)
	var drag := clampf(bike.velocity.length() / 8.0, 0.0, 1.0) if bike.crashed else smoothstep(3.5, 12.0, absf(bike.sliding))
	# Only a real sideways slide is heard, under the engine: turning on the throttle
	# alone drifts at 3 m/s.
	_fade(_slide, (0.5 if bike.crashed else 0.20) * drag * touching, delta)
	_slide.pitch_scale = lerpf(1.05, 0.8, bike.softness)
	_fade(_roll, 0.08 * sqrt(pace) * touching, delta)
	_roll.pitch_scale = 0.9 + 0.3 * pace
	_wind.volume_db = linear_to_db(maxf(0.35 * pace * pace, 0.0001))
	var wet := bike.water_depth > 0.12
	if wet and not _wet and v > 2.5:
		hit("splash", v / 14.0)
	_wet = wet


## Shares the level between the two takes nearest to the revs, by musical interval.
func _mix(takes: Array[AudioStreamPlayer3D], level: float) -> void:
	var place := 0.0
	for k in takes.size() - 1:
		var low: float = takes[k].stream.get_meta("hz")
		var high: float = takes[k + 1].stream.get_meta("hz")
		place += clampf(log(_revs / low) / log(high / low), 0.0, 1.0)
	for k in takes.size():
		takes[k].pitch_scale = _revs * _tone / float(takes[k].stream.get_meta("hz"))
		takes[k].volume_db = linear_to_db(maxf(level * sin(maxf(1.0 - absf(place - k), 0.0) * PI * 0.5), 0.0001))


## Revs from the wheel through the gearbox, or free when the wheel is in the air.
func _turn(bike: Motorcycle, v: float, throttle: float, delta: float) -> void:
	_cut = maxf(_cut - delta, 0.0)
	var goal := IDLE
	if bike.crashed:
		_gear = 0
	elif bike.grounded:
		goal = LIMIT * v / (GEARS[_gear] * float(bike.spec.top_path) / 43.0)
		if _cut <= 0.0:
			if goal > SHIFT_UP and _gear < GEARS.size() - 1:
				_gear += 1
				_cut = 0.11
			elif goal < SHIFT_DOWN and _gear > 0:
				_gear -= 1
		# The clutch slips when pulling away, and a spinning wheel revs up.
		goal = maxf(goal, IDLE + 27.0 * throttle) + 26.0 * bike.slip * throttle
	else:
		# Over a bump the engine keeps its revs; only a real jump lets it climb or drop.
		goal = lerpf(_revs, lerpf(maxf(_revs - 10.0, 24.0), minf(_revs + 12.0, LIMIT - 4.0), throttle), smoothstep(0.15, 0.6, _air))
	goal = clampf(goal, IDLE, LIMIT)
	if goal >= LIMIT - 1.0:
		# Bouncing on the limiter.
		goal -= 4.0 * float(Time.get_ticks_msec() % 110 < 45)
	_revs = lerpf(_revs, goal, 1.0 - exp(-delta * (9.0 if goal > _revs else 6.0)))


func _fade(p: AudioStreamPlayer3D, level: float, delta: float) -> void:
	p.volume_db = linear_to_db(lerpf(db_to_linear(p.volume_db), maxf(level, 0.0001), minf(delta * 7.0, 1.0)))
