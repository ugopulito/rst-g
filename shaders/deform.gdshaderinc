// Wheel tracks written by scripts/ground_deform.gd. R: height offset, G: churned earth.
uniform sampler2D deform_map : filter_linear, repeat_enable;
uniform vec2 patch_centre = vec2(1e6);
const float DEFORM_WINDOW = 81.92;
const float DEFORM_CELL = 0.08;

// x: offset in metres, y: churn. Fades out before the window wraps.
vec2 deform_at(vec2 xz) {
	float fade = 1.0 - smoothstep(24.0, 30.0, distance(xz, patch_centre));
	vec2 t = textureLod(deform_map, xz / DEFORM_WINDOW, 0.0).rg;
	return vec2((t.r - 0.50196) * 0.5, t.g) * fade;
}
