shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
#include "lod.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D alpha_tex : filter_linear_mipmap_anisotropic, repeat_disable;
// Relief of the leaves, as the meshes carry no tangents the frame comes from the picture.
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float normal_depth = 0.0;
uniform vec3 tint_a : source_color = vec3(1.0);
uniform vec3 tint_b : source_color = vec3(1.0);
uniform vec3 translucency : source_color = vec3(0.3, 0.35, 0.08);
uniform float wind_strength = 0.06;
// True when the coverage is in the albedo alpha channel, with bled colours.
uniform bool packed_alpha = false;
uniform float cutoff = 0.5;
uniform float alpha_boost = 0.13;
varying vec2 fade;
varying float inst;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	fade = lod_fade(o);
	inst = fract(sin(dot(o.xz, vec2(12.9898, 78.233))) * 43758.5453);
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float gust = 0.6 + 0.4 * sin(TIME * 0.45 + w.x * 0.03 + w.z * 0.02);
	float k = COLOR.b * smoothstep(0.0, 0.8, VERTEX.y) * wind_strength * gust;
	VERTEX.x += k * (sin(TIME * 1.3 + w.x * 0.35 + w.z * 0.2) + 0.45 * sin(TIME * 4.1 + w.z * 2.3 + w.y * 3.0));
	VERTEX.y += k * 0.6 * sin(TIME * 1.9 + w.z * 0.5 + w.x * 0.9);
	VERTEX.z += k * 0.45 * sin(TIME * 3.3 + w.x * 2.1 + w.y * 2.0);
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
	float a = packed_alpha ? tex.a : texture(alpha_tex, UV).r;
	// Mips average thin leaflets away: boost coverage with distance.
	ALPHA = a * (1.0 + mip * alpha_boost);
	ALPHA_SCISSOR_THRESHOLD = cutoff;
	// The photo sits on black: divide by coverage to avoid dark fringes.
	vec3 c = packed_alpha ? tex.rgb : tex.rgb / max(a, 0.35);
	float hue = clamp(COLOR.g * 0.6 + inst * 0.4, 0.0, 1.0);
	ALBEDO = c * mix(tint_a, tint_b, hue) * mix(0.42, 1.0, COLOR.r);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	if (normal_depth > 0.0) {
		vec3 px_p = dFdx(VERTEX);
		vec3 py_p = dFdy(VERTEX);
		vec2 px_t = dFdx(UV);
		vec2 py_t = dFdy(UV);
		vec3 a_p = cross(py_p, NORMAL);
		vec3 b_p = cross(NORMAL, px_p);
		vec3 t = a_p * px_t.x + b_p * py_t.x;
		vec3 b = a_p * px_t.y + b_p * py_t.y;
		float size = inversesqrt(max(max(dot(t, t), dot(b, b)), 1e-20));
		vec2 bump = (texture(normal_tex, UV).rg * 2.0 - 1.0) * normal_depth;
		NORMAL = normalize(NORMAL + (t * bump.x - b * bump.y) * size);
	}
	BACKLIGHT = translucency * COLOR.r * 2.4;
	ROUGHNESS = 0.62;
	SPECULAR = 0.25;
	AO = mix(0.6, 1.0, COLOR.r);
	AO_LIGHT_AFFECT = 0.15;
}
