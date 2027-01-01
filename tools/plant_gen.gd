extends RefCounted
## Procedural plant meshes. Vertex colour: R ambient occlusion, G hue variation,
## B wind weight.

## Leaf quads inside the photo textures: stem point, tip point, half width (UV).
const FRONDS := [
	[Vector2(0.155, 0.235), Vector2(0.985, 0.26), 0.225],
	[Vector2(1.0, 0.795), Vector2(0.27, 0.77), 0.205],
	[Vector2(0.0, 0.50), Vector2(0.42, 0.49), 0.19],
]
## Composed acacia sprays, see spray_gen.gd.
const SPRAYS := [
	[Vector2(0.0, 0.25), Vector2(1.0, 0.25), 0.245],
	[Vector2(0.0, 0.75), Vector2(1.0, 0.75), 0.245],
]
const LEAVES := [
	[Vector2(0.170, 0.376), Vector2(0.038, 0.205), 0.062],
	[Vector2(0.300, 0.398), Vector2(0.186, 0.230), 0.058],
	[Vector2(0.497, 0.248), Vector2(0.368, 0.378), 0.056],
]

var rng := RandomNumberGenerator.new()
var noise := FastNoiseLite.new()


class Buf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var c := PackedColorArray()
	var i := PackedInt32Array()

	func add(p: Vector3, nor: Vector3, t: Vector2, col: Color) -> int:
		v.append(p)
		n.append(nor)
		uv.append(t)
		c.append(col)
		return v.size() - 1

	func commit(mesh: ArrayMesh, tangents: bool) -> void:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_COLOR] = c
		a[Mesh.ARRAY_INDEX] = i
		if tangents:
			var st := SurfaceTool.new()
			st.create_from_arrays(a)
			st.generate_tangents()
			a = st.commit_to_arrays()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)


func bezier(a: Vector3, b: Vector3, c: Vector3, steps: int, wobble: float) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for k in steps + 1:
		var t := k / float(steps)
		var p := a.lerp(b, t).lerp(b.lerp(c, t), t)
		if k > 0 and k < steps:
			p += Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * wobble
		pts.append(p)
	return pts


func tube(b: Buf, pts: PackedVector3Array, r0: float, r1: float, sides: int, gnarl: float, sway: float) -> void:
	var dir := (pts[1] - pts[0]).normalized()
	var side := dir.cross(Vector3.FORWARD if absf(dir.z) < 0.9 else Vector3.RIGHT).normalized()
	var length := 0.0
	var first := b.v.size()
	var around := maxf(1.0, roundf(TAU * r0 / 0.7))
	for k in pts.size():
		if k > 0:
			length += pts[k].distance_to(pts[k - 1])
		var d := (pts[mini(k + 1, pts.size() - 1)] - pts[maxi(k - 1, 0)]).normalized()
		side = (side - d * side.dot(d)).normalized()
		var up := d.cross(side)
		var r := lerpf(r0, r1, k / float(pts.size() - 1))
		for s in sides + 1:
			var ang := TAU * (s % sides) / sides
			var o := side * cos(ang) + up * sin(ang)
			var rr := r
			if gnarl > 0.0:
				# Root flare plus twisted lobes, like an old acacia trunk.
				var flare := exp(-maxf(pts[k].y, 0.0) / 0.4)
				var twist := ang * 3.0 + pts[k].y * 1.3
				rr *= 1.0 + gnarl * (0.16 * sin(twist) + 0.7 * flare * (0.55 + 0.45 * sin(ang * 5.0)))
				rr *= 1.0 + gnarl * 0.45 * noise.get_noise_3dv(pts[k] * 60.0 + o * 45.0)
			b.add(pts[k] + o * rr, o, Vector2(s / float(sides) * around, -length / 0.9),
				Color(0.9, 0.5, sway * smoothstep(1.0, 8.0, pts[k].y + length * 0.3)))
	var row := sides + 1
	for k in pts.size() - 1:
		for s in sides:
			var q := first + k * row + s
			b.i.append_array([q, q + row, q + 1, q + 1, q + row, q + row + 1])


## Textured quad (optionally folded along the midrib) growing from p along dir.
func leaf(b: Buf, p: Vector3, dir: Vector3, up: Vector3, length: float, tex: Array, nor: Vector3, col: Color, fold: float) -> void:
	var axis: Vector2 = tex[1] - tex[0]
	var perp := Vector2(-axis.y, axis.x).normalized() * float(tex[2])
	var side := dir.cross(up).normalized()
	var nup := side.cross(dir).normalized()
	var half := side * length * float(tex[2]) / axis.length()
	var tip := p + dir * length - nup * length * 0.12
	var lift := nup * half.length() * fold
	var f := b.v.size()
	b.add(p + half + lift, nor + side * fold * -0.6, tex[0] + perp, col)
	b.add(p - half + lift, nor + side * fold * 0.6, tex[0] - perp, col)
	b.add(tip + half + lift, nor + side * fold * -0.6, tex[1] + perp, col)
	b.add(tip - half + lift, nor + side * fold * 0.6, tex[1] - perp, col)
	if fold > 0.0:
		b.add(p, nor, tex[0], col)
		b.add(tip, nor, tex[1], col)
		b.i.append_array([f, f + 4, f + 2, f + 2, f + 4, f + 5, f + 4, f + 1, f + 5, f + 5, f + 1, f + 3])
	else:
		b.i.append_array([f, f + 1, f + 2, f + 2, f + 1, f + 3])


# --- Acacia -----------------------------------------------------------------

func _split(pads: Array, k: int) -> Array:
	var centres := []
	var start := rng.randf() * TAU
	var mid := Vector3.ZERO
	for p: Vector3 in pads:
		mid += p / pads.size()
	for j in k:
		centres.append(mid + Vector3(cos(start + TAU * j / k), 0, sin(start + TAU * j / k)))
	var groups := []
	for _it in 8:
		groups = []
		for j in k:
			groups.append([])
		for p: Vector3 in pads:
			var best := 0
			for j in k:
				if p.distance_squared_to(centres[j]) < p.distance_squared_to(centres[best]):
					best = j
			groups[best].append(p)
		for j in k:
			if groups[j].size() > 0:
				var s := Vector3.ZERO
				for p: Vector3 in groups[j]:
					s += p
				centres[j] = s / groups[j].size()
	return groups.filter(func(g: Array) -> bool: return g.size() > 0)


func _grow(out: Array, from: Vector3, dir: Vector3, pads: Array, depth: int, twig: float) -> void:
	var r0 := twig * pow(pads.size(), 0.55)
	if pads.size() == 1:
		var reach: float = from.distance_to(pads[0])
		out.append({"p": bezier(from, from + dir * reach * 0.45, pads[0], 4, reach * 0.02), "r0": r0, "r1": twig * 0.5, "d": depth})
		return
	var k := 2 if depth > 0 else (4 if pads.size() > 30 else 3)
	for g: Array in _split(pads, k):
		if g.size() == pads.size():
			_grow(out, from, dir, [g[0]], depth, twig)
			continue
		var c := Vector3.ZERO
		for p: Vector3 in g:
			c += p / g.size()
		var t := 0.5 if depth == 0 else 0.55
		var node := from.lerp(c - Vector3(0, 0.35, 0), t)
		var span := from.distance_to(node)
		var pts := bezier(from, from + (dir + (node - from).normalized()).normalized() * span * 0.5, node, 5, span * 0.035)
		var gr := twig * pow(g.size(), 0.55)
		out.append({"p": pts, "r0": minf(gr * 1.12, r0), "r1": gr, "d": depth})
		_grow(out, node, (node - pts[pts.size() - 2]).normalized(), g, depth + 1, twig)


## Returns one mesh per level of detail, bark on surface 0 and foliage on 1.
## given: places of the tufts, instead of a flat acacia crown. card: size of the sprays.
func acacia(tree_seed: int, h: float, radius: float, n_pads: int, trunk_ratio: float, given := [], card := 1.0) -> Array[ArrayMesh]:
	rng.seed = tree_seed
	noise.seed = tree_seed
	noise.frequency = 0.02
	var pads := []
	var phase := rng.randf() * TAU
	for k in n_pads:
		var ang := k * 2.39996 + rng.randf_range(-0.3, 0.3)
		var rr := radius * sqrt((k + 0.5) / n_pads) * (1.0 + 0.16 * sin(ang * 2.0 + phase))
		var y := h * (1.0 - 0.2 * pow(rr / radius, 2.0)) + rng.randf_range(-0.05, 0.03) * h
		if rng.randf() < 0.22:
			y -= h * rng.randf_range(0.07, 0.14)
		pads.append(Vector3(cos(ang) * rr, y, sin(ang) * rr))
	if given:
		pads = given
	var twig := 0.026 * pow(h / 7.0, 0.5)
	var top := Vector3(rng.randf_range(-0.09, 0.09) * h, h * trunk_ratio, rng.randf_range(-0.09, 0.09) * h)
	var trunk := bezier(Vector3(0, -0.4, 0), Vector3(-top.x * 0.8, top.y * 0.45, -top.z * 0.8), top, 9, 0.02)
	var branches := []
	_grow(branches, top, (top - trunk[trunk.size() - 2]).normalized(), pads, 0, twig)
	var r_top := twig * pow(n_pads, 0.55)

	var pad_r := radius / sqrt(n_pads) * 1.5
	# Given places make a round, bushy crown instead of flat tiers.
	var bushy := not given.is_empty()
	if bushy:
		pad_r *= 1.35
	var out: Array[ArrayMesh] = []
	# [cards per pad, card length, trunk sides, max branch depth, twigs per pad]
	for lod: Array in [[34, 0.95, 14, 99, 5], [12, 1.45, 7, 3, 0], [4, 2.1, 4, 3, 0], [1, 3.8, 4, 2, 0]]:
		rng.seed = tree_seed + 77
		var bark := Buf.new()
		var leaves := Buf.new()
		var far: bool = lod[2] == 4
		tube(bark, trunk if not far else PackedVector3Array([trunk[0], trunk[5], trunk[9]]), r_top * 1.25, r_top * 1.02, lod[2], 1.0 if not far else 0.0, 0.0)
		# Rounded end inside the fork, so the trunk never shows a flat cut.
		if not far:
			var d := (trunk[9] - trunk[8]).normalized()
			tube(bark, PackedVector3Array([trunk[9] - d * 0.02, trunk[9] + d * r_top * 0.55]), r_top * 1.02, r_top * 0.72, lod[2], 0.0, 0.0)
			tube(bark, PackedVector3Array([trunk[9] + d * r_top * 0.54, trunk[9] + d * r_top * 0.95]), r_top * 0.72, 0.01, lod[2], 0.0, 0.0)
		for br: Dictionary in branches:
			if br.d > lod[3]:
				continue
			var pts: PackedVector3Array = br.p
			var sides := clampi(int(lod[2]) - int(br.d) * 3, 3, 10)
			if far:
				pts = PackedVector3Array([pts[0], pts[pts.size() - 1]])
				sides = 3
			tube(bark, pts, br.r0, br.r1, sides, 0.0, 0.25)
		for pad_i in pads.size():
			var pad: Vector3 = pads[pad_i]
			var size := pad_r * rng.randf_range(0.85, 1.15)
			var hue := rng.randf()
			for _t in int(lod[4]):
				var a := rng.randf() * TAU
				var end := pad + Vector3(cos(a), rng.randf_range(0.05, 0.3), sin(a)) * size * 0.8
				tube(bark, bezier(pad, pad.lerp(end, 0.5) + Vector3(0, 0.06, 0), end, 2, 0.02), twig * 0.5, 0.004, 3, 0.0, 0.4)
			for c in int(lod[0]) + (1 if bushy and far else 0):
				var a := rng.randf() * TAU
				var rad := sqrt(rng.randf())
				var lift := rng.randf_range(-0.35, 1.0)
				var p := pad + Vector3(cos(a) * rad * size, lift * 0.3 * size * sqrt(1.0 - rad * rad * 0.8), sin(a) * rad * size)
				if far:
					p = pad + Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.1, 0.25), rng.randf_range(-0.5, 0.5)) * size
				var da := a + rng.randfn() * 0.8
				var dir := Vector3(cos(da), rng.randf_range(-0.25, 0.45), sin(da)).normalized()
				if bushy:
					p.y = pad.y + (rng.randf_range(-0.7, 0.7) if far else lift * 0.75 * sqrt(1.0 - rad * rad * 0.8)) * size
					dir = Vector3(cos(da), rng.randf_range(-0.5, 1.3), sin(da)).normalized()
				var length: float = lod[1] * card * rng.randf_range(0.7, 1.2) * (0.75 + 0.25 * h / 7.0)
				var up := (Vector3.UP + Vector3(rng.randfn(), 0, rng.randfn()) * (1.6 if bushy else 0.45)).normalized()
				var nor := (Vector3.UP * 0.75 + Vector3(p.x, 0, p.z) / radius * 0.8 + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 0.28).normalized()
				if far and not bushy and (pad_i + c) % 2:
					# Flat cards vanish when seen from the side: half of them stand up.
					up = Vector3(cos(da + PI / 2), 0.3, sin(da + PI / 2)).normalized()
				if bushy:
					nor = (Vector3(p.x, (p.y - h * 0.5) * radius / h * 1.6, p.z) / radius + Vector3(0, 0.45, 0) + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 0.2).normalized()
				var ao := clampf(0.42 + 0.5 * smoothstep(-0.35, 0.8, lift) + 0.2 * p.length() / (radius + h) + 0.05, 0.3, 1.0)
				leaf(leaves, p - dir * length * 0.4, dir, up, length, SPRAYS[rng.randi() % 2], nor, Color(ao, hue * 0.7 + rng.randf() * 0.3, 0.45 + 0.55 * rad), 0.0)
		var mesh := ArrayMesh.new()
		bark.commit(mesh, true)
		leaves.commit(mesh, false)
		out.append(mesh)
	return out


# --- Broad-leaf shrub --------------------------------------------------------

func shrub(shrub_seed: int, h: float, stems: int) -> Array[ArrayMesh]:
	var out: Array[ArrayMesh] = []
	# The last level keeps a few oversized leaves on bare stems.
	for lod in 3:
		rng.seed = shrub_seed
		var bark := Buf.new()
		var leaves := Buf.new()
		for s in stems:
			var a := s * 2.39996 + rng.randf_range(-0.4, 0.4)
			var spread := rng.randf_range(0.15, 0.75)
			var sh := h * rng.randf_range(0.65, 1.05) * (1.0 - spread * 0.35)
			var out_dir := Vector3(cos(a), 0, sin(a))
			var end := out_dir * spread * h * 0.85 + Vector3(0, sh, 0)
			var main := bezier(out_dir * 0.04 - Vector3(0, 0.08, 0), out_dir * spread * h * 0.3 + Vector3(0, sh * 0.6, 0), end, 7, 0.012)
			var twigs := [main]
			for t in 3:
				var from := main[2 + t + rng.randi() % 2]
				var ta := a + rng.randf_range(-1.6, 1.6)
				var tip := from + Vector3(cos(ta), rng.randf_range(0.5, 1.1), sin(ta)) * h * rng.randf_range(0.18, 0.32)
				twigs.append(bezier(from, from.lerp(tip, 0.5) + Vector3(cos(ta), -0.3, sin(ta)) * 0.04, tip, 5, 0.006))
			for ti in twigs.size():
				var pts: PackedVector3Array = twigs[ti]
				if lod < 2 or ti == 0:
					tube(bark, pts, 0.011 if ti == 0 else 0.006, 0.003, 4 if lod == 0 else 3, 0.0, 0.6)
				var count := 15 if ti == 0 else 11
				for l in count:
					var u := lerpf(0.22, 1.0, l / float(count - 1))
					var seg := u * (pts.size() - 1)
					var i0 := mini(int(seg), pts.size() - 2)
					var p := pts[i0].lerp(pts[i0 + 1], seg - i0)
					var axis := (pts[i0 + 1] - pts[i0]).normalized()
					var la := l * 2.4 + rng.randf_range(-0.4, 0.4)
					var dir := (Vector3(cos(la), 0, sin(la)) + axis * 0.7 + Vector3(0, 0.15, 0)).normalized()
					var tex: Array = LEAVES[rng.randi() % 3]
					var length := rng.randf_range(0.075, 0.125) * (1.15 - 0.35 * u) * (0.75 + 0.25 * h)
					var tint := rng.randf()
					if l % [1, 3, 8][lod] != 0:
						continue
					var face := (Vector3.UP + dir * 0.35).normalized()
					var nor := (face * 0.7 + Vector3(p.x, p.y * 0.3, p.z) / h * 0.7).normalized()
					var ao := clampf(0.35 + 0.45 * p.y / h + 0.35 * Vector2(p.x, p.z).length() / h, 0.3, 1.0)
					leaf(leaves, p, dir, face, length * [1.0, 1.75, 2.9][lod], tex, nor, Color(ao, tint, 0.3 + 0.7 * p.y / h), 0.28 if lod == 0 else 0.0)
		var mesh := ArrayMesh.new()
		bark.commit(mesh, true)
		leaves.commit(mesh, false)
		out.append(mesh)
	return out


# --- Grass -------------------------------------------------------------------

## Tuft of tapered blades. UV.y runs from root to tip, UV.x is a per-blade random.
func grass_tuft(tuft_seed: int, blades: int, segments: int, width: float, spread: float) -> ArrayMesh:
	rng.seed = tuft_seed
	var b := Buf.new()
	for _k in blades:
		var a := rng.randf() * TAU
		var root := Vector3(cos(a), 0, sin(a)) * spread * sqrt(rng.randf())
		var lean_a := a + rng.randfn() * 0.7
		var lean := Vector3(cos(lean_a), 0, sin(lean_a)) * rng.randf_range(0.08, 0.6)
		var hgt := rng.randf_range(0.35, 1.0)
		var face := lean_a + PI / 2.0 + rng.randfn() * 0.5
		var side := Vector3(cos(face), 0, sin(face)) * width * rng.randf_range(0.7, 1.3)
		var tone := rng.randf()
		var nor := (Vector3.UP + lean * 0.8).normalized()
		var first := b.v.size()
		for s in segments:
			var t := s / float(segments)
			var p := root + lean * hgt * t * t + Vector3(0, hgt * t, 0)
			var w := side * (1.0 - t * 0.55)
			b.add(p - w, nor, Vector2(tone, t), Color(1, 1, 1))
			b.add(p + w, nor, Vector2(tone, t), Color(1, 1, 1))
		b.add(root + lean * hgt + Vector3(0, hgt * 0.97, 0), nor, Vector2(tone, 1.0), Color(1, 1, 1))
		for s in segments - 1:
			var q := first + s * 2
			b.i.append_array([q, q + 1, q + 2, q + 2, q + 1, q + 3])
		var e := first + (segments - 1) * 2
		b.i.append_array([e, e + 1, e + 2])
	var mesh := ArrayMesh.new()
	b.commit(mesh, false)
	return mesh


## Leafy plant: folded pointed leaves arching from the centre. Same UVs as grass.
func herb(herb_seed: int, leaves: int, width: float) -> ArrayMesh:
	rng.seed = herb_seed
	var b := Buf.new()
	for k in leaves:
		var a := k * 2.39996 + rng.randf_range(-0.3, 0.3)
		var out_dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-out_dir.z, 0, out_dir.x)
		var reach := rng.randf_range(0.16, 0.42)
		var hgt := rng.randf_range(0.45, 1.0)
		var tone := rng.randf()
		var first := b.v.size()
		for s in 4:
			var t := s / 3.0
			var p := out_dir * reach * t * (0.4 + 0.6 * t) + Vector3(0, hgt * sin(t * 2.0) / sin(2.0) * (1.0 - 0.12 * t), 0)
			var w: float = width * [0.15, 1.0, 0.8, 0.0][s]
			for q in [-1.0, 1.0]:
				b.add(p + side * w * q, (Vector3.UP + side * q * 0.5 + out_dir * 0.3).normalized(), Vector2(tone, clampf(p.y, 0.05, 1.0)), Color.WHITE)
		for s in 3:
			var q := first + s * 2
			b.i.append_array([q, q + 1, q + 2, q + 2, q + 1, q + 3])
	var mesh := ArrayMesh.new()
	b.commit(mesh, false)
	return mesh


# --- Termite mound -------------------------------------------------------------

func termite_mound(mound_seed: int, h: float, radius: float) -> ArrayMesh:
	rng.seed = mound_seed
	noise.seed = mound_seed
	noise.frequency = 0.5
	var b := Buf.new()
	var rings := 34
	var sides := 64
	for k in rings + 1:
		var t := k / float(rings)
		for s in sides + 1:
			var a := TAU * (s % sides) / sides
			var d := Vector3(cos(a), 0, sin(a))
			var r := radius * (1.0 - t)
			var bump := noise.get_noise_3d(d.x * r * 1.3, t * 2.0, d.z * r * 1.3)
			var fine := noise.get_noise_3d(d.x * r * 7.0, 9.0, d.z * r * 7.0)
			var y := h * pow(smoothstep(0.0, 1.0, t), 0.8) * (1.0 + bump * 0.7) + fine * 0.13 * sin(t * PI)
			b.add(d * r * (1.0 + bump * 0.35 * (1.0 - t)) + Vector3(0, y - 0.12, 0), Vector3.UP, Vector2(a / TAU * 6.0, t * 3.0), Color(0.55 + 0.45 * smoothstep(0.0, 0.4, t), 0.5, 0))
	var row := sides + 1
	for k in rings:
		for s in sides:
			var q := k * row + s
			b.i.append_array([q, q + row, q + 1, q + 1, q + row, q + row + 1])
	# Smooth normals accumulated from the faces, seam vertices merged.
	var acc := PackedVector3Array()
	acc.resize(b.v.size())
	for f in range(0, b.i.size(), 3):
		var n := (b.v[b.i[f + 2]] - b.v[b.i[f]]).cross(b.v[b.i[f + 1]] - b.v[b.i[f]])
		for j in 3:
			acc[b.i[f + j]] += n
	for k in rings + 1:
		var m := acc[k * row] + acc[k * row + sides]
		acc[k * row] = m
		acc[k * row + sides] = m
	for j in acc.size():
		b.n[j] = acc[j].normalized() if acc[j].length() > 0.0 else Vector3.UP
	var mesh := ArrayMesh.new()
	b.commit(mesh, true)
	return mesh
