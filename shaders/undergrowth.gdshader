shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
// Scanned ferns and grass, in clumps from a tiled MultiMesh that follows the camera.
// COLOR: r share of the plant height, g hue, b height above the ground in metres / 2.
#include "deform.gdshaderinc"
global uniform vec3 view_pos;
uniform sampler2D macro_noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D height_map : filter_nearest, repeat_disable;
uniform sampler2D mask_map : filter_linear, repeat_disable;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float ring_begin = 0.0;
uniform float ring_end = 30.0;
// Ferns keep to shaded hollows, grass to the light.
uniform bool fern = false;
// Share of sun-dried colour, and of the clumps that grow.
uniform float dry = 0.0;
uniform float share = 1.0;
uniform vec3 tint_a : source_color = vec3(1.0);
uniform vec3 tint_b : source_color = vec3(1.0);
uniform float gain = 1.5;
const float SIZE = 1024.0;
varying float inst;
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
	vec3 o = MODEL_MATRIX[3].xyz;
	float rnd = hash(floor(o.xz * 32.0));
	float d = distance(o.xz, view_pos.xz) + rnd * 3.0;
	float grow = 1.0 - smoothstep(ring_end - 6.0, ring_end, d);
	if (ring_begin > 0.0) {
		grow *= smoothstep(ring_begin - 1.0, ring_begin + 2.0, d);
	}
	vec4 m = textureLod(mask_map, (o.xz + SIZE * 0.5) / SIZE, 0.0);
	float patches = textureLod(macro_noise, o.xz / 37.0 + (fern ? 0.4 : 0.0), 0.0).r;
	if (fern) {
		grow *= smoothstep(0.50, 0.62, patches + 0.22 * m.b + (rnd - 0.5) * 0.12) * step(m.a, 0.25) * step(0.02, m.r);
	} else {
		grow *= smoothstep(rnd * 0.55, rnd * 0.55 + 0.15, m.r * mix(0.4, 1.9, patches));
	}
	grow *= step(hash(o.zx * 3.0), share);
	inst = rnd;
	if (grow < 0.05) {
		VERTEX = o - vec3(0.0, 500.0, 0.0);
	} else {
		float y = COLOR.b * 2.0 * mix(0.75, 1.3, hash(o.zx * 7.0)) * grow;
		vec3 w = vec3(mix(o.x, VERTEX.x, 0.5 + 0.5 * grow), 0.0, mix(o.z, VERTEX.z, 0.5 + 0.5 * grow));
		// A clump reaches over the edge of the track: thin it there.
		float trail = textureLod(mask_map, (w.xz + SIZE * 0.5) / SIZE, 0.0).a;
		y *= 1.0 - smoothstep(0.25, 0.6, trail);
		float gust = textureLod(macro_noise, o.xz / 60.0 + TIME * vec2(0.03, 0.012), 0.0).r;
		float bend = COLOR.r * COLOR.r * y * (0.05 + 0.5 * max(gust - 0.4, 0.0)) + COLOR.r * 0.006 * sin(TIME * 4.0 + w.x * 5.0);
		w.y = h_at(w.xz) - 0.03 - 0.25 * smoothstep(0.25, 0.6, trail) + y;
		w += vec3(bend, 0.0, bend * 0.5);
		vec2 track = deform_at(w.xz);
		w.y += track.x - y * 0.85 * smoothstep(0.1, 0.5, track.y);
		vec2 away = w.xz - view_pos.xz;
		w.y -= (1.0 - smoothstep(0.15, 0.7, length(away))) * y * 0.6;
		VERTEX = w;
	}
	occ = mix(0.40, 1.0, COLOR.r) * (1.0 - 0.35 * m.b);
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	vec2 px = UV * vec2(textureSize(albedo_tex, 0));
	float mip = max(0.0, 0.5 * log2(max(dot(dFdx(px), dFdx(px)), dot(dFdy(px), dFdy(px)))));
	ALPHA = tex.a * (1.0 + mip * 0.2);
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	float bare = dot(tex.rgb, vec3(0.3, 0.55, 0.15));
	vec3 c = mix(tex.rgb, vec3(bare) * 1.5, dry) * gain * mix(tint_a, tint_b, fract(inst * 7.0 + COLOR.g));
	ALBEDO = c * mix(0.55, 1.0, COLOR.r);
	BACKLIGHT = c * 0.55;
	ROUGHNESS = 0.65;
	SPECULAR = 0.3;
	AO = occ;
	AO_LIGHT_AFFECT = 0.3;
}
