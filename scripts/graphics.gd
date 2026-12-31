class_name Graphics
extends Node
## Picture quality levels, switched in game and remembered between runs.

const FILE := "user://settings.cfg"
## grass: tufts drawn, relative to the lightest level. mirror: resolution of the
## reflections in the waterhole.
const LEVELS: Array[Dictionary] = [
	{"name": "Fluide", "mode": Viewport.SCALING_3D_MODE_FSR, "scale": 0.59, "sharp": 0.4, "msaa": Viewport.MSAA_2X, "shadow": 2048, "soft": RenderingServer.SHADOW_QUALITY_SOFT_LOW, "reach": 110.0, "ssao": false, "grass": 1.0, "mirror": 0.35},
	{"name": "Haute", "mode": Viewport.SCALING_3D_MODE_FSR2, "scale": 0.77, "sharp": 0.3, "msaa": Viewport.MSAA_DISABLED, "shadow": 4096, "soft": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, "reach": 160.0, "ssao": true, "grass": 1.4, "mirror": 0.6},
	{"name": "Ultra", "mode": Viewport.SCALING_3D_MODE_FSR2, "scale": 1.0, "sharp": 0.3, "msaa": Viewport.MSAA_DISABLED, "shadow": 8192, "soft": RenderingServer.SHADOW_QUALITY_SOFT_HIGH, "reach": 220.0, "ssao": true, "grass": GrassField.DENSEST, "mirror": 1.0},
]

@export var world: WorldEnvironment
@export var sun: DirectionalLight3D
@export var grass: GrassField
@export var water: Waterhole
var level := 1
## Reach of the sun shadows on this map, relative to LEVELS.
var reach := 1.0


## Call once the grass is built.
func restore() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(FILE) == OK:
		level = clampi(cfg.get_value("graphics", "level", level), 0, LEVELS.size() - 1)
	apply()


## Switches to the next level and returns its name.
func next() -> String:
	level = (level + 1) % LEVELS.size()
	apply()
	var cfg := ConfigFile.new()
	# The garage keeps its choices in the same file.
	cfg.load(FILE)
	cfg.set_value("graphics", "level", level)
	cfg.save(FILE)
	return LEVELS[level].name


func apply() -> void:
	var q := LEVELS[level]
	var view := get_viewport()
	view.scaling_3d_mode = q.mode
	view.scaling_3d_scale = q.scale
	view.fsr_sharpness = q.sharp
	view.msaa_3d = q.msaa
	RenderingServer.directional_shadow_atlas_set_size(q.shadow, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(q.soft)
	sun.directional_shadow_max_distance = q.reach * reach
	# Long shadows of the walls: keep the first cascades close to the rider.
	sun.directional_shadow_split_1 = 0.08 if reach < 2.0 else 0.035
	sun.directional_shadow_split_2 = 0.2 if reach < 2.0 else 0.12
	sun.directional_shadow_split_3 = 0.45 if reach < 2.0 else 0.38
	# Without the depth pre-pass Godot skips SSAO but still applies it, as pure black.
	ProjectSettings.set_setting("rendering/driver/depth_prepass/enable", q.ssao)
	world.environment.ssao_enabled = q.ssao
	grass.thin(q.grass)
	water.mirror_scale = q.mirror
