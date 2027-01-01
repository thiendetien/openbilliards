// Copyright (c) 2026 Bida Sim fork authors.
//
// liner.gdshaderinc — leather inside the pockets: lit at the back, dark at the sides and the
// deeper the darker, the bottom just to be seen, and the shadow of a ball that drops in.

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
	// Where on the round wall: the lamp is over the table, so it reaches down the wall at the back
	// and leaves the sides dark. That, and seams running down together, make it round and deep.
	vec2 a = abs(at.xz);
	bool corner = a.y > 0.5;
	vec2 from = a - (corner ? CORNER : SIDE);
	vec2 back = corner ? vec2(0.7071) : vec2(1.0, 0.0);
	vec2 to = normalize(from + vec2(1e-6));
	float round_it = atan(to.x * back.y - to.y * back.x, dot(to, back));      // 0: at the back
	float faces = smoothstep(-0.45, 1.0, dot(to, back));
	faces *= faces;
	float below = max(MOUTH_AT - at.y, 0.0);
	float reach = below / mix(0.009, 0.021, faces);
	float light = mix(0.06, 1.35, faces) * mix(0.20 * faces, 1.0, 1.0 / (1.0 + reach * reach));
	light *= mix(0.25, 1.0, smoothstep(0.001, 0.011, below));                 // under the collar
	// three pieces of leather sewn together
	float seam = abs(abs(round_it) - 0.62);
	light *= 1.0 - 0.45 * (1.0 - smoothstep(0.012, 0.030 + min(fwidth(seam), 0.05), seam));
	// the leather ends under the bed, in a cup of something harder
	light *= 1.0 - 0.30 * smoothstep(-0.020, -0.023, at.y);
	light += 0.16 * faces * exp(-pow((at.y + 0.0205) / 0.0011, 2.0));
	float floor_here = smoothstep(0.3, 0.9, n.y) * smoothstep(-0.08, -0.12, at.y);
	light = mix(light, 0.42 * (1.0 - 0.95 * smoothstep(0.015, 0.060, length(from + back * 0.012))), floor_here);
	light *= pocket_open(at);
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
