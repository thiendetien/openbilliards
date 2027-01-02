// Copyright (c) 2026 Bida Sim fork authors.
//
// leather.gdshaderinc — the pebbles of leather, for the Ultra level. World space.
#include "pocket.gdshaderinc"
uniform sampler2D hide : repeat_enable, filter_linear_mipmap_anisotropic;      // tools/ultra_skins.py

// unrolled round the pocket next to it: metres round, metres out and down
vec2 on_hide(vec3 p) {
	vec2 a = abs(p.xz);
	vec2 to = a - (a.y > 0.5 ? CORNER : SIDE);
	return vec2(atan(to.y, to.x) * 0.060, length(to) - p.y) / 0.050;
}

float pebble(vec3 p) {
	return texture(hide, on_hide(p)).r;
}

// The normal of a pebbled surface: from how its height changes from pixel to pixel.
vec3 pebbled(vec3 n, vec3 p, float much) {
	vec2 q = on_hide(p);
	vec2 dx = dFdx(q);
	dx.x -= round(dx.x / 7.5398) * 7.5398;      // where the unrolled hide begins again
	vec2 dy = dFdy(q);
	dy.x -= round(dy.x / 7.5398) * 7.5398;
	float h = textureGrad(hide, q, dx, dy).r;
	float hx = (textureGrad(hide, q + dx, dx, dy).r - h) * 0.0006 * much;
	float hy = (textureGrad(hide, q + dy, dx, dy).r - h) * 0.0006 * much;
	vec3 px = dFdx(p);
	vec3 py = dFdy(p);
	vec3 r1 = cross(py, n);
	vec3 r2 = cross(n, px);
	float det = dot(px, r1);
	return normalize(abs(det) * n - sign(det) * (hx * r1 + hy * r2));
}
