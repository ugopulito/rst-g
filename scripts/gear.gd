class_name Gear
## Look of the bike and of the rider: change the colours here.

const MAIN := Color(0.03, 0.20, 0.62)
const LIGHT := Color(0.86, 0.87, 0.86)
const ACCENT := Color(0.95, 0.35, 0.06)

## Material name in the glTF files -> shader parameters.
const LOOKS := {
	"main": {"base": MAIN, "trim": LIGHT, "rough": 0.32, "pattern": 1}, "accent": {"base": ACCENT, "rough": 0.4},
	"white": {"base": LIGHT, "trim": MAIN, "rough": 0.34, "pattern": 1}, "black": {"base": Color(0.035, 0.035, 0.04), "rough": 0.45},
	"rubber": {"base": Color(0.045, 0.043, 0.042), "rough": 0.9}, "metal": {"base": Color(0.62, 0.62, 0.64), "metal": 1.0, "rough": 0.42},
	"dark": {"base": Color(0.13, 0.13, 0.14), "metal": 0.7, "rough": 0.5}, "gold": {"base": Color(0.80, 0.58, 0.25), "metal": 1.0, "rough": 0.28},
	"seat": {"base": Color(0.06, 0.06, 0.07), "rough": 0.85, "cloth": 1.0}, "steel": {"base": Color(0.80, 0.80, 0.82), "metal": 1.0, "rough": 0.25},
	"lamp": {"base": Color(0.9, 0.9, 0.86), "rough": 0.08}, "red": {"base": Color(0.6, 0.03, 0.02), "rough": 0.2},
	"jersey": {"base": MAIN, "trim": LIGHT, "rough": 0.85, "pattern": 2, "cloth": 1.0}, "pants": {"base": Color(0.055, 0.06, 0.085), "trim": LIGHT, "rough": 0.8, "pattern": 3, "cloth": 1.0},
	"boots": {"base": LIGHT, "rough": 0.5}, "boot_trim": {"base": Color(0.05, 0.05, 0.055), "rough": 0.6}, "gloves": {"base": Color(0.07, 0.07, 0.08), "rough": 0.8, "cloth": 1.0},
	"helmet": {"base": LIGHT, "trim": MAIN, "rough": 0.18, "pattern": 4}, "chin": {"base": LIGHT, "rough": 0.2}, "peak": {"base": MAIN, "rough": 0.3},
	"goggles": {"base": Color(0.05, 0.05, 0.05), "rough": 0.6}, "lens": {"base": Color(0.35, 0.16, 0.04), "metal": 0.8, "rough": 0.06}, "balaclava": {"base": Color(0.03, 0.03, 0.03), "rough": 0.9},
}


static func dress(root: Node, mud_top: float) -> void:
	var cache := {}
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var id := mi.mesh.surface_get_material(s).resource_name
			if not cache.has(id):
				var m := ShaderMaterial.new()
				m.shader = preload("res://shaders/gear.gdshader")
				m.set_shader_parameter("mud_top", mud_top)
				m.set_shader_parameter("accent", ACCENT)
				for k: String in LOOKS[id]:
					m.set_shader_parameter(k, LOOKS[id][k])
				cache[id] = m
			mi.set_surface_override_material(s, cache[id])
