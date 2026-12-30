shader_type spatial;
render_mode cull_disabled;
// Dyed cloth of the time trial, tied along one edge and moved by the wind.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 dye : source_color = vec3(0.7, 0.62, 0.48);
uniform vec3 dye_b : source_color = vec3(0.02);
// Squares across and down, zero for a plain cloth.
uniform vec2 checker = vec2(0.0);
// Held by its top edge, or by its left one like a pennant.
uniform bool hung = false;
uniform float glow = 0.0;
uniform float sway = 0.05;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float free = hung ? UV2.y : UV2.x;
	float gust = 0.6 + 0.4 * sin(TIME * 0.45 + w.x * 0.03 + w.z * 0.02);
	VERTEX.z += sway * free * gust * (sin(TIME * 5.0 - UV2.x * 7.0 + w.x) + 0.4 * sin(TIME * 8.3 - UV2.x * 13.0 + UV2.y * 4.0));
}

void fragment() {
	// Only the weave of the photo is kept, its colour comes from the dye.
	float weave = dot(texture(albedo_tex, UV * 2.0).rgb, vec3(0.3, 0.5, 0.2)) * 2.4;
	vec3 c = dye;
	if (checker.x > 0.0) {
		vec2 q = UV2 * checker;
		vec2 e = fwidth(q);
		vec2 t = abs(fract(q * 0.5) - 0.5) * 2.0 - 0.5;
		t = clamp(t / (e + 0.02) + 0.5, 0.0, 1.0);
		c = mix(dye, dye_b, t.x + t.y - 2.0 * t.x * t.y);
	}
	// Red dust gathers at the bottom.
	c = mix(c, vec3(0.32, 0.17, 0.09), 0.10 + 0.30 * UV2.y * UV2.y);
	ALBEDO = c * clamp(weave, 0.4, 1.3);
	NORMAL_MAP = texture(normal_tex, UV * 2.0).rgb;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	BACKLIGHT = c * 0.45;
	EMISSION = c * glow;
}
