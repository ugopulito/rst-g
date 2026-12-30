class_name WorldData
extends Resource
## Baked world: written by tools/bake_world.gd, read at runtime.

## Samples per side of the height and mask maps, one per metre.
const SIZE := 1024
## World x/z of the first sample; the map is centred on the origin.
const ORIGIN := -511.5
## Floats stored per scattered item: x, y, z, yaw, scale, tilt x, tilt z, variant.
const STRIDE := 8
## Closed circuit, in riding order; the start line is on the first point. Bake the
## world again after a change.
const LOOP: Array[Vector2] = [
	Vector2(2, -12), Vector2(50, -40), Vector2(108, -26), Vector2(152, 22), Vector2(128, 78), Vector2(74, 92),
	Vector2(22, 128), Vector2(-46, 122), Vector2(-112, 78), Vector2(-142, 14), Vector2(-112, -50), Vector2(-50, -62),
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


## Point of the circuit, t from 0 to 1 between control points k and k + 1.
static func loop_at(k: int, t: float) -> Vector2:
	var n := LOOP.size()
	return LOOP[posmod(k, n)].cubic_interpolate(LOOP[posmod(k + 1, n)], LOOP[posmod(k - 1, n)], LOOP[posmod(k + 2, n)], t)
