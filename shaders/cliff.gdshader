shader_type spatial;
// Canyon walls. Vertex colour: R occlusion.
uniform sampler2D macro_noise : repeat_enable, filter_linear_mipmap;
#include "sandstone.gdshaderinc"
varying vec3 wpos;
varying vec3 wnor;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnor = NORMAL;
}

void fragment() {
	vec3 n;
	vec3 col = sandstone(wpos, normalize(wnor), length(VERTEX), n);
	ALBEDO = col * mix(0.62, 1.0, COLOR.r);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = 0.88;
	SPECULAR = 0.25;
	AO = COLOR.r;
	AO_LIGHT_AFFECT = 0.2;
}
