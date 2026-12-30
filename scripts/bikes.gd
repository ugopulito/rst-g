class_name Bikes
## The motorcycles to choose from: character, engine note and looks. The first ones
## share the modelled enduro with bolt-on parts; the others bring their own model.

## thrust (m/s2), power, top speeds on a path and in the grass (m/s), agility of the
## steering, tyre grip, weight on the front wheel, engine note, size, extra parts.
const BASE := [
	{"name": "Enduro 300", "note": "Équilibrée, à l'aise partout", "thrust": 8.6, "power": 165.0, "top_path": 43.0, "top_grass": 32.0,
		"agility": 1.0, "grip": 1.0, "front": 14.0, "tone": 1.0, "size": 1.0, "kit": ""},
	{"name": "Cross 250", "note": "Vive et légère, se cabre facilement", "thrust": 9.6, "power": 158.0, "top_path": 38.0, "top_grass": 31.0,
		"agility": 1.14, "grip": 0.92, "front": 13.2, "tone": 1.12, "size": 0.97, "kit": "cross"},
	{"name": "Rallye 450", "note": "Stable et rapide, lourde en virage", "thrust": 8.0, "power": 200.0, "top_path": 49.0, "top_grass": 37.0,
		"agility": 0.88, "grip": 1.10, "front": 15.5, "tone": 0.88, "size": 1.04, "kit": "raid"},
]
## Bikes with a model kept out of the repository: listed only when the file is there.
## seat: shift of the rider, in metres (up, then back).
const LOCAL := [
	{"name": "Africa Twin 1100", "note": "Gros trail : coupleux, stable, lourd", "thrust": 8.4, "power": 235.0, "top_path": 52.0, "top_grass": 38.0,
		"agility": 0.82, "grip": 1.12, "front": 16.0, "tone": 0.72, "size": 1.0, "kit": "", "model": "res://assets/vehicles/local/twin.glb", "seat": Vector3(0, -0.09, 0.09)},
]
const ENDURO := "res://assets/vehicles/enduro.glb"
const PARTS: Array[NodePath] = [^"Body", ^"Body/PegL", ^"Body/PegR", ^"Fork", ^"Fork/GripL", ^"Fork/GripR", ^"Fork/Slider", ^"Fork/Slider/WheelFront", ^"Swing", ^"Swing/WheelRear"]
const KIT := &"Kit"

static var LIST: Array[Dictionary] = _available()


static func _available() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.assign(BASE + LOCAL.filter(func(b: Dictionary) -> bool: return ResourceLoader.exists(b.model)))
	return out


## Fits a model with the size and the parts of bike i. Dress it afterwards.
static func fit(model: Node3D, i: int) -> void:
	model.scale = Vector3.ONE * float(LIST[i].size)
	for id: String in ["Body", "Fork"]:
		var part: Node3D = model.get_node(id)
		if part.has_node(NodePath(KIT)):
			var old := part.get_node(NodePath(KIT))
			part.remove_child(old)
			old.free()
	# Same node names in every model: only meshes and places change.
	var source: Node3D = (load(LIST[i].get("model", ENDURO)) as PackedScene).instantiate()
	for path in PARTS:
		var to: Node3D = model.get_node(path)
		var from: Node3D = source.get_node(path)
		to.transform = from.transform
		if to is MeshInstance3D:
			var mi := to as MeshInstance3D
			mi.mesh = (from as MeshInstance3D).mesh
			for s in mi.get_surface_override_material_count():
				mi.set_surface_override_material(s, null)
	source.free()
	match LIST[i].kit:
		"cross":
			# Number plate over the headlight.
			_add(model, "Fork", [["white", _plate([[1.17, 0.075, 0.49], [1.09, 0.112, 0.565], [0.97, 0.118, 0.645], [0.89, 0.085, 0.665]])]])
		"raid":
			# Tall screen, fairing below it, and a tank on each side of the rear.
			_add(model, "Fork", [
				["white", _plate([[1.18, 0.125, 0.50], [1.08, 0.145, 0.585], [0.97, 0.145, 0.655], [0.88, 0.10, 0.675]])],
				["black", _plate([[1.40, 0.085, 0.37], [1.30, 0.11, 0.43], [1.18, 0.126, 0.50]])],
			])
			var tanks: Array = []
			for s: float in [-1.0, 1.0]:
				tanks.append(["main", _tank(Vector3(s * 0.225, 0.74, -0.40), Vector3(0.045, 0.125, 0.20))])
			_add(model, "Body", tanks)


## parts: pairs of material name and mesh, in the space of the model at rest.
static func _add(model: Node3D, id: String, parts: Array) -> void:
	var on: Node3D = model.get_node(id)
	var kit := Node3D.new()
	kit.name = KIT
	on.add_child(kit)
	# The modelled parts keep their own origin: undo it.
	kit.position = -on.position
	for p: Array in parts:
		var mi := MeshInstance3D.new()
		mi.mesh = p[1]
		var name_only := StandardMaterial3D.new()
		name_only.resource_name = p[0]
		(p[1] as ArrayMesh).surface_set_material(0, name_only)
		kit.add_child(mi)


## Curved panel facing ahead: rows of height, half width and distance ahead.
static func _plate(rows: Array) -> ArrayMesh:
	const N := 12
	var points: Array[PackedVector3Array] = []
	for r: Array in rows:
		var line := PackedVector3Array()
		for k in N + 1:
			var u := k / float(N) * 2.0 - 1.0
			line.append(Vector3(u * r[1], r[0], r[2] - 0.055 * u * u))
		points.append(line)
	return _skin(points)


## Rounded box, half size `half`.
static func _tank(centre: Vector3, half: Vector3) -> ArrayMesh:
	var points: Array[PackedVector3Array] = []
	for j in 13:
		var a := PI * (j / 12.0 - 0.5)
		var line := PackedVector3Array()
		for k in 25:
			var b := TAU * k / 24.0
			var p := Vector3(cos(a) * cos(b), sin(a), cos(a) * sin(b))
			# Between a ball and a box.
			line.append(centre + half * Vector3(signf(p.x) * sqrt(absf(p.x)), signf(p.y) * sqrt(absf(p.y)), signf(p.z) * sqrt(absf(p.z))))
		points.append(line)
	return _skin(points)


## Surface through a grid of points given with +Z ahead; the game looks along -Z.
static func _skin(points: Array[PackedVector3Array]) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var row := points[0].size()
	for line in points:
		for p in line:
			# Rest position for the paint and the mud, as the modelled parts store it.
			st.set_uv(Vector2(p.x, 1.0 - p.y))
			st.set_uv2(Vector2(p.z, 0.0))
			st.add_vertex(Vector3(p.x, p.y, -p.z))
	for j in points.size() - 1:
		for k in row - 1:
			var q := j * row + k
			for i: int in [q, q + row, q + 1, q + 1, q + row, q + row + 1]:
				st.add_index(i)
	st.generate_normals()
	return st.commit()
