class_name WorldData
extends Resource
## Baked world: written by tools/bake_world.gd, read at runtime.

## Samples per side of the height and mask maps, one per metre.
const SIZE := 1024
## World x/z of the first sample; the map is centred on the origin.
const ORIGIN := -511.5
## Floats stored per scattered item: x, y, z, yaw, scale, tilt x, tilt z, variant.
const STRIDE := 8
## Maps: folder, bike and walker at the start (x, z, yaw in degrees), campfire, hour,
## reach of the sun shadows relative to the picture quality, turn of the sun (degrees)
## and share of the usual haze.
const MAPS := {
	"savane": {"dir": "res://assets/generated/", "bike": Vector3(-3.6, 12.6, 110), "walker": Vector3(0, 14, 60), "camp": Vector2(-5.5, 19), "hour": 16.8, "reach": 1.0, "turn": 0.0, "haze": 1.0,
		"views": [
			Vector3(0, 14, 60), Vector3(-10, 6, 100), Vector3(-15, -20, 45), Vector3(-15, -20, 200), Vector3(-45, -5, 60),
			Vector3(52, 107, -90), Vector3(52, 107, 90), Vector3(-140, 14, 0), Vector3(-160, -150, 45), Vector3(140, 40, 180),
		]},
	"canyon": {"dir": "res://assets/generated/canyon/", "bike": Vector3(-216, -40, -40), "walker": Vector3(-219, -37, -58), "camp": Vector2(-224, -45), "hour": 17.3, "reach": 5.0, "turn": 135.0, "haze": 0.6,
		"views": [
			Vector3(-219, -37, -58), Vector3(-219, -37, 60), Vector3(-219, -37, 180), Vector3(-150, -200, -60), Vector3(-240, -80, 45),
			Vector3(100, -400, 90), Vector3(20, 60, -130), Vector3(130, 180, 60), Vector3(-430, -220, -90), Vector3(-100, -60, -20),
		]},
	"forest": {"dir": "res://assets/generated/forest/", "bike": Vector3(-150, -121, -80), "walker": Vector3(-153, -119, -70), "camp": Vector2(-157, -116), "hour": 9.4, "reach": 1.0, "turn": 0.0, "haze": 4.0,
		"views": [
			Vector3(-153, -119, -70), Vector3(-153, -119, 90), Vector3(-311, 30, 0), Vector3(-311, 30, -90), Vector3(60, -262, 180),
			Vector3(60, -262, 0), Vector3(245, 15, 180), Vector3(20, 150, 45), Vector3(-120, -320, -90), Vector3(190, -290, 100),
		]},
}
## Closed circuits, gates in riding order; the start line is on the first point. All
## of a map are dug into it: bake that map again after a change. No map: savane.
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
	{"name": "Canyon : Spider Rock", "map": "canyon", "gates": [
		Vector2(-212, -55), Vector2(-224, -125), Vector2(-175, -205), Vector2(-105, -262), Vector2(-25, -345), Vector2(60, -402),
		Vector2(140, -424), Vector2(184, -404), Vector2(150, -372), Vector2(80, -338), Vector2(10, -288), Vector2(-62, -238),
		Vector2(-140, -178), Vector2(-152, -110), Vector2(-122, -48), Vector2(-62, 2), Vector2(10, 46), Vector2(72, 82),
		Vector2(118, 134), Vector2(146, 186), Vector2(104, 212), Vector2(56, 190), Vector2(10, 138), Vector2(-50, 98),
		Vector2(-120, 66), Vector2(-176, 14),
	]},
	{"name": "Canyon : le méandre", "map": "canyon", "gates": [
		Vector2(-300, -178), Vector2(-370, -192), Vector2(-436, -200), Vector2(-468, -245), Vector2(-440, -318), Vector2(-372, -345),
		Vector2(-300, -328), Vector2(-252, -286), Vector2(-262, -222),
	]},
	{"name": "Forêt : les deux gués", "map": "forest", "gates": [
		Vector2(-150, -130), Vector2(-60, -150), Vector2(40, -120), Vector2(130, -150), Vector2(220, -110), Vector2(252, -30),
		Vector2(230, 50), Vector2(170, 90), Vector2(90, 110), Vector2(20, 150), Vector2(-70, 140), Vector2(-130, 90),
		Vector2(-210, 110), Vector2(-290, 80), Vector2(-315, -20), Vector2(-250, -95),
	]},
	{"name": "Forêt : le château", "map": "forest", "gates": [
		Vector2(-40, -240), Vector2(40, -225), Vector2(130, -235), Vector2(190, -290), Vector2(200, -370), Vector2(130, -420),
		Vector2(50, -400), Vector2(-10, -430), Vector2(-90, -400), Vector2(-120, -320),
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


static func map_of(c: int) -> String:
	return CIRCUITS[c].get("map", "savane")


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
