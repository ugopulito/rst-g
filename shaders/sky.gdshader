shader_type sky;

uniform vec3 zenith : source_color = vec3(0.20, 0.40, 0.68);
uniform vec3 horizon : source_color = vec3(0.80, 0.86, 0.88);
uniform vec3 ground : source_color = vec3(0.35, 0.27, 0.18);
uniform vec3 sun_glow : source_color = vec3(1.0, 0.78, 0.5);
uniform float cloud_amount = 0.5;
uniform sampler2D cloud_noise : repeat_enable, filter_linear_mipmap;

void sky() {
	vec3 d = EYEDIR;
	float up = max(d.y, 0.0);
	vec3 col = mix(horizon, zenith, 1.0 - exp(-up * 3.2));
	float s = max(dot(d, LIGHT0_DIRECTION), 0.0);
	col += sun_glow * (0.35 * pow(s, 5.0) * (1.0 - 0.6 * up) + 0.55 * pow(s, 60.0));
	if (!AT_CUBEMAP_PASS) {
		// High thin cirrus, stretched along the wind.
		vec2 p = d.xz / (up + 0.12);
		float n = texture(cloud_noise, p * vec2(0.055, 0.15) + TIME * 0.0006).r * 0.62
				+ texture(cloud_noise, p * vec2(0.19, 0.42) + 0.4).r * 0.38;
		float c = smoothstep(0.62 - 0.22 * cloud_amount, 0.86, n) * smoothstep(0.02, 0.3, up);
		col = mix(col, mix(vec3(1.0), sun_glow, 0.25) * (0.9 + 0.5 * pow(s, 8.0)), c * 0.6);
		col += LIGHT0_COLOR * smoothstep(0.99985, 0.99993, s) * 12.0;
	}
	COLOR = mix(col, ground, smoothstep(0.0, -0.08, d.y));
}
