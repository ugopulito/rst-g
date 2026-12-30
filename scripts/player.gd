class_name Player
extends CharacterBody3D
## First-person explorer. Keys are read as physical keycodes (ZQSD on AZERTY).

signal stepped(running: bool)
signal looked

const WALK := 3.2
const RUN := 7.5
const FLY := 22.0
const JUMP := 4.6
const LIMIT := 488.0
const EYE := 1.68

var flying := false
## Water depth at the feet, set by main.gd.
var water_depth := 0.0
var riding := false
var _step := 0.0

@onready var camera: Camera3D = $Camera


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotation.y -= event.relative.x * 0.0022
		looked.emit()
		camera.rotation.x = clampf(camera.rotation.x - event.relative.y * 0.0022, -1.5, 1.5)
	elif event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif event.physical_keycode == KEY_F and not riding:
			flying = not flying


## Hands the body and the camera over to a vehicle, or takes them back.
func board(on: bool) -> void:
	riding = on
	flying = false
	velocity = Vector3.ZERO
	($Shape as CollisionShape3D).disabled = on
	if not on:
		camera.position = Vector3(0, EYE, 0)
		camera.rotation.z = 0.0


func _physics_process(delta: float) -> void:
	if riding:
		return
	var move := Vector3(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)), 0,
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))).normalized()
	var running := Input.is_physical_key_pressed(KEY_SHIFT)
	var jump := Input.is_physical_key_pressed(KEY_SPACE)
	if flying:
		var rise := float(jump) - float(Input.is_physical_key_pressed(KEY_CTRL))
		velocity = velocity.lerp((camera.global_basis * move + Vector3.UP * rise) * FLY * (2.5 if running else 1.0), minf(delta * 6.0, 1.0))
	else:
		var goal := basis * move * (RUN if running else WALK) * lerpf(1.0, 0.4, smoothstep(0.1, 1.2, water_depth))
		var grip := minf(delta * (10.0 if is_on_floor() else 2.0), 1.0)
		velocity.x = lerpf(velocity.x, goal.x, grip)
		velocity.z = lerpf(velocity.z, goal.z, grip)
		if not is_on_floor():
			velocity.y -= 9.8 * delta
		elif jump:
			velocity.y = JUMP
	move_and_slide()
	position.x = clampf(position.x, -LIMIT, LIMIT)
	position.z = clampf(position.z, -LIMIT, LIMIT)
	# Light head bob, driven by the distance walked.
	var speed := Vector2(velocity.x, velocity.z).length() if is_on_floor() and not flying else 0.0
	# One footfall every 0.87 m walked, longer strides when running.
	var stride := 0.87 if speed < 4.5 else 1.35
	if floorf(_step / stride) != floorf((_step + speed * delta) / stride):
		stepped.emit(speed > 4.5)
	_step += speed * delta
	var bob := sin(_step * 3.6) * 0.028 * minf(speed / WALK, 1.4)
	camera.position.y = lerpf(camera.position.y, EYE + bob, minf(delta * 12.0, 1.0))
	camera.fov = lerpf(camera.fov, 76.0 if running and speed > WALK else 68.0, minf(delta * 5.0, 1.0))
