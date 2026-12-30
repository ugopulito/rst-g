extends RefCounted
## Composes acacia sprays (many small photo leaves along twigs) into one RGBA
## texture: two sprays, each on half of the image, stem on the left edge.

const PlantGen := preload("res://tools/plant_gen.gd")
const SIZE := 1024
const LEAF := Color(0.36, 0.40, 0.20)
const TWIG := Color(0.33, 0.25, 0.18)

var rng := RandomNumberGenerator.new()
var out: Image
var diff: Image
var alpha: Image


func build() -> ImageTexture:
	rng.seed = 5
	diff = Image.load_from_file("res://assets/maps/jacaranda_tree_leaves_diff.jpg")
	alpha = Image.load_from_file("res://assets/maps/jacaranda_tree_leaves_alpha.jpg")
	out = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	# Leaf colour everywhere, so filtered edges never pick up black.
	out.fill(Color(LEAF, 0.0))
	for half in 2:
		var y0 := half * SIZE / 2 + SIZE / 4.0
		var clip := Rect2i(4, half * SIZE / 2 + 4, SIZE - 8, SIZE / 2 - 8)
		var root := Vector2(6, y0)
		_line(root, Vector2(900, y0 + rng.randf_range(-40, 40)), 5.0, clip)
		for k in 17:
			var t := (k + 1.0) / 18.0
			var from := root.lerp(Vector2(900, y0), t)
			var side := 1.0 if k % 2 == 0 else -1.0
			var ang := side * rng.randf_range(0.6, 1.15)
			var reach := rng.randf_range(110, 215) * (1.0 - 0.35 * t)
			var tip := from + Vector2.from_angle(ang) * reach
			_line(from, tip, 2.5, clip)
			for l in 7:
				var p := from.lerp(tip, 0.25 + 0.75 * l / 6.0)
				_leaf(p, ang + (1.0 if l % 2 == 0 else -1.0) * rng.randf_range(0.5, 1.2), rng.randf_range(34, 58), clip)
		for l in 5:
			_leaf(Vector2(860, y0), rng.randf_range(-0.9, 0.9), rng.randf_range(40, 60), clip)
	out.generate_mipmaps()
	return ImageTexture.create_from_image(out)


func _line(a: Vector2, b: Vector2, w: float, clip: Rect2i) -> void:
	var n := int(a.distance_to(b))
	for k in n:
		var p := a.lerp(b, k / float(n))
		var r := maxf(w * (1.0 - 0.6 * k / n), 1.0)
		for j in range(-int(r), int(r) + 1):
			for i in range(-int(r), int(r) + 1):
				var q := Vector2i(int(p.x) + i, int(p.y) + j)
				if clip.has_point(q):
					out.set_pixelv(q, TWIG)


func _leaf(p: Vector2, ang: float, length: float, clip: Rect2i) -> void:
	var f: Array = PlantGen.FRONDS[rng.randi() % 3]
	var axis: Vector2 = f[1] - f[0]
	var perp := Vector2(-axis.y, axis.x).normalized()
	var ratio := float(f[2]) / axis.length()
	var dir := Vector2.from_angle(ang)
	var nor := Vector2(-dir.y, dir.x)
	var tone := rng.randf_range(0.8, 1.2)
	var r := int(length * 1.2)
	for j in range(-r, r + 1):
		for i in range(-r, r + 1):
			var u := Vector2(i, j).dot(dir) / length
			var v := Vector2(i, j).dot(nor) / length
			var q := Vector2i(int(p.x) + i, int(p.y) + j)
			if u < 0.0 or u > 1.0 or absf(v) > ratio or not clip.has_point(q):
				continue
			var uv: Vector2 = f[0] + axis * u + perp * v * axis.length()
			var s := Vector2i(clampi(int(uv.x * diff.get_width()), 0, diff.get_width() - 1), clampi(int(uv.y * diff.get_height()), 0, diff.get_height() - 1))
			var a := alpha.get_pixelv(s).r
			if a > 0.45:
				var c := diff.get_pixelv(s) * tone
				c.a = 1.0
				out.set_pixelv(q, c)
