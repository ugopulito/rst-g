// Layered red sandstone, projected from the sides and the top. Shared by the cliffs
// and the steep parts of the ground, so that one melts into the other.
uniform sampler2D rock_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D slab_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D slab_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

vec3 bent(vec3 t) {
	vec2 xy = t.xy * 2.0 - 1.0;
	return vec3(xy, sqrt(max(1.0 - dot(xy, xy), 0.0)));
}

// Needs macro_noise, declared by the shader. p: world place, n: world normal. bumpy: world normal with the relief of the rock.
vec3 sandstone(vec3 p, vec3 n, float dist, out vec3 bumpy) {
	vec3 w = pow(abs(n), vec3(4.0));
	w.y *= 0.7;
	w /= w.x + w.y + w.z;
	float near = 1.0 - smoothstep(15.0, 90.0, dist);
	vec2 warp = vec2(texture(macro_noise, p.xz / 60.0).r, 0.0) * 0.6;
	vec2 ux = vec2(p.z, -p.y);
	vec2 uz = vec2(p.x, -p.y);
	vec3 side = w.x * mix(texture(rock_diff, ux / 31.0 + warp).rgb, texture(rock_diff, ux / 6.5).rgb, 0.35 + 0.4 * near)
			+ w.z * mix(texture(rock_diff, uz / 31.0 + warp + 0.4).rgb, texture(rock_diff, uz / 6.5).rgb, 0.35 + 0.4 * near);
	vec3 top = mix(texture(slab_diff, p.xz / 19.0 + 0.2).rgb, texture(slab_diff, p.xz / 4.1).rgb, 0.35 + 0.4 * near);

	// Beds: their colour follows the height, gently folded.
	float bed = p.y + 9.0 * texture(macro_noise, p.xz / 420.0).r;
	float a = texture(macro_noise, vec2(bed / 118.0, 0.31)).r;
	float b = texture(macro_noise, vec2(bed / 27.0, 0.77)).r;
	vec3 hue = mix(vec3(0.93, 0.62, 0.45), vec3(1.30, 0.98, 0.78), smoothstep(0.40, 0.66, a));
	hue *= 0.80 + 0.40 * smoothstep(0.35, 0.65, b);
	// Desert varnish: dark streaks running down the walls.
	float along = dot(p.xz, vec2(-n.z, n.x) / max(length(n.xz), 0.01));
	float streak = texture(macro_noise, vec2((p.x + p.z) / 34.0, p.y / 330.0)).r * 0.6 + texture(macro_noise, vec2((p.x - p.z) / 9.0, p.y / 150.0)).r * 0.4;
	float varnish = smoothstep(0.50, 0.68, streak) * smoothstep(0.55, 0.15, abs(n.y));
	vec3 col = side * hue * mix(vec3(1.0), vec3(0.50, 0.44, 0.43), varnish * 0.75);
	float lum = dot(top, vec3(0.35, 0.5, 0.15));
	col += w.y * mix(top, vec3(lum) * vec3(1.45, 1.02, 0.74), 0.55) * 1.7;

	// Grain of the rock within reach.
	float close = 1.0 - smoothstep(8.0, 32.0, dist);
	vec2 gx = vec2(texture(rock_diff, ux / 1.9 + 0.3).g, texture(rock_diff, uz / 1.9 + 0.7).g);
	col *= mix(1.0, 0.55 + 2.2 * (w.x * gx.x + w.z * gx.y + w.y * texture(slab_diff, p.xz / 1.3).g), close * 0.7);
	vec3 tx = bent(mix(texture(rock_nor, ux / 31.0 + warp).rgb, texture(rock_nor, ux / 6.5).rgb, 0.3 + 0.5 * near));
	vec3 tz = bent(mix(texture(rock_nor, uz / 31.0 + warp + 0.4).rgb, texture(rock_nor, uz / 6.5).rgb, 0.3 + 0.5 * near));
	vec3 ty = bent(texture(slab_nor, p.xz / 4.1).rgb);
	const float BUMP = 1.3;
	// Each picture bends the normal along its own two axes; V runs downwards.
	bumpy = normalize(n + BUMP * (w.x * vec3(0.0, tx.y, tx.x) + w.z * vec3(tz.x, tz.y, 0.0) + w.y * near * vec3(ty.x, 0.0, -ty.y)));
	return col;
}
