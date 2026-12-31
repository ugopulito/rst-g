class_name Motorcycle
extends CharacterBody3D
## Arcade off-road motorcycle. The velocity is free from the heading, so the bike
## slides on loose ground and flies off crests. The ground is read from the height
## map and the ruts; the physics engine only handles trees and rocks.

## A figure landed cleanly, for the HUD.
signal told(text: String)
## Wheels back on the ground, with the vertical speed taken (m/s).
signal landed(force: float)
signal fell

const BRAKE := 15.0
const REVERSE := 2.5
const GRAVITY := 14.0
const REACH := 3.2
## Suspension of the sprung mass: stiffness, damping, travel in metres.
const SPRING := 130.0
const DAMPING := 13.0
const TRAVEL := 0.22
## Gap under the tyres before the bike counts as flying, and fastest take-off.
const DROOP := 0.22
const MAX_RISE := 10.0
## Wheelie: lift in rad/s2 per m/s2 of thrust.
const THRUST_LIFT := 1.55
## Angle the rider holds with the weight fully back, with and without throttle (radians).
const BALANCE := 0.80
const HOP := 0.42
## Held for long, the balance drifts back (rad/s) until the bike loops over.
const CREEP := 0.07
const LOOP_OUT := 1.22
## Stoppie: angle held on the front brake with the weight fully forward, how fast it
## grows when held (rad/s), and the angle that sends the rider over the bar.
const NOSE_STAND := 0.60
const NOSE_CREEP := 0.60
const NOSE_OVER := 1.10
## Falls: speed lost against an obstacle and landing speed (m/s), then landing
## angles off the ground, nose down, nose up and sideways (radians).
const CRASH_HIT := 8.5
const CRASH_IMPACT := 21.7
const CRASH_NOSE := 1.05
const CRASH_TAIL := 1.15
const CRASH_ROLL := 0.95
## Landing further sideways than this (whip, in radians) ends on the ground.
const CRASH_WHIP := 0.50
## Whip: turning speed asked by the bar (rad/s), how fast it is reached, widest angle.
const WHIP_RATE := 3.0
const WHIP_RESPONSE := 7.0
const WHIP_MAX := 1.5
## Share of the whip seen as heading and as roll.
const WHIP_YAW := 0.75
const WHIP_ROLL := 0.85
const FLIP_RATE := 7.0
## Middle of the bike, which it turns around in the air.
const MIDDLE := Vector3(0, 0.55, 0)
## Steering head axis, tilted back like the fork.
const HEAD_AXIS := Vector3(0, 0.891, 0.454)
const SWING_ARM := 0.67
## Half width of the tyres on the ground, in metres.
const TYRE := 0.055
## How far the bike settles, in metres: sunk into the earth, then tyres squashed.
const SINK := 0.010
const SQUASH := 0.022
## Lean on the foot put down at a stop, in radians.
const PROP := 0.17

## Distances of the axles from the origin along the bike, in metres.
@export var front_axle := 0.78
@export var rear_axle := 0.70
@export var wheel_radius := 0.343
## Rider's eyes, relative to the model.
@export var eye := Vector3(0, 1.62, 0.06)

## Character of the bike in use, from Bikes.LIST. Thrust in m/s2 is capped by grip at
## low speed, then by the engine power.
var spec: Dictionary = Bikes.LIST[0]
## Held still in the garage, with the rider shown in the saddle.
var shown := false
var rider: Player
var tracks: GroundDeform
var _contacts: Array[Vector2] = [Vector2.INF, Vector2.INF]
var speed := 0.0
var steer := 0.0
var lean := 0.0
var grounded := true
## Vertical speed of the last touchdown, read and cleared by the effects.
var impact := 0.0
## Rear wheel slipping over the ground, 0 to 1.
var slip := 0.0
var chase := true
var softness := 0.0
## Sideways speed of the slide, in m/s.
var sliding: float:
	get: return _drift
var _data: WorldData
var _pitch := 0.0
var _pitch_rate := 0.0
## Angle of the bike above the ground, turning around the rear axle.
var wheelie := 0.0
var _wheelie_rate := 0.0
## Angle of the bike on its front wheel, in radians.
var stoppie := 0.0
var _stoppie_rate := 0.0
var _nosed := 0.0
var _thrust := 0.0
var _held := 0.0
## Sideways throw of the bike in the air, and the turns made since take-off.
var _whip := 0.0
var _best_whip := 0.0
var _whip_rate := 0.0
var _air_time := 0.0
## Where the middle was at take-off, from the origin of the bike.
var _aloft := MIDDLE
var _tumbling := 0.0
## What the camera has yet to catch up after a landing.
var _view_lag := Vector3.ZERO
## A flip was started in this flight: nothing levels the bike any more.
var _flipped := false
var _spun := 0.0
var crashed := false
## Seconds since the fall.
var down := 0.0
var _fall_side := 1.0
var _yaw_spin := 0.0
var _clear := Vector3.ZERO
var _drift := 0.0
var _slope := 0.0
var _throttle := 0.0
## Vertical speed the bike would keep if the ground vanished.
var _rise := 0.0
var _sag := Vector2.ZERO
var _sag_speed := Vector2.ZERO
var _accel := 0.0
var _shake := 0.0
var _last_sag := 0.0
## Read by the rider's animation: pitch, vertical speed, acceleration, jolts.
var pitch: float:
	get: return _pitch + wheelie - stoppie
var rise: float:
	get: return _rise
var push: float:
	get: return _accel
var shock := 0.0
## Dirt on the bike and its rider, 0 clean to 1 covered, and how fresh it is.
var mud := 0.12
var wet := 0.0
var _boom := 4.0
var _pivot := Vector3.ZERO
## Set by main.gd every frame.
var grip_path := 0.0
var water_depth := 0.0
var night := 0.0
var _idle_look := 0.0
var _last_yaw := 0.0
var _fork_angle := 0.0
var _tyres: Array[ShaderMaterial] = []

@onready var model: Node3D = $Model
@onready var engine: RideSound = $Engine
@onready var lamp: SpotLight3D = $Model/Fork/Lamp
@onready var fork: Node3D = $Model/Fork
@onready var slider: Node3D = $Model/Fork/Slider
@onready var swing: Node3D = $Model/Swing
@onready var wheel_front: Node3D = $Model/Fork/Slider/WheelFront
@onready var wheel_rear: Node3D = $Model/Swing/WheelRear
@onready var figure: Rider = $Model/Rider
@onready var _slider_rest := slider.position
@onready var _grips: Array[Node3D] = [$Model/Fork/GripL, $Model/Fork/GripR]
@onready var _pegs: Array[Node3D] = [$Model/Body/PegL, $Model/Body/PegR]
@onready var dust: CPUParticles3D = $Dust
@onready var roost: CPUParticles3D = $Roost


## Shows every effect once, to compile its shader.
func warm_up() -> void:
	dust.emitting = true
	roost.emitting = true
	lamp.visible = true


func near(p: Vector3) -> bool:
	return global_position.distance_to(p) < REACH


func mount(p: Player) -> void:
	rider = p
	p.board(true)
	p.rotation.y = rotation.y
	p.camera.rotation.x = -0.12
	_last_yaw = rotation.y
	figure.visible = true
	engine.play()


func dismount() -> void:
	var p := rider
	rider = null
	speed = 0.0
	figure.visible = false
	engine.stop()
	# Step off on the left, or on the right when something is in the way.
	var side := -global_basis.x
	if test_move(global_transform, side * 1.1):
		side = -side
	p.global_position = global_position + side * 1.1 + Vector3.UP * 0.15
	p.board(false)


func _ready() -> void:
	Gear.dress(figure, 1.5)
	figure.visible = false
	equip(0)
	landed.connect(_on_landed)
	fell.connect(_on_fell)


## Turns the motorcycle into another one of the list. Its paint has to be redone.
func equip(i: int) -> void:
	spec = Bikes.LIST[i]
	model.remove_child(figure)
	Bikes.fit(model, i)
	Gear.dress(model, 1.1)
	front_axle = -(fork.position + slider.position).z
	rear_axle = (swing.position + wheel_rear.position).z
	_slider_rest = slider.position
	figure.position = spec.get("seat", Vector3.ZERO)
	_tyres = [_tyre(wheel_front), _tyre(wheel_rear)]
	model.add_child(figure)


## Stops the bike dead for as long as the garage is open.
func hold() -> void:
	set_physics_process(false)
	velocity = Vector3.ZERO
	speed = 0.0
	steer = 0.0
	slip = 0.0
	_throttle = 0.0
	_drift = 0.0


func setup(data: WorldData, deform: GroundDeform) -> void:
	_data = data
	tracks = deform
	global_position.y = _height(global_position.x, global_position.z)


func _height(x: float, z: float) -> float:
	return _data.height_at(x, z) + tracks.offset_at(x, z)


func _physics_process(delta: float) -> void:
	if _data == null:
		return
	if crashed:
		_tumble(delta)
		return
	var gas := 0.0
	var turn := 0.0
	var hand_brake := false
	if rider:
		gas = Input.get_axis("bike_brake", "bike_gas")
		turn = Input.get_axis("bike_right", "bike_left")
		hand_brake = Input.is_action_pressed("bike_hand_brake")
	# Weight of the rider: 1 all the way back, -1 over the front.
	var weight := Input.get_axis("bike_forward", "bike_back") if rider else 0.0
	# A key is all or nothing: the throttle opens in a third of a second.
	_throttle = move_toward(_throttle, maxf(gas, 0.0), delta * (3.2 if gas > 0.0 else 12.0))
	_thrust = 0.0
	steer = lerpf(steer, turn, minf(delta * 5.5, 1.0))
	softness = tracks.softness(global_position.x, global_position.z)

	var forward := -global_basis.z
	var side := global_basis.x
	var flat := Vector3(velocity.x, 0, velocity.z)
	speed = flat.dot(forward)
	var drift := flat.dot(side)
	var before := speed
	var rate := 0.0
	if grounded:
		var top := lerpf(spec.top_grass, spec.top_path, grip_path) * lerpf(1.0, 0.62, softness) * lerpf(1.0, 0.2, smoothstep(0.1, 0.9, water_depth))
		var hold := lerpf(1.0, 0.45, softness)
		if gas > 0.0:
			if speed >= 0.0:
				_thrust = _throttle * minf(spec.thrust, spec.power / maxf(speed, 1.0)) * lerpf(1.0, 0.65, softness) * (1.0 - pow(clampf(speed / top, 0.0, 1.0), 3.0))
				speed += _thrust * delta
			else:
				speed += BRAKE * delta
		elif gas < 0.0:
			speed = move_toward(speed, 0.0, BRAKE * hold * -gas * delta) if speed > 0.05 else maxf(speed - REVERSE * delta, -REVERSE)
		speed = move_toward(speed, 0.0, (0.8 + 1.4 * softness if rider else 6.0) * delta)
		if speed > top:
			speed = move_toward(speed, top, 7.0 * delta)
		if hand_brake:
			speed = move_toward(speed, 0.0, BRAKE * 0.8 * hold * delta)
		if absf(speed) > 0.5:
			speed -= 9.8 * sin(_pitch) * 0.7 * delta
		# Loose ground, a locked wheel or full throttle in a turn let the rear go.
		var grip: float = spec.grip * lerpf(7.0, 2.6, softness) * (0.20 if hand_brake else 1.0) * (1.0 - 0.45 * absf(steer) * _throttle)
		# Once sideways, throttle keeps the slide alive.
		grip *= lerpf(1.0, 0.55, smoothstep(1.5, 5.0, absf(drift)) * _throttle)
		drift *= exp(-grip * delta)
		# The slide counts as travel, so a locked wheel can swing the bike right round.
		var travel := speed if absf(speed) > absf(drift) and not (hand_brake and speed < 0.0) else maxf(absf(drift), absf(speed))
		rate = spec.agility * steer * clampf(travel / 3.0, -1.0, 1.0) * minf(2.2, 17.0 / maxf(absf(travel), 1.0)) * (1.75 if hand_brake else 1.0)
		if hand_brake and gas > 0.0 and absf(speed) < 4.0:
			# Doughnut: the rear wheel spins around the planted front.
			rate = steer * 3.4
			_thrust = 0.0
			speed = move_toward(speed, 0.0, 14.0 * delta)
			slip = 1.0
		# The front wheel steers less and less as it leaves the ground.
		rate *= lerpf(1.0, 0.45, smoothstep(0.05, 0.5, wheelie + stoppie))
		var spin := maxf(gas, 0.0) * (1.0 - clampf(speed / 9.0, 0.0, 1.0)) * lerpf(0.5, 1.0, softness)
		slip = lerpf(slip, clampf(maxf(spin, absf(drift) / 5.0) + 0.35 * softness * maxf(gas, 0.0) + (0.5 if hand_brake and speed > 2.0 else 0.0), 0.0, 1.0), minf(delta * 8.0, 1.0))
	else:
		slip = move_toward(slip, 0.0, delta * 3.0)
	_accel = lerpf(_accel, (speed - before) / delta, minf(delta * 10.0, 1.0))
	_drift = drift
	flat = forward * speed + side * drift
	rotation.y += rate * delta
	velocity = Vector3(flat.x, velocity.y, flat.z)
	_ride_ground(gas, weight, delta)
	if not crashed:
		_lift_front(gas, weight, hand_brake, delta)
	if not crashed:
		_lift_rear(gas, weight, delta)
	if crashed:
		return
	var entry := Vector3(velocity.x, 0, velocity.z)
	move_and_slide()
	# A trunk or a rock takes the speed that did not turn into movement.
	if get_slide_collision_count() > 0:
		var real := get_real_velocity()
		velocity.x = clampf(real.x, -absf(velocity.x), absf(velocity.x))
		velocity.z = clampf(real.z, -absf(velocity.z), absf(velocity.z))
		if rider and entry.length() - Vector2(velocity.x, velocity.z).length() > CRASH_HIT:
			_clear = get_slide_collision(0).get_normal().slide(Vector3.UP).normalized() * 1.3
			crash(entry * 0.62 + Vector3.UP * 2.6, 5.0)
			return
	position.x = clampf(position.x, -Player.LIMIT, Player.LIMIT)
	position.z = clampf(position.z, -Player.LIMIT, Player.LIMIT)
	if grounded:
		lean = lerpf(lean, clampf(rate * speed / 9.8 + drift * 0.05, -0.75, 0.75), minf(delta * 4.2, 1.0))
	else:
		# Only with the whip button: turning alone never lays the bike down. Nothing
		# brings it back by itself either, only the button and the opposite bar.
		var bar := steer if rider and Input.is_action_pressed("bike_whip") else 0.0
		# A hop over a bump is too short to throw the bike sideways.
		_air_time += delta
		_whip_rate = lerpf(_whip_rate, bar * WHIP_RATE * spec.agility * smoothstep(0.08, 0.35, _air_time), minf(delta * WHIP_RESPONSE, 1.0))
		_whip = clampf(_whip + _whip_rate * delta, -WHIP_MAX, WHIP_MAX)
		_best_whip = maxf(_best_whip, absf(_whip))
	_suspension(delta)


## Vertical motion: the wheels follow the ground until it falls away faster than
## gravity pulls, then the bike flies.
func _ride_ground(gas: float, weight: float, delta: float) -> void:
	var f := -global_basis.z
	var next := global_position + velocity * delta
	var hf := _height(next.x + f.x * front_axle, next.z + f.z * front_axle)
	var hr := _height(next.x - f.x * rear_axle, next.z - f.z * rear_axle)
	var ground := maxf((hf + hr) * 0.5, _height(next.x, next.z) - 0.15)
	var slope := atan2(hf - hr, front_axle + rear_axle)
	var climb := (ground - global_position.y) / delta
	var gap := global_position.y + (_rise - GRAVITY * delta) * delta - ground
	if gap <= 0.0:
		if not grounded:
			impact = maxf(sin(slope) * speed - cos(slope) * _rise, 0.0)
			if _touch_down(slope):
				return
			landed.emit(impact)
			_sag_speed -= Vector2.ONE * minf(impact * 0.65, 5.0)
			# Rear wheel first: the front still has to come down.
			wheelie = clampf(_pitch - slope, 0.0, 1.0)
			_wheelie_rate = 0.0
			_pitch -= wheelie
			_shake = clampf(impact / 9.0, 0.0, 1.0)
		grounded = true
		# Smoothed, so that a pebble does not launch the bike but a ramp does.
		_rise = clampf(lerpf(_rise, climb, 1.0 - exp(-22.0 * delta)), -20.0, MAX_RISE)
		velocity.y = climb
		# A wall of earth cannot be climbed at full speed.
		var steep := climb / maxf(absf(speed), 1.0)
		if steep > 1.1:
			velocity.x *= 0.9
			velocity.z *= 0.9
	else:
		# Within the droop of the suspension the tyres still touch.
		if gap > DROOP and grounded:
			grounded = false
			_aloft = model.transform * MIDDLE
			_spun = 0.0
			_pitch += wheelie - stoppie
			_pitch_rate += _wheelie_rate - _stoppie_rate
			wheelie = 0.0
			_wheelie_rate = 0.0
			stoppie = 0.0
			_stoppie_rate = 0.0
		_rise -= GRAVITY * delta
		velocity.y = _rise
	if grounded:
		_pitch_rate = lerpf(_pitch_rate, clampf((slope - _pitch) * 16.0, -5.0, 5.0), minf(delta * 30.0, 1.0))
	else:
		# In the air: throttle lifts the nose, brake drops it, and it follows the arc.
		# The flip key turns the bike over: backwards, or forwards with the brake.
		var arc := atan2(velocity.y, maxf(absf(speed), 4.0)) * 0.55
		if rider and Input.is_action_pressed("bike_flip"):
			_flipped = true
			_pitch_rate = lerpf(_pitch_rate, -FLIP_RATE if gas < 0.0 else FLIP_RATE, minf(delta * 9.0, 1.0))
		else:
			# Straight jumps only: a whip or a flip has to be saved by the rider.
			var follow := 0.0 if _flipped else 1.0 - smoothstep(0.2, 0.6, absf(_whip))
			follow *= 1.0 - 0.5 * absf(weight)
			_pitch_rate = lerpf(_pitch_rate, wrapf(arc - _pitch, -PI, PI) * 2.4 * follow + gas * 0.55 + weight * 1.1, minf(delta * 4.5, 1.0))
		_spun += _pitch_rate * delta
	_pitch = _pitch + _pitch_rate * delta
	if grounded:
		_pitch = clampf(_pitch, -1.1, 1.1)


## Judges the landing. Returns true when it ends in a fall.
func _touch_down(slope: float) -> bool:
	_pitch = wrapf(_pitch, -PI, PI)
	var off := _pitch - slope
	_slope = slope
	var spun := _spun
	var whip := _best_whip
	if rider and (impact > CRASH_IMPACT or off < -CRASH_NOSE or off > CRASH_TAIL or absf(_whip) > CRASH_WHIP or absf(lean + _whip * WHIP_ROLL) > CRASH_ROLL):
		crash(velocity * 0.8 + Vector3.UP * minf(impact * 0.25, 3.0), signf(-off) * 4.0)
		return true
	var middle := to_global(_aloft)
	# The bike lands exactly as it was flying: heading and roll keep the whip, so it slides.
	rotation.y += _whip * WHIP_YAW
	_last_yaw += _whip * WHIP_YAW
	lean += _whip * WHIP_ROLL
	# On the ground it turns around its tyres again: move those, not the bike.
	var step := middle - to_global(Basis.from_euler(Vector3(_pitch, 0, lean)) * MIDDLE)
	step.y = 0.0
	global_position += step
	_view_lag -= step
	_end_flight()
	if rider and absf(spun) > 5.0:
		told.emit("Salto arrière !" if spun > 0.0 else "Salto avant !")
	elif rider and whip > 0.6:
		told.emit("Whip !")
	return false


func _end_flight() -> void:
	_whip = 0.0
	_whip_rate = 0.0
	_air_time = 0.0
	_aloft = MIDDLE
	_best_whip = 0.0
	_flipped = false


## Throws the rider off. spin: tumbling speed forwards, in rad/s.
func crash(thrown: Vector3, spin: float) -> void:
	crashed = true
	down = 0.0
	_fall_side = signf(lean + _whip * 0.5 + 0.001)
	_yaw_spin = randf_range(1.5, 3.5) * _fall_side
	_thrust = 0.0
	_throttle = 0.0
	slip = 0.0
	_held = 0.0
	_shake = 1.0
	_rise = velocity.y
	figure.fall_off(thrown, global_basis.x * -spin)
	fell.emit()


func _on_landed(force: float) -> void:
	if force > 1.5 and rider:
		engine.hit("landing", force / 13.0, 0.85)
		Pad.rumble(0.0, force / 13.0, 0.12 + force * 0.012)


func _on_fell() -> void:
	engine.hit("bike", 1.0, 0.55)
	get_tree().create_timer(0.3).timeout.connect(engine.hit.bind("body", 0.7, 0.9))
	Pad.rumble(0.6, 1.0, 0.45)


## The riderless bike lies down and slides to a stop.
func _tumble(delta: float) -> void:
	down += delta
	var p := global_position
	var ground := _height(p.x, p.z)
	_rise -= GRAVITY * delta
	grounded = p.y + _rise * delta <= ground
	var slide := Vector3(velocity.x, 0, velocity.z)
	if grounded:
		_rise = maxf((ground - p.y) / delta, 0.0) if ground - p.y < 0.3 else 3.0
		slide = slide.move_toward(Vector3.ZERO, lerpf(8.0, 5.5, softness) * delta)
		var f := -global_basis.z
		var slope := atan2(_height(p.x + f.x * front_axle, p.z + f.z * front_axle) - _height(p.x - f.x * rear_axle, p.z - f.z * rear_axle), front_axle + rear_axle)
		_pitch = lerp_angle(_pitch, slope, minf(delta * 7.0, 1.0))
		if slide.length() > 1.0:
			var q := Vector2(p.x, p.z)
			tracks.roll(q, q + Vector2(slide.x, slide.z) * delta * 1.5, 0.22, 0.3)
	else:
		_pitch += _pitch_rate * delta
	velocity = slide + Vector3.UP * _rise
	speed = 0.0
	rotation.y += _yaw_spin * delta * minf(slide.length() / 5.0, 1.0)
	move_and_slide()
	wheelie = lerpf(wheelie, 0.0, minf(delta * 2.5, 1.0))
	stoppie = lerpf(stoppie, 0.0, minf(delta * 2.5, 1.0))
	_whip = lerpf(_whip, 0.0, minf(delta * 5.0, 1.0))
	lean = lerpf(lean, _fall_side * 1.40, minf(delta * 5.5, 1.0))
	_sag = _sag.lerp(Vector2.ONE * 0.05, minf(delta * 6.0, 1.0))
	figure.tumble(delta, _height, get_world_3d().direct_space_state)


## Rider and bike back on their wheels, a step away from what stopped them.
func remount() -> void:
	place(global_position + _clear, rotation.y)


## Puts the bike at rest somewhere, upright, with its rider in the saddle.
func place(p: Vector3, yaw: float) -> void:
	if crashed:
		figure.climb_on()
	crashed = false
	_clear = Vector3.ZERO
	global_position = Vector3(p.x, _height(p.x, p.z), p.z)
	rotation.y = yaw
	velocity = Vector3.ZERO
	speed = 0.0
	steer = 0.0
	lean = 0.0
	_drift = 0.0
	_end_flight()
	_contacts = [Vector2.INF, Vector2.INF]
	_pitch = 0.0
	_pitch_rate = 0.0
	wheelie = 0.0
	_wheelie_rate = 0.0
	stoppie = 0.0
	_stoppie_rate = 0.0
	_nosed = 0.0
	_rise = 0.0
	_sag = Vector2.ZERO
	_sag_speed = Vector2.ZERO
	grounded = true
	rider.rotation.y = rotation.y
	_last_yaw = rotation.y

## Thrust lifts the front wheel, weight brings it back.
func _lift_front(gas: float, weight: float, hand_brake: bool, delta: float) -> void:
	if not grounded:
		return
	var turn: float = -spec.front * cos(minf(wheelie * 1.25, 1.5))
	if weight > 0.0 and speed > 1.5 and not hand_brake and gas >= 0.0:
		# The rider pulls on the bar, then balances with the throttle.
		_held = _held + delta if gas > 0.0 and wheelie > 0.6 else maxf(_held - delta * 3.0, 0.0)
		var goal := BALANCE + CREEP * maxf(_held - 1.5, 0.0) if gas > 0.0 else HOP
		turn = (goal * weight - wheelie) * 11.0 - _wheelie_rate * 5.5
	else:
		_held = 0.0
		# Without pulling, the rider eases off before going over backwards.
		turn += _thrust * THRUST_LIFT * (1.0 - smoothstep(0.50, 0.95, wheelie)) - _wheelie_rate * 1.5
	if gas < 0.0 or hand_brake:
		turn -= 16.0
	_wheelie_rate += turn * delta
	wheelie += _wheelie_rate * delta
	if wheelie > LOOP_OUT and rider:
		_wheelie_rate = 0.0
		crash(velocity * 0.75 + Vector3.UP * 1.2, -4.5)
		return
	if wheelie <= 0.0:
		if _wheelie_rate < -0.8:
			# The front slams down into its suspension.
			_sag_speed.x += _wheelie_rate * 0.9
			_shake = maxf(_shake, clampf(-_wheelie_rate / 7.0, 0.0, 0.7))
		wheelie = 0.0
		_wheelie_rate = 0.0


## Front brake and weight forward lift the rear wheel.
func _lift_rear(gas: float, weight: float, delta: float) -> void:
	if not grounded:
		return
	var push := minf(gas, 0.0) * minf(weight, 0.0)
	if push > 0.0 and speed > 2.0 and wheelie <= 0.0:
		_nosed = _nosed + delta if stoppie > 0.4 else 0.0
		# Loose ground gives the front tyre less to push against.
		var goal := (NOSE_STAND + NOSE_CREEP * maxf(_nosed - 0.4, 0.0)) * push * lerpf(1.0, 0.5, softness)
		_stoppie_rate += ((goal - stoppie) * 26.0 - _stoppie_rate * 8.0) * delta
	else:
		_nosed = 0.0
		_stoppie_rate -= 9.0 * delta
	stoppie += _stoppie_rate * delta
	if stoppie > NOSE_OVER and rider:
		_stoppie_rate = 0.0
		crash(velocity * 0.85 + Vector3.UP * 2.2, 5.0)
	elif stoppie <= 0.0:
		if _stoppie_rate < -0.8:
			# The rear drops back onto its suspension.
			_sag_speed.y += _stoppie_rate * 0.9
			_shake = maxf(_shake, clampf(-_stoppie_rate / 7.0, 0.0, 0.7))
		stoppie = 0.0
		_stoppie_rate = 0.0


## Front (x) and rear (y) travel, pushed by bumps, throttle and brakes.
func _suspension(delta: float) -> void:
	var load := Vector2(_accel, -_accel) * 0.008 - Vector2.ONE * absf(lean) * 0.05
	if not grounded:
		load = Vector2.ONE * 0.09
	_sag_speed += ((load - _sag) * SPRING - _sag_speed * DAMPING) * delta
	_sag = (_sag + _sag_speed * delta).clampf(-TRAVEL, 0.1)
	var mean := (_sag.x + _sag.y) * 0.5
	shock = lerpf(shock, (mean - _last_sag) / delta, minf(delta * 30.0, 1.0))
	_last_sag = mean


## Places the model on the ground, moves the rider and the effects.
func update_view(delta: float) -> void:
	var f := -global_basis.z
	var p := global_position
	if grounded:
		_print_wheels(Vector2(p.x + f.x * front_axle, p.z + f.z * front_axle), Vector2(p.x - f.x * rear_axle, p.z - f.z * rear_axle))
	else:
		_contacts = [Vector2.INF, Vector2.INF]
	model.rotation = Vector3(_pitch + (_sag.x - _sag.y) / (front_axle + rear_axle) * 0.7, _whip * WHIP_YAW, lean + _whip * WHIP_ROLL + (PROP * figure.foot_down if rider or shown else 0.2))
	# Turn around the rear axle, which keeps its height.
	var axle := Vector3(0, wheel_radius, rear_axle)
	model.rotation.x += wheelie
	model.position = Vector3(0, (_sag.x + _sag.y) * 0.5, 0) + axle - Basis(Vector3.RIGHT, wheelie) * axle
	# A stoppie turns around the front one.
	var nose := Vector3(0, wheel_radius, -front_axle)
	model.rotation.x -= stoppie
	model.position += nose - Basis(Vector3.RIGHT, -stoppie) * nose
	_tumbling = move_toward(_tumbling, float(crashed and not grounded), delta * 5.0) if crashed else float(not grounded)
	if crashed:
		# On its side it rests on bar and peg.
		model.position += (_aloft - model.basis * MIDDLE) * _tumbling
	elif not grounded:
		_aloft.y = lerpf(_aloft.y, MIDDLE.y, minf(delta * 5.0, 1.0))
		_aloft.z = lerpf(_aloft.z, 0.0, minf(delta * 5.0, 1.0))
		model.position = _aloft - model.basis * MIDDLE
	if grounded and not crashed:
		model.position.y -= SINK + SQUASH
	if crashed:
		model.position.y += 0.17 * absf(sin(lean))
	_animate(delta)
	_squash()
	figure.visible = shown or rider != null and (chase or crashed)
	if (rider or shown) and not crashed:
		figure.pose(self, _grips, _pegs, delta)
	_soil(delta)
	lamp.visible = rider != null and night > 0.15
	var dry := 1.0 - smoothstep(0.1, 0.5, softness)
	dust.emitting = grounded and dry > 0.3 and water_depth < 0.02 and (absf(speed) > 4.0 or slip > 0.3)
	dust.color = Color.WHITE.lerp(Color(0.12, 0.14, 0.2), night)
	roost.emitting = grounded and water_depth < 0.4 and slip > 0.22 and rider != null
	roost.color = Color(0.36, 0.22, 0.13).lerp(Color(0.10, 0.065, 0.04), smoothstep(0.1, 0.5, softness))
	roost.initial_velocity_max = 4.0 + 6.0 * slip
	var pace := clampf(absf(speed) / float(spec.top_path), 0.0, 1.0)
	engine.update(self, _throttle, delta)
	if rider and not crashed and slip > 0.3 and grounded:
		Pad.rumble(0.35 * slip, 0.0, 0.1)
	if rider and not shown:
		_move_camera(delta, pace)


func _move_camera(delta: float, pace: float) -> void:
	var yaw := rotation.y
	# Half way between the heading and the actual travel, so slides are visible.
	if chase and speed > 3.0:
		yaw = lerp_angle(yaw, atan2(-velocity.x, -velocity.z), 0.5)
	_idle_look += delta
	if chase or crashed:
		if _idle_look > 1.0 and not crashed:
			rider.rotation.y = lerp_angle(rider.rotation.y, yaw, 1.0 - exp(-delta * lerpf(2.0, 5.5, pace)))
			rider.camera.rotation.x = lerpf(rider.camera.rotation.x, clampf(_pitch * 0.35, -0.3, 0.3) - 0.16, 1.0 - exp(-delta * 3.0))
	else:
		rider.rotation.y += wrapf(rotation.y - _last_yaw, -PI, PI)
		if absf(speed) > 3.0 and _idle_look > 1.2:
			rider.rotation.y = lerp_angle(rider.rotation.y, yaw, minf(delta * 2.0, 1.0))
	_last_yaw = rotation.y
	_view_lag *= exp(-delta * 3.0)
	rider.velocity = velocity
	rider.global_position = global_position
	_shake = move_toward(_shake, 0.0, delta * 2.2)
	var t := Time.get_ticks_msec() * 0.001
	var rattle := Vector3(sin(t * 47.0), sin(t * 61.0 + 1.0), sin(t * 53.0 + 2.0)) * (0.06 * _shake * _shake + 0.006 * pace * float(grounded))
	var cam := rider.camera
	if chase or crashed:
		_boom = lerpf(_boom, 3.6 + 1.3 * pace, minf(delta * 3.0, 1.0))
		var goal := figure.centre() + Vector3.UP * 0.5 if crashed else global_position + _view_lag + Vector3.UP * 1.25
		# Eases over to the fallen rider and back.
		_pivot = goal if not crashed and _pivot.distance_to(goal) > 12.0 else goal + (_pivot - goal) * exp(-delta * (7.0 if crashed else 40.0))
		var target := _pivot
		var eye_pos := target + cam.global_basis.z * _boom + cam.global_basis.x * 0.25
		eye_pos.y = maxf(eye_pos.y, _data.height_at(eye_pos.x, eye_pos.z) + 0.45)
		cam.global_position = eye_pos + rattle
		cam.rotation.z = lean * 0.10
	else:
		cam.global_position = model.global_transform * eye + rattle * 0.6
		cam.rotation.z = lean * 0.45
	cam.fov = lerpf(cam.fov, 66.0 + 24.0 * pace, minf(delta * 4.0, 1.0))


## Private copy of the rubber of a wheel, to flatten it on its own; null when the
## model has its own textures.
func _tyre(wheel: Node3D) -> ShaderMaterial:
	var mat: ShaderMaterial
	for mi: MeshInstance3D in wheel.find_children("*", "MeshInstance3D", true, false) + ([wheel] if wheel is MeshInstance3D else []):
		for s in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_material(s).resource_name == "rubber":
				if mat == null:
					mat = mi.get_surface_override_material(s).duplicate()
				mi.set_surface_override_material(s, mat)
	return mat


## Gives each tyre the ground it rests on.
func _squash() -> void:
	const E := 0.15
	for k in 2:
		if _tyres[k] == null:
			continue
		var p := (wheel_front if k == 0 else wheel_rear).global_position
		if not grounded or crashed:
			_tyres[k].set_shader_parameter("floor_plane", Vector4.ZERO)
			continue
		var n := Vector3(_height(p.x - E, p.z) - _height(p.x + E, p.z), 2.0 * E, _height(p.x, p.z - E) - _height(p.x, p.z + E))
		# The walls of a rut are not the slope of the ground.
		n = Vector3(clampf(n.x, -E, E), n.y, clampf(n.z, -E, E)).normalized()
		_tyres[k].set_shader_parameter("floor_plane", Vector4(n.x, n.y, n.z, n.dot(Vector3(p.x, _height(p.x, p.z) - SINK, p.z))))


## Presses both tyres into the ground.
func _print_wheels(front: Vector2, rear: Vector2) -> void:
	var bite := slip
	var now: Array[Vector2] = [front, rear]
	for k in 2:
		if _contacts[k] == Vector2.INF:
			_contacts[k] = now[k]
		elif (wheelie if k == 0 else stoppie) > 0.04:
			_contacts[k] = now[k]
		elif _contacts[k].distance_squared_to(now[k]) > 0.0016:
			tracks.roll(_contacts[k], now[k], TYRE, bite if k == 1 else bite * 0.4)
			_contacts[k] = now[k]


func looked() -> void:
	_idle_look = 0.0


func _animate(delta: float) -> void:
	var spin := -speed / wheel_radius * delta
	wheel_front.rotate_object_local(Vector3.RIGHT, spin)
	wheel_rear.rotate_object_local(Vector3.RIGHT, spin - slip * 25.0 * delta)
	var angle := (steer if rider else 0.45) * lerpf(0.5, 0.10, clampf(absf(speed) / 12.0, 0.0, 1.0))
	# Opposite lock in a slide.
	angle = clampf(angle - _drift * 0.075 * float(grounded and not crashed), -0.65, 0.65)
	_fork_angle = lerpf(_fork_angle, angle, minf(delta * 8.0, 1.0))
	fork.basis = Basis(HEAD_AXIS, _fork_angle)
	# The wheels stay on the ground while the chassis moves above them.
	slider.position = _slider_rest + HEAD_AXIS * (-_sag.x / HEAD_AXIS.y)
	swing.rotation.x = asin(clampf(_sag.y / SWING_ARM, -0.5, 0.5))


## Mud builds up in soft ground when the wheels spin; deep water washes it off.
func _soil(delta: float) -> void:
	if grounded and softness > 0.25:
		mud = minf(mud + softness * (0.02 + 0.10 * slip) * minf(absf(speed) * 0.2 + slip, 1.5) * delta, 1.0)
		wet = minf(wet + delta * 0.5, 1.0)
	elif water_depth > 0.15:
		mud = maxf(mud - delta * 0.35, 0.0)
		wet = 1.0
	else:
		wet = maxf(wet - delta * 0.02, 0.0)
	RenderingServer.global_shader_parameter_set("bike_mud", mud)
	RenderingServer.global_shader_parameter_set("bike_wet", wet)
