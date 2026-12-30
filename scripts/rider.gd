class_name Rider
extends Node3D
## Poses the rider every frame: the hips and the chest follow a blend of riding
## stances, then arms and legs are solved to reach the grips and the pegs.
## Local space: +Z ahead, +X on the rider's left, origin on the bike's origin.

## Hip position (up, ahead) and chest lean in degrees for each stance.
const SEAT := Vector3(1.075, -0.12, 31.0)
const TUCK := Vector3(1.075, -0.20, 44.0)
const STAND := Vector3(1.37, -0.24, 54.0)
const CORNER := Vector3(1.075, 0.06, 14.0)
## Weight back, arms stretched, to hold the front wheel up.
const WHEELIE := Vector3(1.09, -0.36, 26.0)
const CROUCH := Vector3(1.17, -0.38, 62.0)

var _skeleton: Skeleton3D
var _rest: Dictionary[String, Transform3D] = {}
var _ids := {}
var _hips := SEAT
var _back := 0.0
var _stand := 0.0
var _corner := 0.0
var _side := 1.0
var _leg_out := [0.0, 0.0]
## 1 when stopped with the left foot on the ground.
var foot_down := 0.0
var _look := 0.0
var _hang := 0.0
var _roll := 0.0
var _bounce := 0.0
var _bounce_speed := 0.0
var _rough := 0.0
## Fall: a doll of points joined by rods, in world space.
var _p := PackedVector3Array()
var _old := PackedVector3Array()
var _rods := []
var _seat := Transform3D.IDENTITY


func _ready() -> void:
	Gear.dress(self, 1.5)
	_skeleton = find_children("*", "Skeleton3D", true, false)[0]
	for i in _skeleton.get_bone_count():
		var id := _skeleton.get_bone_name(i)
		_ids[id] = i
		_rest[id] = _skeleton.get_bone_global_rest(i)


## b carries the state of the bike; grips and pegs are nodes of its model.
func pose(b: Motorcycle, grips: Array[Node3D], pegs: Array[Node3D], delta: float) -> void:
	var ease := func(rate: float) -> float: return 1.0 - exp(-rate * delta)
	var pace := absf(b.speed)
	# Rough ground makes the rider stand, a smooth stretch lets them sit again.
	_rough = maxf(_rough - delta * 0.55, clampf(absf(b.shock) * 0.22, 0.0, 1.0))
	var turning := smoothstep(0.24, 0.50, absf(b.lean)) * smoothstep(2.5, 5.0, pace) * (1.0 - smoothstep(17.0, 22.0, pace)) * float(b.grounded)
	_back = lerpf(_back, smoothstep(0.08, 0.45, b.wheelie), ease.call(9.0))
	var want_stand := 1.0 if not b.grounded else clampf(smoothstep(0.25, 0.6, _rough) + smoothstep(0.22, 0.42, absf(b.pitch)), 0.0, 1.0) * (1.0 - turning) * smoothstep(2.0, 5.0, pace) * (1.0 - _back)
	_stand = lerpf(_stand, want_stand, ease.call(9.0 if want_stand > _stand else 3.0))
	_corner = lerpf(_corner, turning, ease.call(7.0))
	if turning > 0.1:
		_side = signf(b.lean)
	foot_down = lerpf(foot_down, 1.0 - smoothstep(0.4, 1.6, pace), ease.call(6.0))
	_look = lerpf(_look, clampf(b.steer * 0.55, -0.6, 0.6), ease.call(6.0))
	_hang = lerpf(_hang, 0.0 if b.grounded else 1.0, ease.call(6.0))
	_roll = lerpf(_roll, b.lean, ease.call(10.0))
	# Legs soak up the bumps: the hips lag behind the bike.
	# The spring blows up on long frames.
	delta = minf(delta, 0.03)
	_bounce_speed += (-_bounce * 150.0 - _bounce_speed * 14.0 - b.shock * 9.0) * delta
	_bounce = clampf(_bounce + _bounce_speed * delta, -0.16, 0.08)

	var drive := clampf(b.push / 15.0, -1.0, 1.0)
	var goal := SEAT.lerp(TUCK, clampf(smoothstep(20.0, 36.0, pace) + maxf(drive, 0.0) * 0.35, 0.0, 1.0))
	goal = goal.lerp(CORNER, _corner)
	goal = goal.lerp(STAND.lerp(CROUCH, clampf(smoothstep(0.0, 6.0, -b.rise) * _hang * 0.5 + maxf(-drive, 0.0) * 0.5, 0.0, 1.0)), _stand)
	goal = goal.lerp(WHEELIE, _back)
	# Weight against the slope: forward uphill, back downhill.
	goal.y += clampf(b.pitch, -0.6, 0.6) * 0.28 * _stand - drive * -0.03
	_hips = _hips.lerp(goal, ease.call(10.0))

	# In a turn the bike leans more than the rider, whose hips slide outwards.
	var out := -_roll * (0.10 * _stand + 0.10 * _corner) + 0.09 * foot_down
	var hip := Vector3(out, _hips.x + _bounce * (0.35 + 0.65 * _stand), _hips.y)
	var upright := _roll * (0.40 * _corner + 0.45 * _stand + 0.15)
	var lean := deg_to_rad(_hips.z) - _bounce * 1.2
	# Bend further when the bar would be out of reach.
	var far := _mid(grips)
	var torso: Basis
	for _k in 10:
		torso = Basis(Vector3.BACK, upright) * Basis(Vector3.UP, _look * 0.35) * Basis(Vector3.RIGHT, lean)
		var chest: Vector3 = hip + torso * (Vector3(0, 1.43, 0.0) - _rest["hips"].origin)
		if chest.distance_to(far) < 0.52:
			break
		lean += 0.05
	var pelvis := Basis(Vector3.BACK, upright * 0.6) * Basis(Vector3.RIGHT, lean * 0.55)
	_put("hips", Transform3D(pelvis * _rest["hips"].basis, hip))
	var at: Vector3 = hip + pelvis * (_rest["spine"].origin - _rest["hips"].origin)
	_put("spine", Transform3D(pelvis.slerp(torso, 0.5) * _rest["spine"].basis, at))
	at += pelvis.slerp(torso, 0.5) * (_rest["chest"].origin - _rest["spine"].origin)
	# The upper back rounds over the bar.
	var back := torso * Basis(Vector3.RIGHT, 0.12)
	_put("chest", Transform3D(back * _rest["chest"].basis, at))
	var neck: Vector3 = at + back * (_rest["neck"].origin - _rest["chest"].origin)
	# Eyes stay on the horizon and lead into the turn.
	var gaze := Basis(Vector3.BACK, _roll * 0.75) * Basis(Vector3.UP, _look) * Basis(Vector3.RIGHT, 0.10 + b.pitch * 0.6)
	var half := back.slerp(gaze, 0.5)
	_put("neck", Transform3D(half * _rest["neck"].basis, neck))
	_put("head", Transform3D(gaze * _rest["head"].basis, neck + half * (_rest["head"].origin - _rest["neck"].origin)))

	for k in 2:
		var s := 1.0 if k == 0 else -1.0
		_arm("LR"[k], s, at, back, grips[k])
		var going := _corner if signf(_side) != s and _side != 0.0 else 0.0
		# Positive lean falls to the left: that is the inside leg.
		going = _corner if signf(_side) == s else 0.0
		_leg_out[k] = lerpf(_leg_out[k], going, ease.call(9.0))
		_leg("LR"[k], s, hip, pelvis, pegs[k], _leg_out[k], foot_down if k == 0 else 0.0, b)


func _put(id: String, t: Transform3D) -> void:
	_skeleton.set_bone_global_pose(_ids[id], t)


func _local(p: Vector3) -> Vector3:
	return global_transform.affine_inverse() * p


func _mid(nodes: Array[Node3D]) -> Vector3:
	return (_local(nodes[0].global_position) + _local(nodes[1].global_position)) * 0.5


static func _frame(d: Vector3, pole: Vector3) -> Basis:
	var x := pole.slide(d.normalized()).normalized()
	return Basis(x, d.normalized(), x.cross(d.normalized()))


## Rotation carrying a rest direction and its bend side onto new ones.
static func _turn(d0: Vector3, p0: Vector3, d1: Vector3, p1: Vector3) -> Basis:
	return _frame(d1, p1) * _frame(d0, p0).inverse()


## Two-bone solver: returns the middle joint, bent towards the pole.
static func _joint(a: Vector3, c: Vector3, l0: float, l1: float, pole: Vector3) -> Vector3:
	var d := a.distance_to(c)
	var dist := clampf(d, absf(l0 - l1) + 0.01, (l0 + l1) * 0.998)
	var u := (c - a) / maxf(d, 0.001)
	var x := (l0 * l0 - l1 * l1 + dist * dist) / (2.0 * dist)
	return a + u * x + pole.slide(u).normalized() * sqrt(maxf(l0 * l0 - x * x, 0.0))


func _limb(up: String, low: String, end: String, start: Vector3, goal: Vector3, pole: Vector3, rest_pole: Vector3) -> Vector3:
	var a: Vector3 = _rest[up].origin
	var m: Vector3 = _rest[low].origin
	var e: Vector3 = _rest[end].origin
	var l0 := a.distance_to(m)
	var l1 := m.distance_to(e)
	var mid := _joint(start, goal, l0, l1, pole)
	var tip := mid + (goal - mid).normalized() * l1
	_put(up, Transform3D(_turn(m - a, rest_pole, mid - start, pole) * _rest[up].basis, start))
	_put(low, Transform3D(_turn(e - m, rest_pole, tip - mid, pole) * _rest[low].basis, mid))
	return tip


func _arm(k: String, s: float, at: Vector3, back: Basis, grip: Node3D) -> void:
	var shoulder: Vector3 = at + back * (_rest["arm" + k].origin - _rest["chest"].origin)
	var bar := _local(grip.global_position)
	var basis := global_basis.orthonormalized().inverse() * grip.global_basis.orthonormalized()
	# Hand: fingers over the bar, thumb inwards.
	var thumb := (basis * Vector3(s, 0.05, 0.12 * s * s)).normalized()
	thumb = Vector3(-s, -0.05, 0.22).normalized() if thumb.x * s > 0.0 else thumb
	var ahead := (bar - shoulder).slide(thumb).normalized().slerp(Vector3(0, -0.15, 1).slide(thumb).normalized(), 0.55)
	var turn := _turn(Vector3(s, -1, 0).normalized(), Vector3(0, 0, 1), ahead, thumb)
	var hold: Vector3 = Vector3(s * 0.5975, 0.9666, -0.01) - _rest["hand" + k].origin
	var wrist := bar - turn * hold
	var tip := _limb("arm" + k, "fore" + k, "hand" + k, shoulder, wrist, Vector3(s * 1.0, 0.25 + 0.5 * _stand, -0.55), Vector3(0, 0, -1))
	_put("hand" + k, Transform3D(turn * _rest["hand" + k].basis, tip))


func _leg(k: String, s: float, hip: Vector3, pelvis: Basis, peg: Node3D, out: float, down: float, b: Motorcycle) -> void:
	var start: Vector3 = hip + pelvis * (_rest["thigh" + k].origin - _rest["hips"].origin)
	var on := _local(peg.global_position) + Vector3(0, 0.115, -0.075)
	# Corner: leg stretched forward by the front wheel, boot skimming the ground.
	var free := Vector3(s * 0.47, 0.38 + 0.12 * absf(b.lean), 0.50)
	# Foot down: the sole on the real ground beside the bike.
	var spot := global_transform * Vector3(s * 0.32, 0.0, 0.05)
	spot.y = b._height(spot.x, spot.z) + 0.095
	var ground := _local(spot)
	var goal := on.lerp(free, out).lerp(ground, down)
	goal.y += 0.10 * sin(out * PI) + 0.10 * sin(down * PI)
	var knee := Vector3(s * (0.22 + 0.5 * out), 0.1, 1.0)
	var tip := _limb("thigh" + k, "shin" + k, "foot" + k, start, goal, knee, Vector3(0, 0, 1))
	var toes := Vector3(s * (0.10 + 0.15 * out), -0.06 + 0.40 * out - 0.05 * _hang, 1.0).normalized()
	var turn := _turn(Vector3(0, 0, 1), Vector3(0, 1, 0), toes, Vector3(0, 1, 0))
	_put("foot" + k, Transform3D(turn * _rest["foot" + k].basis, tip))


# --- Falls --------------------------------------------------------------------

const DOLL: Array[String] = ["hips", "neck", "head", "armL", "armR", "foreL", "foreR", "handL", "handR", "thighL", "thighR", "shinL", "shinR", "footL", "footR"]
const RODS := [[0, 1], [3, 4], [9, 10], [0, 9], [0, 10], [1, 3], [1, 4], [3, 9], [4, 10], [3, 10], [4, 9], [0, 3], [0, 4], [1, 9], [1, 10],
	[1, 2], [2, 3], [2, 4], [2, 0], [3, 5], [5, 7], [4, 6], [6, 8], [9, 11], [11, 13], [10, 12], [12, 14]]
## Joints that never fold flat: pairs and shortest distance.
const APART := [[3, 7, 0.24], [4, 8, 0.24], [9, 13, 0.40], [10, 14, 0.40], [11, 12, 0.16], [13, 14, 0.16], [7, 0, 0.22], [8, 0, 0.22], [11, 1, 0.42], [12, 1, 0.42]]


## Lets go of the bike with a velocity and a rotation (world axis times rad/s).
func fall_off(velocity: Vector3, spin: Vector3) -> void:
	_seat = transform
	var place := global_transform
	_p.resize(DOLL.size())
	_old.resize(DOLL.size())
	for i in DOLL.size():
		_p[i] = place * _skeleton.get_bone_global_pose(_ids[DOLL[i]]).origin
	_rods.clear()
	for r: Array in RODS:
		_rods.append([r[0], r[1], _rest[DOLL[r[0]]].origin.distance_to(_rest[DOLL[r[1]]].origin)])
	var c := _p[0]
	for i in _p.size():
		_old[i] = _p[i] - (velocity + spin.cross(_p[i] - c) + Vector3(randf_range(-0.6, 0.6), 0, randf_range(-0.6, 0.6))) / 120.0
	top_level = true
	global_transform = place


func climb_on() -> void:
	top_level = false
	transform = _seat


func centre() -> Vector3:
	return _p[0] if top_level else global_position


## One 1/120 s step: motion, rods, then ground and obstacles.
func tumble(delta: float, height: Callable, space: PhysicsDirectSpaceState3D) -> void:
	for i in _p.size():
		var v := (_p[i] - _old[i]) * 0.9985
		_old[i] = _p[i]
		_p[i] += v + Vector3.DOWN * 9.8 * delta * delta
	for _k in 5:
		for r: Array in _rods:
			_pull(r[0], r[1], r[2])
		for r: Array in APART:
			if _p[r[0]].distance_to(_p[r[1]]) < r[2]:
				_pull(r[0], r[1], r[2])
	for i in _p.size():
		var size := 0.17 if i == 2 else 0.13 if i < 5 or i == 9 or i == 10 else 0.075
		if _old[i].distance_squared_to(_p[i]) > 0.0004:
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(_old[i], _p[i], 1))
			if hit:
				_p[i] = hit.position + hit.normal * 0.06
				_old[i] = _p[i] - (_p[i] - _old[i]).bounce(hit.normal) * 0.25
		var floor_y: float = height.call(_p[i].x, _p[i].z) + size
		if _p[i].y < floor_y:
			var v := _p[i] - _old[i]
			_p[i].y = floor_y
			# Earth absorbs the drop and rubs off the slide.
			var slide := Vector3(v.x, 0, v.z).move_toward(Vector3.ZERO, 7.5 * delta * delta)
			_old[i] = _p[i] - slide * 0.988 - Vector3.UP * maxf(-v.y * 0.18, 0.0)
	_lay_out()


func _pull(a: int, b: int, length: float) -> void:
	var d := _p[b] - _p[a]
	var fix := d * (0.5 * (1.0 - length / maxf(d.length(), 0.001)))
	_p[a] += fix
	_p[b] -= fix


## Puts the skeleton on the points.
func _lay_out() -> void:
	var inv := global_transform.affine_inverse()
	var q := inv * _p
	var spine := q[1] - q[0]
	var front := (q[3] - q[4]).cross(spine)
	var hips_front := (q[9] - q[10]).cross(spine)
	var low := _turn(Vector3.UP, Vector3.BACK, spine, hips_front)
	var high := _turn(Vector3.UP, Vector3.BACK, spine, front)
	var mid := low.slerp(high, 0.5)
	_put("hips", Transform3D(low * _rest["hips"].basis, q[0]))
	var at: Vector3 = q[0] + low * (_rest["spine"].origin - _rest["hips"].origin)
	_put("spine", Transform3D(mid * _rest["spine"].basis, at))
	at += mid * (_rest["chest"].origin - _rest["spine"].origin)
	_put("chest", Transform3D(high * _rest["chest"].basis, at))
	var head := _turn(Vector3.UP, Vector3.BACK, q[2] - q[1], front)
	_put("neck", Transform3D(head * _rest["neck"].basis, q[1]))
	_put("head", Transform3D(head * _rest["head"].basis, q[2]))
	for k in 2:
		var id := "LR"[k]
		_strand("arm" + id, "fore" + id, "hand" + id, q[3 + k], q[5 + k], q[7 + k], Vector3(0, 0, -1), -front)
		var palm := _turn(_rest["hand" + id].origin - _rest["fore" + id].origin, Vector3(0, 0, 1), q[7 + k] - q[5 + k], front)
		_put("hand" + id, Transform3D(palm * _rest["hand" + id].basis, q[7 + k]))
		var knee := _strand("thigh" + id, "shin" + id, "foot" + id, q[9 + k], q[11 + k], q[13 + k], Vector3(0, 0, 1), hips_front)
		var sole := _turn(_rest["foot" + id].origin - _rest["shin" + id].origin, Vector3(0, 0, 1), q[13 + k] - q[11 + k], knee)
		_put("foot" + id, Transform3D(sole * _rest["foot" + id].basis, q[13 + k]))


## Two bones through three points; returns the side they bend to.
func _strand(up: String, low: String, end: String, a: Vector3, m: Vector3, e: Vector3, rest_pole: Vector3, straight: Vector3) -> Vector3:
	var bend := m - (a + e) * 0.5
	var pole := (bend + straight.normalized() * 0.05).normalized()
	_put(up, Transform3D(_turn(_rest[low].origin - _rest[up].origin, rest_pole, m - a, pole) * _rest[up].basis, a))
	_put(low, Transform3D(_turn(_rest[end].origin - _rest[low].origin, rest_pole, e - m, pole) * _rest[low].basis, m))
	return pole
