class_name WorldData
extends Resource
## Baked world: written by tools/bake_world.gd, read at runtime.

## Samples per side of the height and mask maps, one per metre.
const SIZE := 1024
## World x/z of the first sample; the map is centred on the origin.
const ORIGIN := -511.5
## Floats stored per scattered item: x, y, z, yaw, scale, tilt x, tilt z, variant.
const STRIDE := 8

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
