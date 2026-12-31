// Copyright (c) 2026 Bida Sim fork authors.
//
// street_wet.gdshader — the ground of the pool hall on the rainy street: cement tiles,
// polished by feet and damp in patches, and the road outside, which the rain never leaves
// alone. Both mirror the hall, the signs across and the lamps (film.gdshaderinc).
shader_type spatial;
render_mode unshaded, shadows_disabled;

#include "film.gdshaderinc"

uniform sampler2D light : filter_linear_mipmap, repeat_disable;       // sqrt(light / bright), as baked
uniform float bright = 1.0;
uniform sampler2D tile : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform bool road = false;
const vec3 TILE = vec3(0.318, 0.271, 0.184);          // the mean of the tile: street.py baked with it

varying vec3 p;

void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// 1 where the way from p along l, up to `high`, is clear of the table
float past_table(vec3 l, float soft) {
	vec2 q = p.xz + l.xz * (0.64 / max(l.y, 0.01));
	vec2 e = abs(q) - vec2(0.76, 1.40);
	return smoothstep(-soft, soft, max(e.x, e.y));
}

void fragment() {
	vec3 c = texture(light, UV).rgb;
	c *= c * bright;
	if (!road) {
		c *= texture(tile, p.xz / 0.40).rgb / TILE;
	}
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float damp = textureLod(noise, p.xz * 0.16, 2.5).r;
	float rough = mix(road ? 0.12 : 0.19, 0.36, smoothstep(0.32, 0.66, damp));
	vec2 bump = vec2(0.0);
	if (road) {
		// drops: rings that open and fade, each cell in its own time
		for (int k = 0; k < 2; k++) {
			vec2 q = p.xz * (k == 0 ? 3.1 : 4.7) + float(k) * 7.3;
			vec2 cell = floor(q);
			vec3 h = fract(sin(vec3(dot(cell, vec2(127.1, 311.7)), dot(cell, vec2(269.5, 183.3)), dot(cell, vec2(419.2, 371.9)))) * 43758.5);
			float t = fract(TIME * (0.9 + 0.5 * h.z) + h.x);
			vec2 d = q - cell - 0.3 - 0.4 * h.xy;
			float r = length(d);
			bump += d / (r + 0.01) * sin((r - t * 0.45) * 55.0) * smoothstep(0.09, 0.0, abs(r - t * 0.45)) * (1.0 - t) * 0.12;
		}
	}
	vec3 n = normalize(vec3(bump.x, 1.0, bump.y));
	vec3 r = reflect(-v, n);
	r.y = max(r.y, 0.02);
	float a = rough * rough;
	// a rough floor draws what it mirrors out towards the eye: across by a * v.y, along by a
	float mip = 8.0 + log2(a * max(v.y, 0.55) + 0.004);
	vec3 there = vec3(0.0);
	float tilt = a * 1.3;
	for (float k = -2.0; k < 2.5; k += 1.0) {
		vec3 q = normalize(vec3(r.x, max(r.y + k * tilt * 1.25, 0.015), r.z));
		float clear = road ? 1.0 : past_table(q, 0.03 + 0.5 * a);
		there += around(p, q, mip) * mix(0.03, 1.0, clear) * exp(-0.35 * k * k);
	}
	there /= 2.90 * 0.72;       // (the blur spreads the signs thinner than Blender does)
	float fres = 0.04 + (1.0 - rough - 0.04) * pow(1.0 - clamp(v.y, 0.0, 1.0), 5.0);
	c += there * fres;
	if (road) {
		for (int k = 0; k < 3; k++) {
			c += glint(vec3(k == 0 ? -4.77 : (k == 1 ? 5.57 : 12.6), 4.88, -11.9) - p, STREET, 0.15, n, v, rough);
		}
	} else {
		for (float e = -0.62; e < 1.0; e += 1.24) {
			vec3 to = vec3(0.0, 1.03, e) - p;
			c += glint(to, WARM, 0.06, n, v, rough) * past_table(normalize(to), 0.05);
		}
	}
	// the signs across the street, green and orange, and the white light of the kitchen
	for (int k = 0; k < 3; k++) {
		vec3 to = (k == 0 ? vec3(-1.7, 3.48, -12.8) : (k == 1 ? vec3(2.8, 3.48, -12.8) : vec3(0.4, 1.48, -12.8))) - p;
		vec3 power = k == 0 ? vec3(0.72, 5.37, 4.44) : (k == 1 ? vec3(9.55, 1.91, 0.48) : vec3(3.82, 4.30, 4.77));
		float clear = 1.0;
		if (!road) {                       // through the way out, and past the table
			vec3 door = p + to * ((ROOM_LOW.z - p.z) / to.z);
			clear = smoothstep(LINTEL + 0.1, LINTEL - 0.1, door.y) * smoothstep(3.3, 3.1, abs(door.x)) * past_table(normalize(to), 0.05);
		}
		c += glint(to, power * 0.35, 0.4, n, v, rough) * clear;
	}
	ALBEDO = develop(c);
}
