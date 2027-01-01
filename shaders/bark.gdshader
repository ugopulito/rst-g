shader_type spatial;
// Trunks and branches of the forest: scanned foot of the tree (UV), melting into bark
// wrapped around the stem (UV2). COLOR: a share of the bark, b sway.
#include "lod.gdshaderinc"
uniform sampler2D scan_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D scan_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float gain = 1.7;
uniform vec3 tint : source_color = vec3(1.0);
// Orange flakes high on the stem of Scots pines.
uniform vec3 high_tint : source_color = vec3(1.0);
varying vec2 fade;
varying float above;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	fade = lod_fade(o);
	above = VERTEX.y;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.x += COLOR.b * 0.25 * sin(TIME * 0.9 + w.x * 0.05);
	if (lod_hidden(fade)) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	if (lod_discard(fade, FRAGCOORD.xy)) {
		discard;
	}
	vec3 up = texture(bark_diff, UV2).rgb * mix(tint, high_tint, smoothstep(4.0, 10.0, above));
	// Moss climbs the first metres, as on the scanned foot.
	up = mix(up, vec3(0.085, 0.10, 0.025), 0.55 * (1.0 - smoothstep(0.8, 5.0, above)) * smoothstep(0.02, 0.10, up.g) * step(0.01, COLOR.a));
	ALBEDO = gain * mix(texture(scan_diff, UV).rgb * tint, up, COLOR.a);
	NORMAL_MAP = mix(texture(scan_nor, UV).rgb, texture(bark_nor, UV2).rgb, COLOR.a);
	NORMAL_MAP_DEPTH = 1.3;
	ROUGHNESS = 0.88;
	SPECULAR = 0.25;
}
