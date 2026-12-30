class_name Garage
extends Control
## Menu to choose the circuit, the motorcycle and the rider's gear, with a camera
## turning around the bike. The choices are kept with the other settings.

signal changed(id: String)
signal closed

const YELLOW := Color(1.0, 0.74, 0.02)
## Identifier, title, first choice. The colours come from Gear.PALETTE.
const ROWS: Array[Array] = [
	["circuit", "Circuit", 0], ["bike", "Moto", 0], ["paint", "Couleur de la moto", 0],
	["jersey", "Maillot", 0], ["style", "Dessin du maillot", 0], ["trim", "Motifs", 1], ["pants", "Pantalon", 4],
	["helmet", "Casque", 1], ["boots", "Bottes", 1], ["gloves", "Gants", 4], ["accent", "Liserés", 2],
]
const TITLES := {0: "PARCOURS ET MOTO", 3: "PILOTE"}

var choice := {}
## Tests use their own file.
var file := Graphics.FILE
var camera := Camera3D.new()
var _row := 0
var _angle := 0.6
var _boxes: Array[PanelContainer] = []
var _values: Array[Label] = []
var _swatches: Array[ColorRect] = []
var _note := Label.new()
var _keys := Label.new()
var _picked := StyleBoxFlat.new()
var _plain := StyleBoxEmpty.new()


func _ready() -> void:
	visible = false
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	camera.fov = 40.0
	camera.h_offset = -0.75
	camera.near = 0.08
	camera.far = 6000.0
	add_child(camera)
	_picked.bg_color = Color(YELLOW, 0.22)
	_picked.border_color = YELLOW
	_picked.border_width_left = 4
	for box: StyleBox in [_picked, _plain]:
		box.content_margin_left = 14.0
		box.content_margin_right = 6.0
	var panel := PanelContainer.new()
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.03, 0.03, 0.035, 0.86)
	back.set_corner_radius_all(6)
	back.set_content_margin_all(20.0)
	panel.add_theme_stylebox_override("panel", back)
	panel.custom_minimum_size.x = 500.0
	add_child(panel)
	panel.set_anchors_and_offsets_preset(PRESET_CENTER_LEFT, PRESET_MODE_MINSIZE)
	panel.grow_vertical = GROW_DIRECTION_BOTH
	panel.offset_left = 40.0
	panel.offset_right = 540.0
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 3)
	panel.add_child(list)
	for i in ROWS.size():
		if TITLES.has(i):
			var title := Label.new()
			title.text = TITLES[i]
			title.add_theme_font_size_override("font_size", 15)
			title.add_theme_color_override("font_color", YELLOW)
			title.custom_minimum_size.y = 34.0
			title.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			list.add_child(title)
		list.add_child(_build_row(i))
	_note.custom_minimum_size.y = 44.0
	_note.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	list.add_child(_note)
	_keys.add_theme_font_size_override("font_size", 14)
	_keys.modulate.a = 0.7
	list.add_child(_keys)


func _build_row(i: int) -> Control:
	var box := PanelContainer.new()
	box.mouse_entered.connect(_select.bind(i))
	var line := HBoxContainer.new()
	line.mouse_filter = MOUSE_FILTER_PASS
	box.add_child(line)
	var title := Label.new()
	title.text = ROWS[i][1]
	title.custom_minimum_size.x = 170.0
	line.add_child(title)
	line.add_child(_button("<", i, -1))
	var middle := HBoxContainer.new()
	middle.size_flags_horizontal = SIZE_EXPAND_FILL
	middle.alignment = BoxContainer.ALIGNMENT_CENTER
	middle.mouse_filter = MOUSE_FILTER_PASS
	var swatch := ColorRect.new()
	swatch.custom_minimum_size = Vector2(22, 22)
	swatch.size_flags_vertical = SIZE_SHRINK_CENTER
	swatch.mouse_filter = MOUSE_FILTER_PASS
	middle.add_child(swatch)
	var value := Label.new()
	middle.add_child(value)
	line.add_child(middle)
	line.add_child(_button(">", i, 1))
	_boxes.append(box)
	_values.append(value)
	_swatches.append(swatch)
	return box


func _button(text: String, i: int, way: int) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(38, 32)
	# The arrows of the keyboard move through the rows, not through the buttons.
	b.focus_mode = FOCUS_NONE
	b.mouse_entered.connect(_select.bind(i))
	b.pressed.connect(func() -> void:
		_select(i)
		turn(way))
	return b


## Names offered on a row.
static func options(id: String) -> Array:
	match id:
		"circuit": return WorldData.CIRCUITS.map(func(c: Dictionary) -> String: return c.name)
		"bike": return Bikes.LIST.map(func(b: Dictionary) -> String: return b.name)
		"style": return Gear.STYLES
	return Gear.PALETTE.map(func(c: Array) -> String: return c[0])


func restore() -> void:
	var cfg := ConfigFile.new()
	cfg.load(file)
	for r in ROWS:
		choice[r[0]] = clampi(int(cfg.get_value("garage", r[0], r[2])), 0, options(r[0]).size() - 1)


func save() -> void:
	var cfg := ConfigFile.new()
	cfg.load(file)
	for id: String in choice:
		cfg.set_value("garage", id, choice[id])
	cfg.save(file)


## Colours of the bike and of the rider, for Gear.paint.
func looks() -> Dictionary:
	var c := func(id: String) -> Color: return Gear.colour(choice[id])
	var accent: Color = c.call("accent")
	var paint: Color = c.call("paint")
	var trim: Color = c.call("trim")
	var out := {
		"main": {"base": paint}, "white": {"trim": paint}, "accent": {"base": accent},
		"jersey": {"base": c.call("jersey"), "trim": trim, "style": choice.style}, "pants": {"base": c.call("pants"), "trim": trim},
		"helmet": {"base": c.call("helmet"), "trim": c.call("jersey")}, "chin": {"base": c.call("helmet")}, "peak": {"base": c.call("jersey")},
		"boots": {"base": c.call("boots")}, "gloves": {"base": c.call("gloves")},
	}
	for id: String in ["main", "white", "jersey", "pants", "helmet"]:
		out[id]["accent"] = accent
	return out


func open(pad: bool) -> void:
	visible = true
	camera.make_current()
	_keys.text = "Croix ou stick : choisir et changer     B : fermer" if pad else "Flèches ou souris : choisir et changer     Tab ou Échap : fermer"
	_show()


func close() -> void:
	visible = false
	save()
	closed.emit()


func _select(i: int) -> void:
	if i != _row:
		_row = i
		_show()


## Moves to the next or previous option of the selected row.
func turn(way: int) -> void:
	var id: String = ROWS[_row][0]
	choice[id] = posmod(choice[id] + way, options(id).size())
	_show()
	changed.emit(id)


func _show() -> void:
	for i in ROWS.size():
		var id: String = ROWS[i][0]
		_boxes[i].add_theme_stylebox_override("panel", _picked if i == _row else _plain)
		_values[i].text = options(id)[choice[id]]
		_swatches[i].visible = id not in ["circuit", "bike", "style"]
		if _swatches[i].visible:
			_swatches[i].color = Gear.colour(choice[id])
	match ROWS[_row][0]:
		"circuit": _note.text = "%d m, %d portes" % [roundi(WorldData.trace(choice.circuit).size() * 2.0 / 10.0) * 10, WorldData.CIRCUITS[choice.circuit].gates.size()]
		"bike": _note.text = Bikes.LIST[choice.bike].note
		_: _note.text = ""


## Called every frame while open. ground: height of the terrain at x, z.
func watch(bike: Vector3, ground: Callable, delta: float) -> void:
	_angle += delta * 0.3
	var target := bike + Vector3.UP * 0.85
	var at := target + Vector3(sin(_angle) * 4.3, 0.55, cos(_angle) * 4.3)
	at.y = maxf(at.y, float(ground.call(at.x, at.z)) + 0.5)
	camera.look_at_from_position(at, target)
	if Input.is_action_just_pressed("ui_cancel"):
		close()
		return
	var step := int(Input.is_action_just_pressed("ui_down")) - int(Input.is_action_just_pressed("ui_up"))
	if step:
		_select(posmod(_row + step, ROWS.size()))
	var way := int(Input.is_action_just_pressed("ui_right")) - int(Input.is_action_just_pressed("ui_left"))
	if way:
		turn(way)
