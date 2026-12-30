class_name GroundDeform
extends MeshInstance3D
## Ruts left by the wheels. A height offset map wraps around a moving window; the
## pages that leave it are kept in memory, so tracks last for the whole session.
## This node is also the dense patch of ground that shows them in relief.

## Same values in shaders/deform.gdshaderinc.
const CELL := 0.05
const TEXELS := 1536
const PAGE := 128
const PAGES := TEXELS / PAGE
const WINDOW := TEXELS * CELL
## Height stored in R: 0.5 is untouched ground, the full range is twice this.
const DEPTH := 0.25
const PATCH := 13.0
## Seconds between two uploads of the map.
const UPLOAD_STEP := 0.03

var _image := Image.create(TEXELS, TEXELS, false, Image.FORMAT_RG8)
var _texture: ImageTexture
var _centre := Vector2i(1 << 20, 0)
var _loaded := {}
var _touched := {}
var _saved := {}
var _changed := false
var _sent := 0
var _data: WorldData
var _users: Array[ShaderMaterial] = []


func build(data: WorldData, ground: ShaderMaterial, users: Array[ShaderMaterial]) -> void:
	_data = data
	_image.fill(Color(0.5, 0, 0))
	_texture = ImageTexture.create_from_image(_image)
	mesh = _patch_mesh()
	material_override = ground.duplicate()
	(material_override as ShaderMaterial).set_shader_parameter("patch_mesh", true)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-PATCH, -80, -PATCH), Vector3(PATCH * 2, 160, PATCH * 2))
	_users = users.duplicate()
	_users.append(ground)
	_users.append(material_override)
	for m in _users:
		m.set_shader_parameter("deform_map", _texture)


## Keeps the window and the patch around the camera, then uploads the changes.
func follow(p: Vector3) -> void:
	var page := Vector2i((Vector2(p.x, p.z) / (PAGE * CELL)).floor())
	if page != _centre:
		_centre = page
		_shift()
	var snapped_to := Vector3(roundf(p.x / CELL) * CELL, 0, roundf(p.z / CELL) * CELL)
	if position != snapped_to:
		position = snapped_to
		# The ground stays still under the moving mesh, see GrassField.follow().
		RenderingServer.instance_teleport(get_instance())
	for m in _users:
		m.set_shader_parameter("patch_centre", Vector2(position.x, position.z))
	if _changed and Time.get_ticks_msec() - _sent >= UPLOAD_STEP * 1000.0:
		_changed = false
		_sent = Time.get_ticks_msec()
		_texture.update(_image)


func _shift() -> void:
	var size := Vector2i(PAGE, PAGE)
	for j in range(-PAGES / 2, PAGES / 2):
		for i in range(-PAGES / 2, PAGES / 2):
			var page := _centre + Vector2i(i, j)
			var slot := Vector2i(posmod(page.x, PAGES), posmod(page.y, PAGES))
			var old: Variant = _loaded.get(slot)
			if old == page:
				continue
			if old != null and _touched.erase(old):
				_saved[old] = _image.get_region(Rect2i(slot * PAGE, size))
			_loaded[slot] = page
			if _saved.has(page):
				_image.blit_rect(_saved[page], Rect2i(Vector2i.ZERO, size), slot * PAGE)
				_touched[page] = true
			else:
				_image.fill_rect(Rect2i(slot * PAGE, size), Color(0.5, 0, 0))
			_changed = true


func _inside(x: float, z: float) -> bool:
	var page := Vector2i((Vector2(x, z) / (PAGE * CELL)).floor())
	return _loaded.get(Vector2i(posmod(page.x, PAGES), posmod(page.y, PAGES))) == page


## Height offset in metres.
func offset_at(x: float, z: float) -> float:
	if not _inside(x, z):
		return 0.0
	return (_image.get_pixel(posmod(floori(x / CELL), TEXELS), posmod(floori(z / CELL), TEXELS)).r - 0.5) * 2.0 * DEPTH


func softness(x: float, z: float) -> float:
	return _data.mud.get_pixel(clampi(roundi(x - WorldData.ORIGIN), 0, WorldData.SIZE - 1), clampi(roundi(z - WorldData.ORIGIN), 0, WorldData.SIZE - 1)).r


## One wheel rolling from a to b. bite: 0 light pass, 1 spinning or locked wheel.
func roll(a: Vector2, b: Vector2, width: float, bite: float) -> void:
	if a.distance_squared_to(b) > 9.0 or not _inside(b.x, b.y) or not _inside(a.x, a.y):
		return
	var soft := softness(b.x, b.y)
	var depth := lerpf(0.014, 0.09, soft) * (1.0 + 0.7 * bite)
	var reach := width * 2.6
	var lo := Vector2i(((a.min(b) - Vector2.ONE * reach) / CELL).floor())
	var hi := Vector2i(((a.max(b) + Vector2.ONE * reach) / CELL).ceil())
	var pull := lerpf(0.35, 0.6, bite)
	for j in range(lo.y, hi.y + 1):
		for i in range(lo.x, hi.x + 1):
			var p := Vector2(i + 0.5, j + 0.5) * CELL
			var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) / width
			if d > 2.6:
				continue
			var x := posmod(i, TEXELS)
			var y := posmod(j, TEXELS)
			var c := _image.get_pixel(x, y)
			var h := (c.r - 0.5) * 2.0 * DEPTH
			if d < 1.15:
				h = minf(h, lerpf(h, -depth * (1.0 - 0.3 * d * d), pull))
			elif h > -0.01:
				# Earth pushed aside makes a lip on both sides.
				h = maxf(h, lerpf(h, depth * 0.42 * sin((d - 1.15) / 1.45 * PI), pull))
			c.r = clampf(h / (2.0 * DEPTH) + 0.5, 0.0, 1.0)
			c.g = maxf(c.g, (1.0 - smoothstep(0.7, 2.2, d)) * lerpf(0.55, 1.0, maxf(soft, bite)))
			_image.set_pixel(x, y, c)
	_touched[Vector2i((b / (PAGE * CELL)).floor())] = true
	_touched[Vector2i((a / (PAGE * CELL)).floor())] = true
	_changed = true


## Grid as fine as the map in the middle, wider towards the edges, with a skirt.
func _patch_mesh() -> ArrayMesh:
	var half := PackedFloat32Array([0.0])
	var step := CELL
	while half[-1] < PATCH:
		if half[-1] > 4.5:
			step *= 1.13
		half.append(minf(half[-1] + step, PATCH))
	var axis := PackedFloat32Array([-PATCH])
	for k in range(half.size() - 1, 0, -1):
		axis.append(-half[k])
	axis.append_array(half)
	axis.append(PATCH)
	var n := axis.size()
	var v := PackedVector3Array()
	var nor := PackedVector3Array()
	var idx := PackedInt32Array()
	for j in n:
		for i in n:
			var rim := i == 0 or j == 0 or i == n - 1 or j == n - 1
			v.append(Vector3(axis[i], -0.5 if rim else 0.0, axis[j]))
			nor.append(Vector3.UP)
			if i < n - 1 and j < n - 1:
				var q := j * n + i
				idx.append_array([q, q + 1, q + n, q + n, q + 1, q + n + 1])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = nor
	a[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m
