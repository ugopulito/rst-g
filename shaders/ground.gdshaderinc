// Colours shared by the terrain and the grass, so blades melt into the ground far away.
uniform sampler2D macro_noise : repeat_enable, filter_linear_mipmap;

vec3 grass_tint(vec2 xz) {
	float a = texture(macro_noise, xz / 190.0).r;
	float b = texture(macro_noise, xz / 43.0 + 0.37).r;
	vec3 gold = vec3(0.41, 0.335, 0.20);
	vec3 rust = vec3(0.30, 0.215, 0.14);
	vec3 olive = vec3(0.225, 0.225, 0.10);
	return mix(mix(gold, rust, smoothstep(0.45, 0.7, a)), olive, smoothstep(0.52, 0.75, b) * 0.75);
}
