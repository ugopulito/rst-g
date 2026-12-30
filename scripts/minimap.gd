class_name Minimap
extends Control
## Map of the stretch of circuit around the rider, turned with the bike. The rest of
## the lap is never drawn, so that it stays to be discovered.

const RADIUS := 96.0
## Pixels per metre, and stretch shown behind and ahead of the rider, in metres.
const ZOOM := 1.25
const BEHIND := 35.0
const AHEAD := 95.0
## Beyond this distance the rider has left the track: only the way back is shown.
const LOST := 45.0
const YELLOW := Color(1.0, 0.74, 0.02)

var _trial: TimeTrial
var _bike: Motorcycle
var _yaw := 0.0


func setup(trial: TimeTrial, bike: Motorcycle) -> void:
	_trial = trial
	_bike = bike
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_BOTTOM_LEFT)
	offset_left = 28.0
	offset_top = -28.0 - 2.0 * RADIUS
	offset_right = 28.0 + 2.0 * RADIUS
	offset_bottom = -28.0


func _process(delta: float) -> void:
	if visible:
		_yaw = lerp_angle(_yaw, _bike.rotation.y, 1.0 - exp(-delta * 9.0))
		queue_redraw()


## Points of the circuit in view, in lap order, relative to the rider in map pixels.
## Empty when the rider is away from the track.
func stretch() -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := _trial.trace.size()
	var k := nearest()
	if _flat(_bike.global_position).distance_to(_trial.trace[k]) > LOST:
		return out
	var step := _trial.trace[0].distance_to(_trial.trace[1])
	for i in range(-int(BEHIND / step), int(AHEAD / step) + 1):
		out.append(_place(_trial.trace[posmod(k + i, n)]))
	return out


func nearest() -> int:
	var me := _flat(_bike.global_position)
	var best := INF
	var k := 0
	for i in _trial.trace.size():
		var d := me.distance_squared_to(_trial.trace[i])
		if d < best:
			best = d
			k = i
	return k


static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


## World x/z to pixels from the rider, heading up.
func _place(p: Vector2) -> Vector2:
	var d := p - _flat(_bike.global_position)
	return Vector2(d.x * cos(_yaw) - d.y * sin(_yaw), d.x * sin(_yaw) + d.y * cos(_yaw)) * ZOOM


func _draw() -> void:
	var mid := Vector2(RADIUS, RADIUS)
	# The rider sits low, to see further ahead.
	var me := mid + Vector2(0, RADIUS * 0.42)
	draw_circle(mid, RADIUS, Color(0.03, 0.03, 0.03, 0.5), true, -1.0, true)
	draw_circle(mid, RADIUS, Color(1, 1, 1, 0.25), false, 1.5, true)
	var line := stretch()
	if line.size() > 1:
		var edge := PackedColorArray()
		var fill := PackedColorArray()
		for i in line.size():
			line[i] += me
			# Fades out at the rim and at both ends of the stretch.
			var a := _rim(line[i] - mid) * smoothstep(0.0, 6.0, minf(i, line.size() - 1 - i))
			edge.append(Color(0.05, 0.03, 0.02, 0.8 * a))
			fill.append(Color(0.93, 0.80, 0.62, a))
		draw_polyline_colors(line, edge, 11.0, true)
		draw_polyline_colors(line, fill, 7.0, true)
		_draw_gate(me, mid)
	else:
		# Away from the track: which way it is.
		var to := _place(_trial.trace[nearest()]).normalized()
		_arrow(mid + to * (RADIUS - 14.0), to, 9.0, YELLOW)
	var ghost := _trial.ghost_at()
	if ghost != Vector3.INF:
		var p := me + _place(_flat(ghost))
		draw_circle(p, 4.5, Color(0.55, 0.85, 1.0, _rim(p - mid)), true, -1.0, true)
	_arrow(me, Vector2.UP.rotated(_yaw - _bike.rotation.y), 10.0, Color.WHITE)


func _rim(p: Vector2) -> float:
	return 1.0 - smoothstep(RADIUS - 20.0, RADIUS - 5.0, p.length())


## The gate to pass next, when it is close enough to be on the map.
func _draw_gate(me: Vector2, mid: Vector2) -> void:
	var gate := _trial.gate_at(_trial.next)
	var a := me + _place(_flat(gate * Vector3(-7, 0, 0)))
	var b := me + _place(_flat(gate * Vector3(7, 0, 0)))
	draw_line(a, b, Color(YELLOW, _rim((a + b) * 0.5 - mid)), 4.0, true)


func _arrow(at: Vector2, way: Vector2, size: float, colour: Color) -> void:
	var side := way.orthogonal() * size * 0.65
	var shape := PackedVector2Array([at + way * size, at + side - way * size * 0.7, at - way * size * 0.3, at - side - way * size * 0.7])
	draw_colored_polygon(shape, colour)
	shape.append(shape[0])
	draw_polyline(shape, Color(0, 0, 0, 0.7), 1.5, true)
