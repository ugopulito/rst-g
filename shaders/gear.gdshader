shader_type spatial;
render_mode cull_disabled;
// Bike and rider surfaces. Patterns and dirt are computed from the rest position
// stored in the UVs, so nothing needs a texture and mud sticks when limbs move.
uniform vec3 base : source_color = vec3(0.5);
uniform vec3 trim : source_color = vec3(0.8);
uniform vec3 accent : source_color = vec3(0.9, 0.3, 0.05);
uniform float metal = 0.0;
uniform float rough = 0.5;
// 0 plain, 1 bodywork, 2 jersey, 3 trousers, 4 helmet, 5 seat or glove grain.
uniform int pattern = 0;
// Jersey: 0 chevrons, 1 hoops, 2 plain, 3 checkers.
uniform int style = 0;
uniform float cloth = 0.0;
// Height span over which mud climbs, in metres from the ground.
uniform float mud_top = 1.1;
uniform float glow = 0.0;
// Tyres only: plane of the ground under the wheel (normal, offset), zero when off.
uniform vec4 floor_plane = vec4(0.0);
global uniform float bike_mud;
global uniform float bike_wet;
varying vec3 rest;

float hash(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	// x across, y along, z up; the glTF exporter flips V.
	rest = vec3(UV.x, UV2.x, 1.0 - UV.y);
	if (floor_plane.y > 0.0) {
		// Flat where it meets the ground, sidewalls bulging just above.
		vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float h = dot(floor_plane.xyz, w) - floor_plane.w;
		vec3 axle = normalize(MODEL_MATRIX[0].xyz);
		w += axle * sign(VERTEX.x) * 0.012 * (1.0 - smoothstep(0.0, 0.07, abs(h))) * smoothstep(0.005, 0.03, abs(VERTEX.x));
		w -= floor_plane.xyz * min(h, 0.0) * 0.9;
		VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	}
}

float band(float v, float a, float b) {
	float w = fwidth(v) + 1e-5;
	return smoothstep(a - w, a + w, v) * (1.0 - smoothstep(b - w, b + w, v));
}

void fragment() {
	vec3 c = base;
	float r = rough;
	float ax = abs(rest.x);
	if (pattern == 1) {
		float slant = rest.z - 0.55 * rest.y;
		c = mix(c, trim, band(slant, 0.60, 0.645));
		c = mix(c, accent, band(slant, 0.655, 0.668));
	} else if (pattern == 2) {
		// Darker sleeves, chevrons over the chest.
		float sleeve = band(ax * 0.7 + (1.45 - rest.z) * 0.7, 0.20, 9.0) * step(0.17, ax);
		if (style == 0) {
			c = mix(c, trim, band(rest.z + ax * 0.55, 1.33, 1.375));
			c = mix(c, accent, band(rest.z + ax * 0.55, 1.295, 1.318));
		} else if (style == 1) {
			c = mix(c, trim, band(rest.z, 1.32, 1.37) + band(rest.z, 1.18, 1.23));
			c = mix(c, accent, band(rest.z, 1.26, 1.29));
		} else if (style == 3) {
			vec2 sq = rest.xz / 0.055;
			vec2 w = fwidth(sq) + 1e-4;
			vec2 tri = 2.0 * (abs(fract((sq - 0.5 * w) * 0.5) - 0.5) - abs(fract((sq + 0.5 * w) * 0.5) - 0.5)) / w;
			c = mix(c, trim, (0.5 - 0.5 * tri.x * tri.y) * band(rest.z, 1.17, 1.39));
		}
		c = mix(c, trim * 0.95, sleeve);
		float along = (ax - rest.z) * 0.7071;
		c = mix(c, base, band(along, -0.50, -0.44) * sleeve);
		c = mix(c, base * 0.35, band(rest.z, 1.495, 9.0));
	} else if (pattern == 3) {
		c = mix(c, trim, band(rest.z + rest.y * 0.8, 0.60, 0.64) * step(0.05, ax));
		c = mix(c, accent, band(rest.z + rest.y * 0.8, 0.655, 0.667) * step(0.05, ax));
	} else if (pattern == 4) {
		float curve = rest.z - 0.35 * rest.y - 0.25 * ax;
		c = mix(c, trim, band(curve, 1.70, 1.76));
		c = mix(c, accent, band(curve, 1.772, 1.784));
	}
	vec3 p = rest;
	float near = 1.0 - smoothstep(2.0, 9.0, length(VERTEX));
	if (cloth > 0.0) {
		vec3 q = p * 900.0;
		float weave = sin(q.x) * sin(q.z + q.y);
		c *= 1.0 + 0.10 * weave * cloth * near;
		c *= 0.88 + 0.24 * vnoise(p * 16.0);
	}
	// Dust first, then wet mud thrown up from the wheels.
	float grain = vnoise(p * 21.0) * 0.55 + vnoise(p * 63.0) * 0.30 + vnoise(p * 190.0) * 0.15;
	float low = 1.0 - smoothstep(0.1, mud_top, p.z);
	c = mix(c, vec3(0.27, 0.165, 0.09), clamp(0.10 + 0.25 * low, 0.0, 1.0) * grain);
	float cover = bike_mud * (0.30 + 0.42 * low);
	float mud = smoothstep(0.98 - cover, 1.10 - cover, grain * 0.75 + 0.22);
	vec3 earth = mix(vec3(0.125, 0.074, 0.042), vec3(0.23, 0.145, 0.085), vnoise(p * 45.0)) * mix(1.0, 0.72, bike_wet);
	c = mix(c, earth, mud);
	r = mix(r, mix(0.9, 0.35, bike_wet), mud);
	r = mix(r, r * 0.6, bike_wet * 0.5);
	ALBEDO = c;
	METALLIC = metal * (1.0 - mud);
	ROUGHNESS = clamp(r + 0.12 * (grain - 0.5), 0.05, 1.0);
	SPECULAR = 0.5;
	EMISSION = vec3(1.0, 0.92, 0.75) * glow;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
