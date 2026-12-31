extends SceneTree
## Bakes terrain maps, item placement and procedural meshes to assets/generated.
## Run: godot --headless --path . -s tools/bake_world.gd

const PlantGen := preload("res://tools/plant_gen.gd")
const OUT := "res://assets/generated/"
const SEED := 4207
const SIZE := WorldData.SIZE
const ORIGIN := WorldData.ORIGIN

## Rocky hills: x, z, height, radius.
const KOPJES := [Vector4(-170, -150, 19, 52), Vector4(230, -70, 13, 38), Vector4(70, 270, 15, 44)]
## Waterhole centre and radius of its clearing.
const POND := Vector2(-74, -22)
const POND_CLEAR := 23.0
## Campsite, kept free of vegetation.
const CAMP := Vector2(-5.5, 19.0)
const TRAILS := [
	[Vector2(0, 30), Vector2(-15, -40), Vector2(-70, -95), Vector2(-130, -120)],
	[Vector2(-15, -40), Vector2(60, -75), Vector2(140, -60), Vector2(200, -60)],
	[Vector2(0, 30), Vector2(20, 110), Vector2(50, 190), Vector2(65, 230)],
	[Vector2(-15, -40), Vector2(-38, -34), Vector2(-60, -26)],
]
## Obstacles of each circuit, repeated along the lap (metres): period, ramp (start,
## lip, foot, height), hump (start, end, height), whoops (start, end, height).
const PROFILES := [
	{"period": 118.0, "ramp": [40.0, 50.0, 54.0, 1.55], "hump": [62.0, 74.0, 0.9], "whoops": [84.0, 112.0, 0.30]},
	{"period": 164.0, "ramp": [50.0, 62.0, 67.0, 1.8], "hump": [85.0, 103.0, 1.1], "whoops": [125.0, 146.0, 0.25]},
	{"period": 84.0, "ramp": [22.0, 29.0, 33.0, 0.9], "hump": [40.0, 49.0, 0.6], "whoops": [58.0, 79.0, 0.32]},
	{"period": 190.0, "ramp": [60.0, 73.0, 79.0, 1.9], "hump": [100.0, 122.0, 1.3], "whoops": [145.0, 173.0, 0.28]},
]
## Half width of the circuit, then of its shoulders.
const LOOP_WIDTH := Vector2(2.3, 5.5)
## Acacia variants: seed, height, crown radius, pads, trunk ratio.
const ACACIAS := [
	[11, 7.6, 6.6, 54, 0.26], [23, 8.6, 7.4, 62, 0.30], [35, 6.6, 6.0, 46, 0.20],
	[47, 4.6, 3.5, 26, 0.24], [59, 2.9, 1.9, 13, 0.30],
]
## Outer terrain ring: half extent and cell size in metres.
## Scanned models: triangle budget per level of detail.
const MODELS := {
	"namaqualand_boulder_03": [4500, 500],
	"namaqualand_boulder_04": [4500, 500],
	"namaqualand_boulder_06": [3000, 400],
	"dead_tree_trunk_02": [6000, 1000],
}
const OUTER_HALF := 4096.0
const OUTER_CELL := 64.0

var n_hill := _noise(1, 1.0 / 320.0, 3)
var n_mid := _noise(2, 1.0 / 70.0, 3)
var n_small := _noise(3, 1.0 / 9.0, 2)
var n_grove := _noise(4, 1.0 / 105.0, 2)
var n_patch := _noise(5, 1.0 / 26.0, 3)
var n_range := _noise(6, 1.0 / 1700.0, 3)
var rng := RandomNumberGenerator.new()
var rows_h: Array[PackedFloat32Array] = []
var rows_m: Array[PackedByteArray] = []
var data := WorldData.new()
var shade := PackedFloat32Array()
var pond_level := 0.0
## Distance to the nearest circuit, distance run along it and its index, per map sample.
var loop_dist := PackedFloat32Array()
var loop_run := PackedFloat32Array()
var loop_id := PackedByteArray()
var loop_length := PackedFloat32Array()
var rows_w: Array[PackedByteArray] = []
var n_gully := _noise(7, 1.0 / 150.0, 2)
var n_wet := _noise(8, 1.0 / 60.0, 2)


func _noise(s: int, freq: float, oct: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = SEED + s
	n.frequency = freq
	n.fractal_octaves = oct
	return n


func river_dist(x: float, z: float) -> float:
	return absf(z - (75.0 + 42.0 * sin(x / 95.0) + 17.0 * sin(x / 37.0 + 1.0))) * 0.85


func trail_dist(x: float, z: float) -> float:
	var p := Vector2(x, z) + Vector2(n_mid.get_noise_2d(x, z), n_mid.get_noise_2d(z + 500.0, x)) * 14.0
	var best := 1e6
	for t: Array in TRAILS:
		for k in t.size() - 1:
			best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, t[k], t[k + 1])))
	return best


## Splats the circuits into the distance fields, half a metre at a time.
func _trace_loop() -> void:
	loop_dist.resize(SIZE * SIZE)
	loop_dist.fill(99.0)
	loop_run.resize(SIZE * SIZE)
	loop_id.resize(SIZE * SIZE)
	for c in WorldData.CIRCUITS.size():
		if WorldData.map_of(c) != "savane":
			continue
		var gates: Array = WorldData.CIRCUITS[c].gates
		var n := gates.size()
		var last: Vector2 = gates[0]
		var length := 0.0
		for k in n:
			var steps := int(gates[k].distance_to(gates[(k + 1) % n]) * 1.6)
			for t in steps:
				var p := WorldData.loop_at(k, t / float(steps), c)
				length += p.distance_to(last)
				last = p
				for j in range(int(p.y - ORIGIN) - 22, int(p.y - ORIGIN) + 23):
					for i in range(int(p.x - ORIGIN) - 22, int(p.x - ORIGIN) + 23):
						var d := p.distance_to(Vector2(i + ORIGIN, j + ORIGIN))
						if d < loop_dist[j * SIZE + i]:
							loop_dist[j * SIZE + i] = d
							loop_run[j * SIZE + i] = length
							loop_id[j * SIZE + i] = c
		loop_length.append(length)


func circuit(x: float, z: float) -> float:
	return loop_dist[_sample(x, z)]


func _sample(x: float, z: float) -> int:
	return clampi(roundi(z - ORIGIN), 0, SIZE - 1) * SIZE + clampi(roundi(x - ORIGIN), 0, SIZE - 1)


## Jumps, whoops and rollers along circuit c.
func circuit_profile(run: float, c: int) -> float:
	var f: Dictionary = PROFILES[c]
	var period: float = f.period
	if c > 0:
		# A whole number of periods, so that nothing is cut at the line.
		run *= roundf(loop_length[c] / period) * period / loop_length[c]
	var lap := fposmod(run, period)
	var ramp: Array = f.ramp
	var hump: Array = f.hump
	var whoops: Array = f.whoops
	if lap > ramp[0] and lap < ramp[1]:
		return ramp[3] * smoothstep(ramp[0], ramp[1], lap)
	if lap >= ramp[1] and lap < ramp[2]:
		return ramp[3] * (1.0 - smoothstep(ramp[1], ramp[2], lap))
	if lap > hump[0] and lap < hump[1]:
		return hump[2] * sin((lap - hump[0]) / (hump[1] - hump[0]) * PI)
	if lap > whoops[0] and lap < whoops[1]:
		return whoops[2] * (0.5 - 0.5 * cos((lap - whoops[0]) / 7.0 * TAU))
	return 0.0


func kopje(x: float, z: float) -> float:
	var h := 0.0
	for k: Vector4 in KOPJES:
		var d := Vector2(x - k.x, z - k.y).length() / k.w
		if d < 1.6:
			var f := exp(-d * d * 2.2)
			h += k.z * f * (0.85 + 0.6 * n_mid.get_noise_2d(x * 1.6, z * 1.6))
	return h


## Waterhole basin: the plain is levelled around it, then dug.
func height(x: float, z: float) -> float:
	var h := raw_height(x, z)
	var d := POND.distance_to(Vector2(x, z))
	if d < 62.0:
		d += n_mid.get_noise_2d(x * 2.2, z * 2.2) * 9.0
		h = lerpf(pond_level + 0.45 + n_small.get_noise_2d(x, z) * 0.12, h, smoothstep(20.0, 52.0, d))
		h -= 1.9 * (1.0 - smoothstep(3.0, 21.0, d))
	return h


func raw_height(x: float, z: float) -> float:
	var h := n_hill.get_noise_2d(x, z) * 17.0 + n_mid.get_noise_2d(x, z) * 2.6 + n_small.get_noise_2d(x, z) * 0.16
	h += kopje(x, z)
	# Erosion gullies, dry and steep.
	var g := 1.0 - absf(n_gully.get_noise_2d(x, z)) * 2.0
	h -= smoothstep(5.0, 21.0, circuit(x, z)) * 3.4 * smoothstep(0.86, 0.985, g) * smoothstep(0.05, 0.3, n_wet.get_noise_2d(z * 0.6, x * 0.6) + 0.12)
	var r := river_dist(x, z)
	h -= 2.3 * (1.0 - smoothstep(4.0, 15.0, r + n_small.get_noise_2d(x, z) * 2.5))
	var far := Vector2(x, z).length()
	if far > 700.0:
		var ridge := 1.0 - absf(n_range.get_noise_2d(x, z)) * 1.6
		h += smoothstep(1100.0, 3300.0, far) * (35.0 + 170.0 * maxf(ridge, 0.0) * maxf(ridge, 0.0)) * (0.55 + 0.9 * maxf(n_hill.get_noise_2d(x * 0.12, z * 0.12) + 0.3, 0.0))
	return h


func _row(j: int) -> void:
	var hr := PackedFloat32Array()
	var mr := PackedByteArray()
	var wr := PackedByteArray()
	wr.resize(SIZE)
	hr.resize(SIZE)
	mr.resize(SIZE * 4)
	var z := ORIGIN + j
	for i in SIZE:
		var x := ORIGIN + i
		hr[i] = height(x, z)
		var ld := loop_dist[j * SIZE + i]
		var on_loop := 1.0 - smoothstep(LOOP_WIDTH.x, LOOP_WIDTH.y, ld)
		var wet := 0.0
		if ld < 9.0:
			var bump := circuit_profile(loop_run[j * SIZE + i], loop_id[j * SIZE + i])
			# Mud where the ground stays damp, never on the take-offs.
			wet = smoothstep(-0.05, 0.22, n_wet.get_noise_2d(x, z)) * (1.0 - smoothstep(1.4, 4.2, ld)) * smoothstep(0.0, 0.5, 0.6 - bump)
			hr[i] += bump * (1.0 - smoothstep(2.2, 5.0, ld)) + 0.35 * smoothstep(2.4, 3.6, ld) * (1.0 - smoothstep(3.6, 6.5, ld)) - 0.18 * wet
		var trail := maxf(1.0 - smoothstep(0.9, 2.6, trail_dist(x, z)), on_loop)
		var sand := 1.0 - smoothstep(4.0, 9.0, river_dist(x, z) + n_small.get_noise_2d(x, z) * 3.0)
		var bare := smoothstep(0.17, 0.46, n_patch.get_noise_2d(x, z) + 0.25 * n_small.get_noise_2d(x, z))
		var rocky := smoothstep(3.0, 9.0, kopje(x, z))
		var grass := (1.0 - bare * 0.93) * (1.0 - trail) * (1.0 - sand * 0.96) * (1.0 - rocky * 0.6)
		# Bare trampled mud on the shore, lush grass a little further out.
		var above := hr[i] - pond_level
		var pd := POND.distance_to(Vector2(x, z))
		var shore := (1.0 - smoothstep(0.12, 0.42, above + n_small.get_noise_2d(x, z) * 0.15)) * (1.0 - smoothstep(24.0, 32.0, pd))
		sand = maxf(sand, shore)
		grass = lerpf(grass, 1.0, (1.0 - smoothstep(26.0, 36.0, pd)) * 0.7) * (1.0 - shore) * smoothstep(1.6, 3.2, CAMP.distance_to(Vector2(x, z)))
		wet = maxf(wet, shore * 0.9)
		wet = maxf(wet, (1.0 - smoothstep(2.0, 7.0, river_dist(x, z))) * smoothstep(0.0, 0.25, n_wet.get_noise_2d(x * 1.7, z * 1.7)))
		wr[i] = int(255.0 * clampf(wet, 0.0, 1.0))
		mr[i * 4] = int(255.0 * clampf(grass * (0.75 + 0.5 * n_mid.get_noise_2d(z, x)), 0, 1))
		mr[i * 4 + 1] = int(255.0 * clampf(maxf(bare, rocky * 0.7), 0, 1))
		mr[i * 4 + 3] = int(255.0 * maxf(trail * 0.85, sand))
	rows_h[j] = hr
	rows_m[j] = mr
	rows_w[j] = wr


func _initialize() -> void:
	var t0 := Time.get_ticks_msec()
	rng.seed = SEED
	_trace_loop()
	pond_level = raw_height(POND.x, POND.y)
	data.pond = Vector4(POND.x, pond_level, POND.y, POND_CLEAR)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_bake_maps()
	print("maps ", Time.get_ticks_msec() - t0, " ms")
	_scatter()
	print("scatter ", Time.get_ticks_msec() - t0, " ms")
	_apply_shade()
	ResourceSaver.save(data, OUT + "world.res", ResourceSaver.FLAG_COMPRESS)
	_bake_meshes()
	print("done ", Time.get_ticks_msec() - t0, " ms")
	quit()


func _bake_maps() -> void:
	rows_h.resize(SIZE)
	rows_m.resize(SIZE)
	rows_w.resize(SIZE)
	print("circuits ", loop_length, " m")
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(_row, SIZE))
	var hb := PackedByteArray()
	var mb := PackedByteArray()
	var wb := PackedByteArray()
	for j in SIZE:
		hb.append_array(rows_h[j].to_byte_array())
		mb.append_array(rows_m[j])
		wb.append_array(rows_w[j])
	data.height = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RF, hb)
	data.mask = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, mb)
	data.mud = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_R8, wb)
	shade.resize(SIZE * SIZE)


func _mask(x: float, z: float) -> Color:
	return data.mask.get_pixel(clampi(roundi(x - ORIGIN), 0, SIZE - 1), clampi(roundi(z - ORIGIN), 0, SIZE - 1))


func _put(kind: String, x: float, z: float, scale: float, variant: int, sink := 0.0, tilt := 0.0) -> void:
	if POND.distance_to(Vector2(x, z)) < POND_CLEAR and kind != "stone" or CAMP.distance_to(Vector2(x, z)) < 4.0:
		return
	if circuit(x, z) < {"stone": 0.0, "branch": 3.0, "bush": 4.0}.get(kind, 5.0) and maxf(absf(x), absf(z)) < 510.0:
		if loop_id[_sample(x, z)] > 0:
			# Same draws as a placed item: a new circuit leaves the rest of the world alone.
			rng.randf()
			rng.randfn()
			rng.randfn()
		return
	var y := data.height_at(x, z) if maxf(absf(x), absf(z)) < 510.0 else height(x, z)
	# Fetch, append, store back: packed arrays are values in dictionaries.
	var a: PackedFloat32Array = data.items.get(kind, PackedFloat32Array())
	data.items.erase(kind)
	a.append_array([x, y - sink, z, rng.randf() * TAU, scale, rng.randfn() * tilt, rng.randfn() * tilt, variant])
	data.items[kind] = a


func _splat_shade(x: float, z: float, r: float) -> void:
	for j in range(maxi(0, int(z - r - ORIGIN)), mini(SIZE, int(z + r - ORIGIN) + 1)):
		for i in range(maxi(0, int(x - r - ORIGIN)), mini(SIZE, int(x + r - ORIGIN) + 1)):
			var d := Vector2(i + ORIGIN - x, j + ORIGIN - z).length() / r
			var k := j * SIZE + i
			shade[k] = 1.0 - (1.0 - shade[k]) * (1.0 - 0.75 * (1.0 - smoothstep(0.25, 1.0, d)))


func _scatter() -> void:
	var trees: Array[Vector3] = []
	var grid := {}
	var try_tree := func(x: float, z: float, variant: int, scale: float) -> bool:
		var r: float = ACACIAS[variant][2] * scale
		if POND.distance_to(Vector2(x, z)) < POND_CLEAR + 3.0 or CAMP.distance_to(Vector2(x, z)) < 6.0 or circuit(x, z) < 5.5 and loop_id[_sample(x, z)] == 0:
			return false
		var cell := Vector2i(floori(x / 16.0), floori(z / 16.0))
		for dz in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				for o: Vector3 in grid.get(cell + Vector2i(dx, dz), []):
					if Vector2(o.x - x, o.y - z).length() < (o.z + r) * 0.56:
						return false
		grid.get_or_add(cell, []).append(Vector3(x, z, r))
		trees.append(Vector3(x, z, r))
		_put("acacia", x, z, scale, variant, 0.0, 0.03)
		if circuit(x, z) >= 5.0:
			_splat_shade(x, z, r * 1.15)
		return true
	# Framing trees around the starting clearing.
	for t: Array in [[7.5, 12.0, 1, 1.0], [-15.0, 14.0, 0, 1.1], [-20.0, 1.0, 2, 1.1], [-9.0, -17.0, 3, 0.9], [22.0, -4.0, 3, 1.0], [6.0, -22.0, 4, 1.1]]:
		try_tree.call(t[0], t[1], t[2], t[3])
	# Gallery forest: tall trees and thickets on both banks of the riverbed.
	for _k in 9000:
		var x := rng.randf_range(-505, 505)
		var z := rng.randf_range(-505, 505)
		var bank := river_dist(x, z)
		if bank < 8.5 or bank > 30.0 or trail_dist(x, z) < 4.0 or rng.randf() < (bank - 8.0) / 26.0:
			continue
		try_tree.call(x, z, [0, 1, 1, 3, 4][rng.randi() % 5], rng.randf_range(0.95, 1.4))
	# Large crowns first, then the smaller trees in the gaps.
	for pass_id in 2:
		for _k in 15000:
			var x := rng.randf_range(-508, 508)
			var z := rng.randf_range(-508, 508)
			var grove := smoothstep(-0.16, 0.14, n_grove.get_noise_2d(x, z))
			if rng.randf() > (0.02 + 0.98 * grove if pass_id == 0 else 0.05 + 0.3 * grove):
				continue
			if trail_dist(x, z) < 3.5 or river_dist(x, z) < 11.0 or kopje(x, z) > 6.0:
				continue
			if Vector2(x, z - 6.0).length() < (24.0 if pass_id == 0 else 12.0):
				continue
			var variant := rng.randi() % 3 if pass_id == 0 else 3 + rng.randi() % 2
			try_tree.call(x, z, variant, rng.randf_range(0.8, 1.2))
	print("trees ", trees.size())

	# Distant woodland, lowest level of detail only.
	for _k in 26000:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf_range(0.18, 1.0)) * 1250.0
		var x := cos(a) * d
		var z := sin(a) * d
		if maxf(absf(x), absf(z)) < 514.0 or rng.randf() > smoothstep(-0.2, 0.2, n_grove.get_noise_2d(x, z)) * 0.8:
			continue
		_put("acacia_far", x, z, rng.randf_range(0.9, 1.35), rng.randi() % 3)

	for _k in 46000:
		var x := rng.randf_range(-505, 505)
		var z := rng.randf_range(-505, 505)
		var damp := 1.0 - smoothstep(9.0, 26.0, river_dist(x, z))
		var clump := n_patch.get_noise_2d(x * 1.7 + 900.0, z * 1.7)
		if clump < 0.12 - 0.45 * damp or trail_dist(x, z) < 2.2 or river_dist(x, z) < 6.0 or rng.randf() > 0.55:
			continue
		_put("shrub", x, z, rng.randf_range(0.65, 1.35), rng.randi() % 3, 0.0, 0.05)
		_splat_shade(x, z, 1.6)
	for s: Vector2 in [Vector2(-4.6, 9.6), Vector2(-3.4, 8.2), Vector2(-6.0, 7.6), Vector2(1.2, 7.8), Vector2(2.1, 7.2)]:
		_put("shrub", s.x, s.y, rng.randf_range(0.9, 1.2), rng.randi() % 3)
	for _k in 30000:
		var x := rng.randf_range(-505, 505)
		var z := rng.randf_range(-505, 505)
		if _mask(x, z).a > 0.2 or rng.randf() > 0.25 + n_patch.get_noise_2d(x + 300.0, z) * 1.2:
			continue
		_put("bush", x, z, rng.randf_range(0.8, 1.7), rng.randi() % 5, 0.02, 0.08)

	# Termite mounds, away from crowns, one inside the starting view.
	_put("termite", 3.5, -9.0, 1.0, 0)
	var mounds := 0
	while mounds < 45:
		var x := rng.randf_range(-480, 480)
		var z := rng.randf_range(-480, 480)
		if n_grove.get_noise_2d(x, z) > 0.0 or trail_dist(x, z) < 6.0 or river_dist(x, z) < 16.0 or kopje(x, z) > 1.0:
			continue
		_put("termite", x, z, rng.randf_range(0.6, 1.3), rng.randi() % 3)
		mounds += 1

	# Rocks: stacked on the kopjes, a few lone boulders in the plain.
	for k: Vector4 in KOPJES:
		for _r in int(k.w * 0.45):
			var a := rng.randf() * TAU
			var d := k.w * 0.75 * sqrt(rng.randf())
			var big := rng.randf_range(2.2, 4.4)
			_put("boulder", k.x + cos(a) * d, k.y + sin(a) * d, big, rng.randi() % 2, 0.35 * big, 0.2)
		for _r in int(k.w * 4.0):
			var a := rng.randf() * TAU
			var d := k.w * 1.15 * sqrt(rng.randf())
			var s := rng.randf_range(0.5, 1.0) * (2.2 if rng.randf() < 0.25 else 1.0)
			_put("boulder", k.x + cos(a) * d, k.y + sin(a) * d, s, rng.randi() % 3, 0.3 * s, 0.25)
	for _k in 260:
		var x := rng.randf_range(-500, 500)
		var z := rng.randf_range(-500, 500)
		if trail_dist(x, z) > 3.0 and Vector2(x, z).length() > 14.0:
			var s := rng.randf_range(0.3, 1.1)
			_put("boulder", x, z, s, rng.randi() % 3, 0.25 * s, 0.2)
	for _k in 60000:
		var x := rng.randf_range(-500, 500)
		var z := rng.randf_range(-500, 500)
		var m := _mask(x, z)
		if rng.randf() < maxf(m.g, m.a * 0.6) * 0.5:
			_put("stone", x, z, rng.randf_range(0.6, 2.4), rng.randi() % 5, 0.01, 0.3)
	for t in trees:
		for _b in rng.randi_range(0, 4):
			var a := rng.randf() * TAU
			var d := t.z * rng.randf_range(0.25, 0.95)
			_put("branch", t.x + cos(a) * d, t.y + sin(a) * d, rng.randf_range(0.8, 1.7), rng.randi() % 3, 0.0, 0.05)
	for _k in 26:
		var x := rng.randf_range(-450, 450)
		var z := rng.randf_range(-450, 450)
		if trail_dist(x, z) > 4.0 and river_dist(x, z) > 9.0 and Vector2(x, z).length() > 18.0:
			_put("log", x, z, rng.randf_range(0.8, 1.3), 0, 0.12, 0.03)
	_put("log", -6.5, -5.5, 1.0, 0, 0.12)
	for kind: String in data.items:
		print("  ", kind, " ", data.items[kind].size() / WorldData.STRIDE)


func _apply_shade() -> void:
	var b := data.mask.get_data()
	for k in SIZE * SIZE:
		b[k * 4 + 2] = int(shade[k] * 255.0)
	data.mask = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, b)


func _save(mesh: Mesh, file: String) -> void:
	ResourceSaver.save(mesh, OUT + file + ".res", ResourceSaver.FLAG_COMPRESS)


func _bake_meshes() -> void:
	var gen := PlantGen.new()
	ResourceSaver.save(preload("res://tools/spray_gen.gd").new().build(), OUT + "acacia_spray.res", ResourceSaver.FLAG_COMPRESS)
	for v in ACACIAS.size():
		var p: Array = ACACIAS[v]
		var lods := gen.acacia(p[0], p[1], p[2], p[3], p[4])
		var tris := []
		for l in lods.size():
			_save(lods[l], "acacia_%d_lod%d" % [v, l])
			tris.append((lods[l].surface_get_array_index_len(0) + lods[l].surface_get_array_index_len(1)) / 3)
		print("  acacia ", v, " tris ", tris)
	for v in 3:
		var lods := gen.shrub(100 + v, [1.5, 1.15, 1.9][v], [13, 10, 16][v])
		for l in 3:
			_save(lods[l], "shrub_%d_lod%d" % [v, l])
		print("  shrub ", v, " tris ", (lods[0].surface_get_array_index_len(0) + lods[0].surface_get_array_index_len(1)) / 3)
		_save(gen.termite_mound(200 + v, [1.0, 1.7, 0.8][v], [2.7, 1.9, 2.2][v]), "termite_%d" % v)
	_save(gen.grass_tuft(1, 17, 3, 0.0054, 0.22), "grass_lod0")
	_save(gen.grass_tuft(2, 12, 2, 0.015, 0.36), "grass_lod1")
	_save(gen.grass_tuft(3, 9, 1, 0.034, 0.65), "grass_lod2")
	_save(gen.herb(4, 18, 0.017), "herb")
	_save(gen.herb(5, 8, 0.040), "herb_far")
	_save(_outer_mesh(), "outer_terrain")
	for id: String in MODELS:
		for l in 2:
			_save(_simplify(id, MODELS[id][l]), "%s_lod%d" % [id, l])


## Scan reduced to about `target` triangles, recentred on its base. The normal
## map keeps the fine relief.
func _simplify(id: String, target: int) -> ArrayMesh:
	var scene: Node = (load("res://assets/models/%s/%s.gltf" % [id, id]) as PackedScene).instantiate()
	var mi: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
	var a := mi.mesh.surface_get_arrays(0)
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a)
	im.generate_lods(180.0, 0.0, [])
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	for l in im.get_surface_lod_count(0):
		var c := im.get_surface_lod_indices(0, l)
		if absi(c.size() / 3 - target) < absi(idx.size() / 3 - target):
			idx = c
	var basis := mi.transform.basis
	var box := Transform3D(basis, Vector3.ZERO) * mi.mesh.get_aabb()
	var base := Vector3(box.get_center().x, box.position.y, box.get_center().z)
	var b := PlantGen.Buf.new()
	var remap := {}
	for i in idx:
		if not remap.has(i):
			remap[i] = b.add(basis * a[Mesh.ARRAY_VERTEX][i] - base, (basis * a[Mesh.ARRAY_NORMAL][i]).normalized(), a[Mesh.ARRAY_TEX_UV][i], Color(1, 0.5, 0))
		b.i.append(remap[i])
	scene.free()
	print("  ", id, " ", idx.size() / 3, " tris")
	var mesh := ArrayMesh.new()
	b.commit(mesh, true)
	return mesh


## Coarse terrain around the playable square; sunk below it to avoid overlap.
func _outer_mesh() -> ArrayMesh:
	var b := PlantGen.Buf.new()
	var n := int(OUTER_HALF * 2.0 / OUTER_CELL)
	for j in n + 1:
		for i in n + 1:
			var x := -OUTER_HALF + i * OUTER_CELL
			var z := -OUTER_HALF + j * OUTER_CELL
			var e := OUTER_CELL
			var nor := Vector3(height(x - e, z) - height(x + e, z), 2.0 * e, height(x, z - e) - height(x, z + e)).normalized()
			var edge := maxf(absf(x), absf(z))
			b.add(Vector3(x, height(x, z) - (12.0 if edge < 500.0 else 0.25 if edge < 520.0 else 0.0), z), nor, Vector2(x, z), Color(1, 1, 1))
	for j in n:
		for i in n:
			var q := j * (n + 1) + i
			if maxf(absf(-OUTER_HALF + (i + 0.5) * OUTER_CELL), absf(-OUTER_HALF + (j + 0.5) * OUTER_CELL)) < 440.0:
				continue
			b.i.append_array([q, q + 1, q + n + 1, q + n + 1, q + 1, q + n + 2])
	var mesh := ArrayMesh.new()
	b.commit(mesh, false)
	return mesh
