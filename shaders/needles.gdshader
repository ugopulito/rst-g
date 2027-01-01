shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
// Photographed sprays of needles. COLOR: r occlusion, g hue, b sway.
#include "lod.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 tint_a : source_color = vec3(1.0);
uniform vec3 tint_b : source_color = vec3(1.0);
uniform vec3 translucency : source_color = vec3(0.2, 0.25, 0.05);
uniform float cutoff = 0.48;
uniform float gain = 1.7;
varying vec2 fade;
varying float inst;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	fade = lod_fade(o);
	inst = fract(sin(dot(o.xz, vec2(12.9898, 78.233))) * 43758.5453);
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float gust = 0.55 + 0.45 * sin(TIME * 0.4 + w.x * 0.03 + w.z * 0.02);
	float k = COLOR.b * 0.045 * gust;
	VERTEX.x += k * (sin(TIME * 1.2 + w.x * 0.4 + w.z * 0.3) + 0.4 * sin(TIME * 3.7 + w.z * 2.1 + w.y * 2.6));
	VERTEX.y += k * 0.8 * sin(TIME * 1.7 + w.z * 0.6 + w.x * 1.1);
	if (lod_hidden(fade)) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	if (lod_discard(fade, FRAGCOORD.xy)) {
		discard;
	}
	vec2 px = UV * vec2(textureSize(albedo_tex, 0));
	float mip = max(0.0, 0.5 * log2(max(dot(dFdx(px), dFdx(px)), dot(dFdy(px), dFdy(px)))));
	vec4 tex = texture(albedo_tex, UV);
	// Mips average thin needles away: boost coverage with distance.
	ALPHA = tex.a * (1.0 + mip * 0.17);
	ALPHA_SCISSOR_THRESHOLD = cutoff;
	float hue = clamp(COLOR.g * 0.6 + inst * 0.4, 0.0, 1.0);
	ALBEDO = tex.rgb * gain * mix(tint_a, tint_b, hue) * mix(0.45, 1.0, COLOR.r);
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = 0.7;
	BACKLIGHT = translucency * COLOR.r;
	ROUGHNESS = 0.6;
	SPECULAR = 0.3;
	AO = mix(0.5, 1.0, COLOR.r);
	AO_LIGHT_AFFECT = 0.2;
}
