class_name Motorcycle
extends CharacterBody3D
## Arcade motorcycle. A single speed along the heading; the visual model follows
## the ground under both wheels and leans into the turns.

const POWER := 7.5
const BRAKE := 13.0
const REVERSE := 2.5
## Top speeds in m/s: on a path, then through the grass.
const TOP_PATH := 27.0
const TOP_GRASS := 18.0
const GRAVITY := 14.0
const REACH := 3.2
## Steering head axis, tilted back like the fork.
const HEAD_AXIS := Vector3(0, 0.866, 0.5)

## Distances of the axles from the origin along the bike, in metres.
@export var front_axle := 0.87
@export var rear_axle := 0.70
@export var wheel_radius := 0.33
## Rider's eyes, relative to the model.
@export var eye := Vector3(0, 1.36, 0.34)

var rider: Player
var speed := 0.0
var steer := 0.0
var lean := 0.0
## Set by main.gd every frame.
var grip_path := 0.0
var water_depth := 0.0
var night := 0.0
var _idle_look := 0.0
var _last_yaw := 0.0
var _fork_angle := 0.0

@onready var model: Node3D = $Model
@onready var engine: AudioStreamPlayer3D = $Engine
@onready var lamp: SpotLight3D = $Model/Fork/Lamp
@onready var fork: Node3D = $Model/Fork
@onready var wheel_front: Node3D = $Model/Fork/WheelFront
@onready var wheel_rear: Node3D = $Model/WheelRear
@onready var dust: CPUParticles3D = $Dust


func near(p: Vector3) -> bool:
	return global_position.distance_to(p) < REACH


func mount(p: Player) -> void:
	rider = p
	p.board(true)
	p.rotation.y = rotation.y
	p.camera.rotation.x = -0.12
	_last_yaw = rotation.y
	engine.play()


func dismount() -> void:
	var p := rider
	rider = null
	speed = 0.0
	engine.stop()
	# Step off on the left, or on the right when something is in the way.
	var side := -global_basis.x
	if test_move(global_transform, side * 1.1):
		side = -side
	p.global_position = global_position + side * 1.1 + Vector3.UP * 0.15
	p.board(false)


func _physics_process(delta: float) -> void:
	var gas := 0.0
	var turn := 0.0
	var hand_brake := false
	if rider:
		gas = float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))
		turn = float(Input.is_physical_key_pressed(KEY_A)) - float(Input.is_physical_key_pressed(KEY_D))
		hand_brake = Input.is_physical_key_pressed(KEY_SPACE)
	var top := lerpf(TOP_GRASS, TOP_PATH, grip_path) * lerpf(1.0, 0.2, smoothstep(0.1, 0.9, water_depth))
	var forward := -global_basis.z
	if gas > 0.0:
		speed += POWER * (1.0 - clampf(speed / top, 0.0, 1.0)) * delta if speed >= 0.0 else BRAKE * delta
	elif gas < 0.0:
		speed = move_toward(speed, 0.0, BRAKE * delta) if speed > 0.05 else maxf(speed - REVERSE * delta, -REVERSE)
	# Rolling resistance, engine braking and slopes.
	speed = move_toward(speed, 0.0, (0.9 if rider else 6.0) * delta)
	if speed > top:
		speed = move_toward(speed, top, 9.0 * delta)
	if hand_brake:
		speed = move_toward(speed, 0.0, BRAKE * 1.2 * delta)
	if is_on_floor() and absf(speed) > 0.5:
		speed += 9.8 * get_floor_normal().dot(forward) * 0.6 * delta

	steer = lerpf(steer, turn, minf(delta * 4.5, 1.0))
	# Turning circle opens up with speed.
	var rate := steer * clampf(speed / 4.0, -1.0, 1.0) * lerpf(1.7, 0.62, clampf(absf(speed) / TOP_PATH, 0.0, 1.0))
	rotation.y += rate * delta
	forward = -global_basis.z
	velocity.x = forward.x * speed
	velocity.z = forward.z * speed
	velocity.y = velocity.y - GRAVITY * delta if not is_on_floor() else -0.5
	move_and_slide()
	# A tree or a rock stops the bike: keep only the speed that survived.
	# Ground contacts are not walls, or every climb would brake the bike.
	if is_on_wall():
		speed = move_toward(speed, clampf(get_real_velocity().dot(forward), -absf(speed), absf(speed)), 60.0 * delta)
	position.x = clampf(position.x, -Player.LIMIT, Player.LIMIT)
	position.z = clampf(position.z, -Player.LIMIT, Player.LIMIT)
	lean = lerpf(lean, clampf(rate * speed / 9.8, -0.62, 0.62), minf(delta * 5.0, 1.0))


## Places the model on the ground, moves the rider and the effects.
func update_view(data: WorldData, delta: float) -> void:
	var f := -global_basis.z
	var p := global_position
	var hf := data.height_at(p.x + f.x * front_axle, p.z + f.z * front_axle)
	var hr := data.height_at(p.x - f.x * rear_axle, p.z - f.z * rear_axle)
	var pitch := atan2(hf - hr, front_axle + rear_axle)
	var stand := 0.0 if rider else 0.2
	if not is_on_floor():
		pitch = model.rotation.x
	model.rotation.x = lerp_angle(model.rotation.x, pitch, minf(delta * 12.0, 1.0))
	model.rotation.z = lerp_angle(model.rotation.z, lean + stand, minf(delta * 8.0, 1.0))
	model.position.y = lerpf(model.position.y, maxf((hf + hr) * 0.5 - p.y, -0.4) if is_on_floor() else 0.0, minf(delta * 14.0, 1.0))
	_animate(delta)
	lamp.visible = rider != null and night > 0.15
	dust.emitting = absf(speed) > 4.0 and is_on_floor() and water_depth < 0.02
	var pace := clampf(absf(speed) / TOP_PATH, 0.0, 1.0)
	# Three gears: the pitch climbs, then drops at each change.
	var gear := pace * 3.0
	engine.pitch_scale = 0.62 + 0.35 * floorf(minf(gear, 2.0)) * 0.6 + 0.75 * (gear - floorf(minf(gear, 2.0)))
	engine.volume_db = -15.0 + 7.0 * pace
	if not rider:
		return
	var yaw := rotation.y
	rider.rotation.y += wrapf(yaw - _last_yaw, -PI, PI)
	_last_yaw = yaw
	# The view drifts back to the road when the mouse rests.
	_idle_look += delta
	if absf(speed) > 3.0 and _idle_look > 1.2:
		rider.rotation.y = lerp_angle(rider.rotation.y, yaw, minf(delta * 2.0, 1.0))
	rider.velocity = velocity
	rider.global_position = p
	rider.camera.global_position = model.global_transform * eye + Vector3.UP * 0.012 * sin(Time.get_ticks_msec() * 0.03) * pace
	rider.camera.rotation.z = lean * 0.45
	rider.camera.fov = lerpf(rider.camera.fov, 68.0 + 16.0 * pace, minf(delta * 4.0, 1.0))


func looked() -> void:
	_idle_look = 0.0


func _animate(delta: float) -> void:
	var spin := -speed / wheel_radius * delta
	wheel_front.rotate_object_local(Vector3.RIGHT, spin)
	wheel_rear.rotate_object_local(Vector3.RIGHT, spin)
	var angle := (steer if rider else 0.45) * lerpf(0.5, 0.10, clampf(absf(speed) / 12.0, 0.0, 1.0))
	_fork_angle = lerpf(_fork_angle, angle, minf(delta * 8.0, 1.0))
	fork.basis = Basis(HEAD_AXIS, _fork_angle)
