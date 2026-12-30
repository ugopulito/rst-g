shader_type spatial;
#include "ground.gdshaderinc"

uniform bool outer = false;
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

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (!outer) {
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
	vec4 m = outer ? vec4(0.75, 0.2, 0.3, 0.0) : texture(mask_map, (xz + SIZE * 0.5) / SIZE);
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
	grass = mix(litter, tint * (0.35 + 1.3 * grass_lum), smoothstep(12.0, 70.0, dist));
	soil *= vec3(0.58, 0.57, 0.56);
	sand *= vec3(0.80, 0.71, 0.61);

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
		col = mix(col, vec3(0.085, 0.095, 0.035), smoothstep(0.55, 0.78, wood) * 0.9);
	}
	// Mud darkens and shines close to the water line.
	float wet = (1.0 - smoothstep(0.04, 0.34, wpos.y - pond.y + (macro - 0.5) * 0.2)) * (1.0 - smoothstep(pond.w, pond.w + 9.0, distance(xz, pond.xz)));
	col *= mix(vec3(1.0), vec3(0.42, 0.40, 0.38), wet);
	ALBEDO = col * (0.82 + 0.36 * macro);
	NORMAL_MAP = n;
	NORMAL_MAP_DEPTH = mix(0.35, 1.1, near);
	vec3 vn = normalize((VIEW_MATRIX * vec4(wnor, 0.0)).xyz);
	NORMAL = vn;
	TANGENT = normalize((VIEW_MATRIX * vec4(1.0, -wnor.x / max(wnor.y, 0.1), 0.0, 0.0)).xyz);
	BINORMAL = normalize(cross(TANGENT, vn));
	ROUGHNESS = mix(0.95, 0.38, wet);
	SPECULAR = mix(0.15, 0.45, wet);
	AO = (1.0 - 0.62 * m.b) * mix(1.0, arm.r, 0.7 * w_soil * near) * mix(1.0, 0.72, near * m.r * (1.0 - w_soil));
	AO_LIGHT_AFFECT = 0.25;
}
