// Colours shared by the terrain and the grass, so blades melt into the ground far away.
uniform sampler2D macro_noise : repeat_enable, filter_linear_mipmap;

// Waterhole: centre x, water level, centre z, clearing radius.
uniform vec4 pond = vec4(1e6, 0.0, 1e6, 1.0);

uniform vec3 tint_gold = vec3(0.41, 0.335, 0.20);
uniform vec3 tint_rust = vec3(0.30, 0.215, 0.14);
uniform vec3 tint_olive = vec3(0.225, 0.225, 0.10);

vec3 grass_tint(vec2 xz) {
	float a = texture(macro_noise, xz / 190.0).r;
	float b = texture(macro_noise, xz / 43.0 + 0.37).r;
	vec3 c = mix(mix(tint_gold, tint_rust, smoothstep(0.45, 0.7, a)), tint_olive, smoothstep(0.52, 0.75, b) * 0.75);
	float lush = 1.0 - smoothstep(pond.w - 1.0, pond.w + 14.0, distance(xz, pond.xz) + (b - 0.5) * 14.0);
	return mix(c, vec3(0.17, 0.235, 0.075), lush * 0.85);
}
