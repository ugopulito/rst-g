shader_type spatial;
render_mode ambient_light_disabled, cull_disabled, shadows_disabled;
// Still, muddy waterhole. Depth comes from the baked terrain, reflections from a
// mirrored camera (see waterhole.gd).

uniform sampler2D height_map : filter_nearest, repeat_disable;
uniform sampler2D macro_noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D mirror : source_color, repeat_disable, filter_linear;
uniform float mirror_mix = 0.0;
uniform vec3 sky_tint : source_color = vec3(0.6, 0.7, 0.8);
uniform vec3 mud : source_color = vec3(0.30, 0.22, 0.13);
uniform vec3 deep : source_color = vec3(0.055, 0.065, 0.035);
uniform float daylight = 1.0;
uniform float murkiness = 3.2;
// Expanding rings around the walker: x, z, strength.
uniform vec3 wader = vec3(0.0);
varying vec3 wpos;

float ground(vec2 p) {
	vec2 f = p + 511.5;
	ivec2 i = ivec2(floor(f));
	f -= vec2(i);
	float a = mix(texelFetch(height_map, i, 0).r, texelFetch(height_map, i + ivec2(1, 0), 0).r, f.x);
	float b = mix(texelFetch(height_map, i + ivec2(0, 1), 0).r, texelFetch(height_map, i + ivec2(1, 1), 0).r, f.x);
	return mix(a, b, f.y);
}

float ripple(vec2 p) {
	float h = texture(macro_noise, p / 9.0 + TIME * vec2(0.012, 0.007)).r + 0.5 * texture(macro_noise, p / 3.7 - TIME * vec2(0.011, 0.019)).r;
	float d = distance(p, wader.xy);
	return h * 0.10 + wader.z * 0.035 * sin(d * 9.0 - TIME * 9.0) * exp(-d * 0.9);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float depth = wpos.y - ground(wpos.xz);
	if (depth < 0.0) {
		discard;
	}
	float e = 0.12;
	float h = ripple(wpos.xz);
	vec3 n = normalize(vec3((h - ripple(wpos.xz + vec2(e, 0.0))) / e, 1.0, (h - ripple(wpos.xz + vec2(0.0, e))) / e));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float fres = 0.03 + 0.97 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0);
	vec2 uv = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + n.xz * 0.07;
	vec3 refl = mix(sky_tint, texture(mirror, clamp(uv, 0.002, 0.998)).rgb, mirror_mix);
	float murk = 1.0 - exp(-depth * murkiness);
	vec3 body = mix(mud, deep, murk);
	ALBEDO = body;
	EMISSION = body * sky_tint * 0.35 * daylight + refl * fres;
	ALPHA = clamp(max(murk * 0.96, fres) * smoothstep(0.0, 0.05, depth) + 0.12, 0.0, 1.0);
	ROUGHNESS = 0.12;
	SPECULAR = 0.5;
}
