// Copyright (c) 2026 Bida Sim fork authors.
//
// liner.gdshaderinc — leather inside the pockets: dark grey at the rim, darker the deeper,
// but light enough that the bottom is seen, and the shadow of a ball that drops in.

uniform float radius = 0.028575;
uniform int count = 0;
uniform vec4 balls[16];      // world centre, 1 = there

#ifdef ULTRA
#include "leather.gdshaderinc"
#else
#include "pocket.gdshaderinc"
#endif

const float MOUTH_AT = 0.036;      // how high it is above the bed [m]

varying vec3 at;
varying vec3 out_n;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;      // the bed is at height 0
	out_n = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec3 n = normalize(out_n);
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	n = dot(n, v) < 0.0 ? -n : n;
#ifdef ULTRA
	vec3 flat_n = n;
	n = pebbled(n, at, 0.8);
#endif
	float deep = pocket_light(at.y);
	// The lamp only reaches the rim: seen from low down all there is to see of a pocket is the
	// wall between the rim and the bed, and that is dark already.
	float below = max(MOUTH_AT - at.y, 0.0) / 0.021;
	float light = mix(1.0 * deep * deep * deep, 1.7 * deep, smoothstep(0.3, 0.9, n.y)) * pocket_open(at);
	light *= mix(0.07, 1.0, 1.0 / (1.0 + below * below));
	for (int i = 0; i < count; i++) {
		vec3 c = balls[i].xyz - at;
		if (balls[i].w < 0.5 || balls[i].y > 0.05 || dot(c, c) > 0.03) {
			continue;
		}
		// it is in the way of the light from above
		float h = max(c.y, 0.0);
		float soft = 0.35 * radius + h * 0.35;
		light *= 1.0 - 0.8 * step(0.0, c.y) * (1.0 - smoothstep(radius - soft, radius + soft, length(c.xz))) / (1.0 + h * 9.0);
		// and dark where it touches
		light *= 1.0 - 0.8 * max(dot(n, normalize(c)), 0.0) * min(radius * radius / dot(c, c), 1.0);
	}
#ifdef ULTRA
	// light comes down from over the table, so what leans that way is brighter
	vec3 down = normalize(vec3(-at.x, 1.1, -at.z * 0.6));
	light *= clamp(1.0 + 2.6 * (dot(n, down) - dot(flat_n, down)), 0.2, 2.6) * (0.72 + 0.42 * pebble(at));
	ALBEDO = vec3(0.037, 0.0325, 0.0300) * light;
#else
	ALBEDO = vec3(0.034, 0.0325, 0.033) * light;
#endif
}
