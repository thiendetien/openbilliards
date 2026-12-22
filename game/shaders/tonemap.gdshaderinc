// Copyright (c) 2026 Bida Sim fork authors.
//
// The inverse of the engine's ACES tonemapper: what an unlit surface has to write for
// the screen to show exactly the colour it means.
uniform float exposure = 1.1;   // must match Environment.tonemap_exposure

vec3 rtt_fit(vec3 v) {
	return (v * (v + 0.0245786) - 0.000090537) / (v * (0.983729 * v + 0.432951) + 0.238081);
}

vec3 inverse_aces(vec3 t) {
	const mat3 to_rrt = mat3(
		vec3(0.59719, 0.35458, 0.04823) * 1.8,
		vec3(0.07600, 0.90834, 0.01566) * 1.8,
		vec3(0.02840, 0.13383, 0.83777) * 1.8);
	const mat3 to_rgb = mat3(
		vec3(1.60475, -0.53108, -0.07367),
		vec3(-0.10208, 1.10813, -0.00605),
		vec3(-0.00327, -0.07276, 1.07602));
	vec3 y = t * rtt_fit(vec3(1.8)).x * inverse(to_rgb);
	y = clamp(y, vec3(0.0), vec3(0.97));
	// solve rtt_fit(x) = y for x (positive root of the quadratic)
	vec3 a = 1.0 - 0.983729 * y;
	vec3 b = 0.0245786 - 0.432951 * y;
	vec3 c = -0.000090537 - 0.238081 * y;
	vec3 x = (-b + sqrt(max(b * b - 4.0 * a * c, vec3(0.0)))) / (2.0 * a);
	return max(x * inverse(to_rrt), vec3(0.0)) / exposure;
}
