// Ground of both maps; CANYON adds the red sandstone.
#include "ground.gdshaderinc"
#include "deform.gdshaderinc"
#ifdef CANYON
#include "sandstone.gdshaderinc"
#endif

uniform bool outer = false;
// Dense patch around the camera; the coarse chunks leave a hole for it.
uniform bool patch_mesh = false;
uniform sampler2D mud_map : filter_linear, repeat_disable;
const float PATCH = 13.0;
uniform sampler2D height_map : filter_nearest, repeat_disable;
uniform sampler2D mask_map : filter_linear, repeat_disable;
uniform sampler2D grass_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_arm : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

const float SIZE = 1024.0;
varying vec3 wpos;
varying vec3 wnor;

float h_at(ivec2 p) {
	return texelFetch(height_map, clamp(p, ivec2(0), ivec2(1023)), 0).r;
}

float smooth_ground(vec2 xz) {
	vec2 f = clamp(xz + SIZE * 0.5 - 0.5, vec2(0.0), vec2(1022.0));
	ivec2 i = ivec2(floor(f));
	f -= vec2(i);
	float a = h_at(i);
	float b = h_at(i + ivec2(1, 0));
	float c = h_at(i + ivec2(0, 1));
	float d = h_at(i + ivec2(1, 1));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

vec3 normal_at(ivec2 p) {
	return vec3(h_at(p - ivec2(1, 0)) - h_at(p + ivec2(1, 0)), 2.0, h_at(p - ivec2(0, 1)) - h_at(p + ivec2(0, 1)));
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (patch_mesh) {
		vec2 f = clamp(wpos.xz + SIZE * 0.5 - 0.5, vec2(0.0), vec2(1022.0));
		ivec2 i = ivec2(floor(f));
		f -= vec2(i);
		wpos.y = smooth_ground(wpos.xz) + deform_at(wpos.xz).x + VERTEX.y;
		VERTEX.y = wpos.y;
		NORMAL = normalize(mix(mix(normal_at(i), normal_at(i + ivec2(1, 0)), f.x), mix(normal_at(i + ivec2(0, 1)), normal_at(i + ivec2(1, 1)), f.x), f.y));
	} else if (!outer) {
		ivec2 p = ivec2(round(wpos.xz + SIZE * 0.5 - 0.5));
		// The mesh skirt stores its drop below the surface in VERTEX.y.
		wpos.y = h_at(p) + VERTEX.y;
		VERTEX.y = wpos.y;
		NORMAL = normalize(vec3(h_at(p - ivec2(1, 0)) - h_at(p + ivec2(1, 0)), 2.0, h_at(p - ivec2(0, 1)) - h_at(p + ivec2(0, 1))));
	}
	wnor = NORMAL;
}

void fragment() {
	vec2 xz = wpos.xz;
	vec2 to_patch = abs(xz - patch_centre);
	if (!patch_mesh && max(to_patch.x, to_patch.y) < PATCH - 0.25) {
		discard;
	}
#ifdef CANYON
	const vec4 AWAY = vec4(0.22, 0.45, 0.1, 0.0);
#elif defined(FOREST)
	const vec4 AWAY = vec4(0.4, 0.3, 0.45, 0.0);
#else
	const vec4 AWAY = vec4(0.75, 0.2, 0.3, 0.0);
#endif
	vec4 m = outer ? AWAY : texture(mask_map, (xz + SIZE * 0.5) / SIZE);
	float dist = length(VERTEX);
	float near = 1.0 - smoothstep(6.0, 45.0, dist);
	float macro = texture(macro_noise, xz / 67.0).r;

	// Each layer mixes two scales so the tiling never shows.
	vec3 grass = mix(texture(grass_diff, xz / 13.7 + 0.3).rgb, texture(grass_diff, xz / 2.6).rgb, 0.35 + 0.45 * near);
	vec3 soil = mix(texture(soil_diff, xz / 17.3 + 0.6).rgb, texture(soil_diff, xz / 3.1).rgb, 0.4 + 0.4 * near);
	vec3 sand = mix(texture(sand_diff, xz / 11.9).rgb, texture(sand_diff, xz / 2.3).rgb, 0.4 + 0.4 * near);
	vec3 arm = texture(soil_arm, xz / 3.1).rgb;

	vec3 tint = grass_tint(xz);
	float grass_lum = dot(grass, vec3(0.35, 0.5, 0.15));
	// Under real blades the ground stays dark litter; far away it takes the blade colour.
	vec3 litter = grass * vec3(0.52, 0.42, 0.31);
#ifdef FOREST
	// Needles and twigs, under cushions of moss that follow the relief of the picture.
	float cushion = texture(macro_noise, xz / 9.0 + 0.2).r + 0.6 * texture(macro_noise, xz / 2.3).r + 0.5 * (macro - 0.5);
	float moss = smoothstep(0.80, 0.98, cushion + (grass_lum - 0.25) * 0.5 + 0.10 * m.b) * smoothstep(0.75, 0.9, wnor.y);
	grass = mix(grass * 0.95, mix(vec3(0.085, 0.105, 0.018), vec3(0.24, 0.26, 0.05), smoothstep(0.12, 0.5, grass_lum)), moss * 0.88);
	grass = mix(grass, mix(grass, vec3(0.13, 0.145, 0.055), 0.6), smoothstep(25.0, 90.0, dist) * m.r);
#else
	grass = mix(litter, tint * (0.35 + 1.3 * grass_lum), smoothstep(12.0, 70.0, dist));
#endif
#ifdef CANYON
	soil = mix(soil, vec3(dot(soil, vec3(0.35, 0.5, 0.15))), 0.35) * vec3(1.25, 1.08, 0.98);
	sand *= vec3(1.02, 0.80, 0.64);
#elif defined(FOREST)
	soil = mix(soil, vec3(dot(soil, vec3(0.35, 0.5, 0.15))), 0.50) * vec3(0.66, 0.60, 0.52);
	sand *= vec3(0.56, 0.50, 0.43);
#else
	soil *= vec3(0.58, 0.57, 0.56);
	sand *= vec3(0.80, 0.71, 0.61);
#endif

	float edge = (dot(soil, vec3(0.6)) - 0.2) * 0.8 + (macro - 0.5) * 0.4;
	float w_soil = smoothstep(0.35, 0.65, max(m.g, 1.0 - m.r * 1.6) + edge);
	float w_sand = smoothstep(0.3, 0.7, m.a + edge * 0.6);
	float steep = smoothstep(0.80, 0.62, wnor.y);
	w_soil = max(w_soil, steep);
	vec3 col = mix(mix(grass, soil, w_soil), sand, w_sand);
	vec3 n = mix(mix(texture(grass_nor, xz / 2.6).rgb, texture(soil_nor, xz / 3.1).rgb, w_soil), texture(sand_nor, xz / 2.3).rgb, w_sand);

	if (outer) {
		// Distant woodland speckle on the hills.
		float wood = texture(macro_noise, xz / 610.0).r + 0.5 * texture(macro_noise, xz / 97.0).r;
#ifdef CANYON
		col = mix(col, vec3(0.085, 0.095, 0.050), smoothstep(0.66, 0.84, wood) * 0.75 * smoothstep(0.80, 0.92, wnor.y) * smoothstep(900.0, 1700.0, dist));
#elif defined(FOREST)
		col = mix(col, vec3(0.040, 0.058, 0.025), smoothstep(350.0, 900.0, dist) * (0.75 + 0.25 * smoothstep(0.55, 0.78, wood)));
#else
		col = mix(col, vec3(0.085, 0.095, 0.035), smoothstep(0.55, 0.78, wood) * 0.9);
#endif
	}
	// Mud darkens and shines close to the water line.
	float wet = (1.0 - smoothstep(0.04, 0.34, wpos.y - pond.y + (macro - 0.5) * 0.2)) * (1.0 - smoothstep(pond.w, pond.w + 9.0, distance(xz, pond.xz)));
	col *= mix(vec3(1.0), vec3(0.42, 0.40, 0.38), wet);
	// Tracks: slope, fresh earth, and mud with standing water in the hollows.
	vec2 track = vec2(0.0);
	vec3 wn = wnor;
	float mud = 0.0;
	float pool = 0.0;
	if (!outer) {
		track = deform_at(xz);
		float e = DEFORM_CELL;
		vec2 slope = vec2(deform_at(xz - vec2(e, 0.0)).x - deform_at(xz + vec2(e, 0.0)).x, deform_at(xz - vec2(0.0, e)).x - deform_at(xz + vec2(0.0, e)).x) / (2.0 * e);
		wn = normalize(wnor / max(wnor.y, 0.1) + vec3(slope.x, 0.0, slope.y));
		float detail = texture(macro_noise, xz / 5.3).r;
		float soft = texture(mud_map, (xz + SIZE * 0.5) / SIZE).r;
		mud = smoothstep(0.22, 0.62, soft + (detail - 0.5) * 0.7);
		pool = smoothstep(0.60, 0.72, soft * 0.62 + (macro - 0.5) * 0.5 + (detail - 0.5) * 0.35 - track.x * 2.5) * mud;
		float lum = dot(sand, vec3(0.45));
		vec3 earth = mix(soil * vec3(0.62, 0.56, 0.52), vec3(0.115, 0.074, 0.046) * (0.55 + 2.2 * lum), mud);
		col = mix(col, earth, max(mud, track.y * 0.85));
		col = mix(col, vec3(0.075, 0.052, 0.034), pool * 0.8);
		// Light barely reaches the bottom of a rut.
		col *= 1.0 - 0.45 * smoothstep(0.0, 0.14, -track.x);
		wn = normalize(mix(wn, vec3(0.0, 1.0, 0.0), pool * 0.9));
		wet = max(wet, mud * 0.75);
	}
#ifdef CANYON
	// Bare rock on the walls, and in patches on the rim.
	vec3 rough_n;
	vec3 stone = sandstone(wpos, normalize(wnor), dist, rough_n);
	float w_stone = max(smoothstep(0.84, 0.70, wnor.y + (macro - 0.5) * 0.10), smoothstep(110.0, 150.0, wpos.y) * smoothstep(0.42, 0.60, m.g * 0.5 + macro * 0.6));
	col = mix(col, stone, w_stone);
	wn = normalize(mix(wn, rough_n, w_stone));
	n = mix(n, vec3(0.5, 0.5, 1.0), w_stone);
#endif
	ALBEDO = col * (0.82 + 0.36 * macro);
	NORMAL_MAP = n;
	NORMAL_MAP_DEPTH = mix(0.35, 1.1, near) * (1.0 - 0.95 * pool);
	vec3 vn = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	NORMAL = vn;
	TANGENT = normalize((VIEW_MATRIX * vec4(1.0, -wn.x / max(wn.y, 0.1), 0.0, 0.0)).xyz);
	BINORMAL = normalize(cross(TANGENT, vn));
	ROUGHNESS = mix(mix(0.95, 0.38, wet), 0.06, pool);
	SPECULAR = mix(0.15, 0.5, max(wet, pool));
	AO = COLOR.r * (1.0 - 0.62 * m.b) * mix(1.0, arm.r, 0.7 * w_soil * near) * mix(1.0, 0.72, near * m.r * (1.0 - w_soil));
	AO_LIGHT_AFFECT = 0.25;
}
