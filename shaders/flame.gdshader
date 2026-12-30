shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float heat = 1.0;

void vertex() {
	// Turn around the vertical axis only.
	vec3 to_cam = CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz;
	vec3 f = normalize(vec3(to_cam.x, 0.0, to_cam.z));
	vec3 r = vec3(f.z, 0.0, -f.x);
	VERTEX = r * VERTEX.x + vec3(0.0, VERTEX.y, 0.0);
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	float n = texture(noise_tex, vec2(UV.x * 0.16, UV.y * 0.13 + TIME * 0.16)).r;
	float m = texture(noise_tex, vec2(UV.x * 0.33 + 0.4, UV.y * 0.22 + TIME * 0.29)).r;
	p.x += (n - 0.5) * 1.1 * p.y;
	float width = 0.62 * (1.0 - p.y * 0.85) * smoothstep(-0.02, 0.12, p.y);
	float f = (1.0 - smoothstep(0.0, max(width, 0.001), abs(p.x))) * (1.0 - p.y);
	f = clamp(f * (0.55 + 1.6 * m) - 0.12, 0.0, 1.0);
	vec3 c = mix(vec3(0.9, 0.13, 0.015), vec3(1.0, 0.72, 0.28), smoothstep(0.15, 0.7, f));
	ALBEDO = c * f * 2.6 * heat;
}
