// Per-instance level of detail with a dithered cross-fade.
// Uses the player camera (global uniform), so shadow passes pick the same level.
global uniform vec3 view_pos;
uniform float lod_begin = 0.0;
uniform float lod_end = 1e6;
const float LOD_BAND = 6.0;

// x: fade in at lod_begin, y: fade in of the next level at lod_end.
vec2 lod_fade(vec3 origin) {
	float d = distance(origin.xz, view_pos.xz);
	return vec2(lod_begin <= 0.0 ? 1.0 : smoothstep(lod_begin, lod_begin + LOD_BAND, d),
			smoothstep(lod_end, lod_end + LOD_BAND, d));
}

bool lod_hidden(vec2 fade) {
	return fade.x <= 0.0 || fade.y >= 1.0;
}

bool lod_discard(vec2 fade, vec2 pixel) {
	float n = fract(52.9829189 * fract(dot(pixel, vec2(0.06711056, 0.00583715))));
	return n >= fade.x || n < fade.y;
}
