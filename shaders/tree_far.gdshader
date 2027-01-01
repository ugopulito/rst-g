shader_type spatial;
render_mode cull_disabled, world_vertex_coords, depth_draw_opaque;
// A whole tree as one photograph that turns towards the camera. UV2: place in metres.
#include "lod.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 tint_a : source_color = vec3(1.0);
uniform vec3 tint_b : source_color = vec3(1.0);
uniform float gain = 1.5;
varying vec2 fade;
varying float inst;
varying float high;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	fade = lod_fade(o);
	inst = fract(sin(dot(o.xz, vec2(12.9898, 78.233))) * 43758.5453);
	float s = length(MODEL_MATRIX[0].xyz);
	vec2 away = view_pos.xz - o.xz;
	vec3 front = vec3(away / max(length(away), 0.01), 0.0).xzy;
	vec3 right = vec3(front.z, 0.0, -front.x);
	VERTEX = o + right * UV2.x * s + vec3(0.0, UV2.y * s, 0.0);
	NORMAL = normalize(front + vec3(0.0, 0.45, 0.0));
	TANGENT = right;
	BINORMAL = vec3(0.0, 1.0, 0.0);
	high = UV2.y / 18.0;
	if (lod_hidden(fade)) {
		VERTEX = o;
	}
}

void fragment() {
	if (lod_discard(fade, FRAGCOORD.xy)) {
		discard;
	}
	vec4 tex = texture(albedo_tex, UV);
	vec2 px = UV * vec2(textureSize(albedo_tex, 0));
	float mip = max(0.0, 0.5 * log2(max(dot(dFdx(px), dFdx(px)), dot(dFdy(px), dFdy(px)))));
	ALPHA = tex.a * (1.0 + mip * 0.35);
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	float shade = mix(0.5, 1.0, smoothstep(0.1, 0.8, high));
	ALBEDO = tex.rgb * gain * mix(tint_a, tint_b, inst) * shade;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = 0.9;
	BACKLIGHT = vec3(0.05, 0.065, 0.015);
	ROUGHNESS = 0.8;
	SPECULAR = 0.15;
	AO = shade;
	AO_LIGHT_AFFECT = 0.2;
}
