class_name WorldData
extends Resource
## Baked world: written by tools/bake_world.gd, read at runtime.

## Samples per side of the height and mask maps, one per metre.
const SIZE := 1024
## World x/z of the first sample; the map is centred on the origin.
const ORIGIN := -511.5
## Floats stored per scattered item: x, y, z, yaw, scale, tilt x, tilt z, variant.
const STRIDE := 8
## Closed circuits, gates in riding order; the start line is on the first point. All
## of them are dug into the same map: bake the world again after a change.
const CIRCUITS: Array[Dictionary] = [
	{"name": "Boucle de la mare", "gates": [
		Vector2(2, -12), Vector2(50, -40), Vector2(108, -26), Vector2(152, 22), Vector2(128, 78), Vector2(74, 92),
		Vector2(22, 128), Vector2(-46, 122), Vector2(-112, 78), Vector2(-142, 14), Vector2(-112, -50), Vector2(-50, -62),
	]},
	{"name": "Crête du nord", "gates": [
		Vector2(-20, -150), Vector2(-70, -215), Vector2(-130, -250), Vector2(-205, -255), Vector2(-265, -215), Vector2(-290, -150),
		Vector2(-335, -100), Vector2(-385, -130), Vector2(-400, -205), Vector2(-375, -290), Vector2(-310, -345), Vector2(-225, -350),
		Vector2(-140, -335), Vector2(-60, -345), Vector2(10, -310), Vector2(45, -245), Vector2(25, -185),
	]},
	{"name": "Lit de la rivière", "gates": [
		Vector2(250, -28), Vector2(222, 8), Vector2(240, 45), Vector2(285, 48), Vector2(305, 82), Vector2(275, 110),
		Vector2(275, 150), Vector2(315, 168), Vector2(352, 138), Vector2(392, 150), Vector2(425, 112), Vector2(408, 65),
		Vector2(362, 38), Vector2(345, -15), Vector2(300, -45),
	]},
	{"name": "Tour du grand rocher", "gates": [
		Vector2(-120, 205), Vector2(-40, 215), Vector2(20, 190), Vector2(85, 200), Vector2(140, 235), Vector2(150, 300),
		Vector2(110, 350), Vector2(40, 350), Vector2(-20, 310), Vector2(-90, 320), Vector2(-140, 370), Vector2(-215, 390),
		Vector2(-300, 370), Vector2(-370, 320), Vector2(-390, 240), Vector2(-345, 180), Vector2(-270, 195), Vector2(-200, 235),
	]},
]

@export var height: Image
## R grass density, G bare red soil, B canopy shade, A sandy path or riverbed.
@export var mask: Image
## Mud softness, 0 firm to 1 deep, same grid as the height map.
@export var mud: Image
## Waterhole: centre x, water level, centre z, radius kept clear of trees.
@export var pond: Vector4
## Item kind -> PackedFloat32Array, STRIDE floats per item.
@export var items: Dictionary[String, PackedFloat32Array]


func height_at(x: float, z: float) -> float:
	var fx := clampf(x - ORIGIN, 0.0, SIZE - 1.001)
	var fz := clampf(z - ORIGIN, 0.0, SIZE - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var a := lerpf(height.get_pixel(ix, iz).r, height.get_pixel(ix + 1, iz).r, fx - ix)
	var b := lerpf(height.get_pixel(ix, iz + 1).r, height.get_pixel(ix + 1, iz + 1).r, fx - ix)
	return lerpf(a, b, fz - iz)


## Point of circuit c, t from 0 to 1 between control points k and k + 1.
static func loop_at(k: int, t: float, c := 0) -> Vector2:
	var g: Array = CIRCUITS[c].gates
	var n := g.size()
	var a: Vector2 = g[posmod(k, n)]
	return a.cubic_interpolate(g[posmod(k + 1, n)], g[posmod(k - 1, n)], g[posmod(k + 2, n)], t)


## Circuit c as evenly spaced points, about `step` metres apart.
static func trace(c: int, step := 2.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	var last := Vector2.INF
	for k in (CIRCUITS[c].gates as Array).size():
		for i in 200:
			var p := loop_at(k, i / 200.0, c)
			if last == Vector2.INF or p.distance_to(last) >= step:
				out.append(p)
				last = p
	return out
