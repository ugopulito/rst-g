shader_type sky;

uniform vec3 zenith : source_color = vec3(0.20, 0.40, 0.68);
uniform vec3 horizon : source_color = vec3(0.80, 0.86, 0.88);
uniform vec3 ground : source_color = vec3(0.35, 0.27, 0.18);
uniform vec3 sun_glow : source_color = vec3(1.0, 0.78, 0.5);
uniform float cloud_amount = 0.5;
// 0 by day, 1 at night: stars, and the light disc becomes the moon.
uniform float night = 0.0;
uniform sampler2D cloud_noise : repeat_enable, filter_linear_mipmap;

float star(vec3 d) {
	// One candidate per cell of a cube grid.
	vec3 g = d * 90.0;
	vec3 c = floor(g);
	vec3 r = fract(sin(vec3(dot(c, vec3(12.99, 78.23, 37.72)), dot(c, vec3(39.35, 11.14, 83.16)), dot(c, vec3(73.16, 52.24, 9.15)))) * 43758.55);
	float spot = 1.0 - smoothstep(0.03, 0.16, distance(fract(g), 0.25 + 0.5 * r));
	return spot * step(0.88, r.x) * (0.25 + 1.6 * pow(r.y, 6.0)) * (0.8 + 0.2 * sin(TIME * (1.5 + 3.0 * r.z) + r.x * 40.0));
}

void sky() {
	vec3 d = EYEDIR;
	float up = max(d.y, 0.0);
	vec3 col = mix(horizon, zenith, 1.0 - exp(-up * 3.2));
	float s = max(dot(d, LIGHT0_DIRECTION), 0.0);
	col += sun_glow * (0.35 * pow(s, 5.0) * (1.0 - 0.6 * up) + 0.55 * pow(s, 60.0));
	if (!AT_CUBEMAP_PASS) {
		vec3 m = d * mat3(vec3(0.0, 0.86, 0.51), vec3(1.0, 0.0, 0.0), vec3(0.0, 0.51, -0.86));
		float milky = exp(-pow(m.y * 4.0, 2.0)) * texture(cloud_noise, m.xz * 0.35).r;
		col += night * smoothstep(0.0, 0.25, d.y) * (vec3(0.85, 0.92, 1.0) * star(d) * 1.6 + vec3(0.13, 0.14, 0.19) * milky);
		// High thin cirrus, stretched along the wind.
		vec2 p = d.xz / (up + 0.12);
		float n = texture(cloud_noise, p * vec2(0.055, 0.15) + TIME * 0.0006).r * 0.62
				+ texture(cloud_noise, p * vec2(0.19, 0.42) + 0.4).r * 0.38;
		float c = smoothstep(0.62 - 0.22 * cloud_amount, 0.86, n) * smoothstep(0.02, 0.3, up);
		col = mix(col, mix(vec3(1.0), sun_glow, 0.25) * mix(1.0, 0.07, night) * (0.9 + 0.5 * pow(s, 8.0)), c * 0.6);
		float moon = smoothstep(0.99978, 0.99984, s) * (0.65 + 0.5 * texture(cloud_noise, d.xy * 9.0).r);
		col += mix(LIGHT0_COLOR * smoothstep(0.99985, 0.99993, s) * 12.0 * step(0.001, LIGHT0_ENERGY), vec3(1.5, 1.55, 1.7) * moon, step(0.45, night));
	}
	COLOR = mix(col, ground, smoothstep(0.0, -0.08, d.y));
}
