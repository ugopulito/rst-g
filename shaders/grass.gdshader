shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
// Tufts from a tiled MultiMesh that follows the camera; height, density and
// colour are all read from the baked maps, so nothing is streamed by the CPU.
#include "ground.gdshaderinc"
#include "deform.gdshaderinc"

global uniform vec3 view_pos;
uniform sampler2D height_map : filter_nearest, repeat_disable;
uniform sampler2D mud_map : filter_linear, repeat_disable;
uniform sampler2D mask_map : filter_linear, repeat_disable;
uniform float ring_begin = 0.0;
uniform float ring_end = 30.0;
uniform float blade_height = 0.62;
// Broad green plants, in damp or shaded patches.
uniform bool herb = false;
const float SIZE = 1024.0;
varying vec3 tint;
varying float occ;

float h_at(vec2 p) {
	vec2 f = clamp(p + SIZE * 0.5 - 0.5, vec2(0.0), vec2(1022.0));
	ivec2 i = ivec2(floor(f));
	f -= vec2(i);
	float a = mix(texelFetch(height_map, i, 0).r, texelFetch(height_map, i + ivec2(1, 0), 0).r, f.x);
	float b = mix(texelFetch(height_map, i + ivec2(0, 1), 0).r, texelFetch(height_map, i + ivec2(1, 1), 0).r, f.x);
	return mix(a, b, f.y);
}

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void vertex() {
	// World coordinates: no matrix to invert for every blade.
	vec3 o = MODEL_MATRIX[3].xyz;
	float rnd = hash(floor(o.xz * 32.0));
	float d = distance(o.xz, view_pos.xz) + rnd * 3.0;
	float grow = smoothstep(ring_begin - 1.0, ring_begin + 3.0, d) * (1.0 - smoothstep(ring_end - 5.0, ring_end, d));
	if (ring_begin <= 0.0) {
		grow = 1.0 - smoothstep(ring_end - 5.0, ring_end, d);
	}
	vec4 m = vec4(0.0);
	float soft = 0.0;
	if (grow > 0.0) {
		vec2 map = (o.xz + SIZE * 0.5) / SIZE;
		m = textureLod(mask_map, map, 0.0);
		soft = textureLod(mud_map, map, 0.0).r;
		grow *= smoothstep(rnd * 0.75, rnd * 0.75 + 0.2, m.r) * (1.0 - smoothstep(0.35, 0.7, soft));
	}
	float rnd2 = hash(floor(o.zx * 32.0) + 71.0);
	if (herb && grow > 0.0) {
		float damp = textureLod(macro_noise, o.xz / 47.0 + 0.61, 0.0).r + 0.30 * m.b + 0.35 * smoothstep(0.02, 0.3, soft);
		grow *= smoothstep(0.60, 0.70, damp + (rnd2 - 0.5) * 0.10);
	}
	if (grow < 0.02) {
		// Nothing grows here: collapse the tuft and skip the rest.
		VERTEX = o - vec3(0.0, 500.0, 0.0);
	} else {
		// Patches of short and tall grass.
		float macro = textureLod(macro_noise, o.xz / 31.0, 0.0).r;
		float tall = herb ? mix(0.16, 0.46, rnd2 * rnd2) : blade_height * mix(0.45, 1.35, smoothstep(0.35, 0.68, macro)) * mix(0.7, 1.25, rnd2);
		float reed = 1.0 - smoothstep(pond.w - 4.0, pond.w + 4.0, distance(o.xz, pond.xz));
		tall *= 1.0 + 0.9 * reed;
		float t = UV.y;
		float y = (VERTEX.y - o.y) * tall * grow;
		vec3 w = vec3(VERTEX.x, o.y, VERTEX.z);
		float gust = textureLod(macro_noise, o.xz / 60.0 + TIME * vec2(0.035, 0.012), 0.0).r;
		float bend = t * t * tall * (0.12 + 0.75 * max(gust - 0.38, 0.0)) + t * t * 0.02 * sin(TIME * 5.0 + w.x * 4.0 + UV.x * 20.0);
		w = mix(o, w, 0.35 + 0.65 * grow);
		w.y = h_at(w.xz) - 0.02 + y;
		w += vec3(bend, -bend * 0.35, bend * 0.4) * grow;
		if (ring_end < 60.0) {
			// Crushed under the wheels.
			vec2 track = deform_at(w.xz);
			w.y += track.x - y * 0.85 * smoothstep(0.1, 0.5, track.y);
			// Step aside around the walker.
			vec2 away = w.xz - view_pos.xz;
			float near = 1.0 - smoothstep(0.15, 0.7, length(away));
			w.y -= near * y * 0.6;
			w.xz += normalize(away + 0.001) * near * 0.25 * t;
		}
		if (herb) {
			tint = mix(vec3(0.050, 0.085, 0.022), vec3(0.135, 0.165, 0.050), UV.x) * mix(0.85, 1.2, rnd);
		} else {
			vec3 dry = mix(vec3(0.55, 0.47, 0.31), vec3(0.31, 0.215, 0.135), UV.x);
			tint = mix(grass_tint(o.xz) * mix(0.8, 1.45, UV.x), dry, (0.30 + 0.35 * rnd2) * (1.0 - 0.75 * reed));
		}
		tint *= mix(0.5, 1.25, t);
		occ = mix(0.45, 1.0, t) * (1.0 - 0.5 * m.b);
		VERTEX = w;
	}
}

void fragment() {
	ALBEDO = tint;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	BACKLIGHT = tint * 0.55;
	ROUGHNESS = 0.75;
	SPECULAR = 0.2;
	AO = occ;
	AO_LIGHT_AFFECT = 0.3;
}
