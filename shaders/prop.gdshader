shader_type spatial;
// Bark, rocks and other solid props.
#include "lod.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float saturation = 1.0;
uniform vec3 dust : source_color = vec3(0.42, 0.27, 0.16);
uniform float dust_height = 0.0;
uniform float wind_strength = 0.0;
uniform float normal_depth = 1.2;
varying vec2 fade;
varying float above;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	fade = lod_fade(o);
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	above = w.y - o.y;
	float gust = 0.6 + 0.4 * sin(TIME * 0.45 + w.x * 0.03 + w.z * 0.02);
	VERTEX.x += COLOR.b * wind_strength * gust * sin(TIME * 1.3 + w.x * 0.35 + w.z * 0.2);
	VERTEX.y += COLOR.b * wind_strength * gust * 0.6 * sin(TIME * 1.9 + w.z * 0.5 + w.x * 0.9);
	if (lod_hidden(fade)) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	if (lod_discard(fade, FRAGCOORD.xy)) {
		discard;
	}
	vec3 c = texture(albedo_tex, UV).rgb;
	vec3 arm = texture(arm_tex, UV).rgb;
	c = mix(vec3(dot(c, vec3(0.3, 0.55, 0.15))), c, saturation) * tint;
	float d = dust_height > 0.0 ? 1.0 - smoothstep(0.0, dust_height, above + arm.r * dust_height * 0.5) : 0.0;
	ALBEDO = mix(c, dust, d * 0.75) * mix(0.6, 1.0, COLOR.r);
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = normal_depth;
	ROUGHNESS = max(arm.g, 0.6);
	SPECULAR = 0.3;
	AO = arm.r * COLOR.r;
	AO_LIGHT_AFFECT = 0.3;
}
