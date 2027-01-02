// Copyright (c) 2026 Bida Sim fork authors.
//
// mirror.gdshaderinc — what stands round a polished thing on the table, and the light of the lamp
// on it: the balls, the cloth, the cushions, the hall. For the balls and, on the Ultra level, the cue.

uniform sampler2DArray paints : source_color, filter_linear_mipmap_anisotropic;   // of every ball
uniform float lamp_y = 1.05;                    // world height of the lamp
uniform float radius = 0.028575;
uniform vec3 cloth_tint : source_color = vec3(0.3);
uniform vec2 bed_half = vec2(0.635, 1.27);      // nose to nose, along world x, z
uniform int count = 0;                          // balls to mirror
uniform vec4 balls[16];                         // world centre, 1 = on the table
uniform vec4 lies[16];                          // how each is turned: a quaternion, own frame to world
uniform int paint[16];                          // and its layer in `paints`
uniform samplerCube hall : source_color, filter_linear_mipmap;   // from the middle of the bed (tools/hall_mirrors.gd)
uniform vec2 hall_half = vec2(4.7, 5.5);        // about how far off its walls are
uniform bool shades = false;                    // two round lamps
uniform bool ring_lamp = false;                 // ArenaLamp's frame, or the studio's two rows of panels

#include "tonemap.gdshaderinc"

#ifdef ULTRA
#ifdef QUICK                                    // the High level: fewer, and wider, pieces
const int LAMP = 6;
const float WIDE = 0.17;
const float ENDS = 0.80;
#else
const int LAMP = 16;
const float WIDE = 0.10;
const float ENDS = 0.92;
#endif
// One of LAMP places all over the lamp.
vec3 lamp_piece(int i) {
	if (shades) {
		float a = float(i) * 2.0 * TAU / float(LAMP);
		return vec3(cos(a) * 0.12, lamp_y, (float(i / (LAMP / 2)) * 2.0 - 1.0) * 0.62 + sin(a) * 0.12);
	}
	float half_way = float(LAMP / 2 - 1) * 0.5;
	return vec3((float(i & 1) * 2.0 - 1.0) * 0.45, lamp_y, (float(i >> 1) - half_way) / half_way * ENDS);
}

// The lamp's light on something at w facing n, 1: right under it facing up. The balls keep it off, but not the ball at `own`.
float lamp_light(vec3 w, vec3 n, vec3 own) {
	// only the few balls near enough to keep any of it off
	vec3 by[16];
	int some = 0;
	for (int k = 0; k < count; k++) {
		vec3 c = balls[k].xyz - w;
		if (balls[k].w > 0.5 && dot(c, c) < 0.09 && distance(balls[k].xyz, own) > radius) {
			by[some++] = c;
		}
	}
	float sum = 0.0;
	for (int i = 0; i < LAMP; i++) {
		vec3 to = lamp_piece(i) - w;
		float d2 = dot(to, to);
		float far = sqrt(d2);
		to /= far;
		float open = 1.0;
		for (int k = 0; k < some; k++) {
			vec3 c = by[k];
			float along = dot(c, to);
			if (along < 0.0) {
				continue;
			}
			float past = sqrt(max(dot(c, c) - along * along, 0.0));
			float soft = 0.003 + WIDE * along;
			open *= smoothstep(radius - soft, radius + soft, past);
		}
		sum += max(dot(n, to) + 0.28, 0.0) / 1.28 * max(to.y, 0.0) / d2 * open;
	}
	return sum / float(LAMP) * 3.3;
}

// Does the lamp show in the direction r from w? `soft`: how blurred its edge is [m].
float lamp_blurred(vec3 w, vec3 r, float soft) {
	if (r.y < 0.05) {
		return 0.0;
	}
	vec2 hit = w.xz + r.xz * (lamp_y - w.y) / r.y;
	if (shades) {
		hit.y -= hit.y < 0.0 ? -0.62 : 0.62;
		return 1.0 - smoothstep(0.19 - soft, 0.19 + soft, length(hit));
	}
	vec2 a = abs(hit) - vec2(0.45, 0.89);
	float ring = abs(length(max(a, vec2(0.0))) + min(max(a.x, a.y), 0.0) - 0.06) - 0.05;
	if (!ring_lamp) {
		ring = max(abs(abs(hit.x) - 0.40) - 0.13, abs(hit.y) - 0.86);
	}
	return 1.0 - smoothstep(-soft, soft, ring);
}

float lamp_seen(vec3 w, vec3 r) {
	return lamp_blurred(w, r, 0.02);
}

#endif

// What is painted on ball i where it faces `d`. SphereMesh: u round the equator from +z.
vec3 paint_of(int i, vec3 d, float lod) {
	vec3 u = -lies[i].xyz;
	d += 2.0 * cross(u, cross(u, d) + lies[i].w * d);
	vec2 uv = vec2(fract(atan(d.x, d.z) / TAU), acos(clamp(d.y, -1.0, 1.0)) / PI);
	return textureLod(paints, vec3(uv, float(paint[i])), lod).rgb;
}

// what the ball mirrors, worked out ray by ray (world space, y up, cloth at y = 0);
// `spread`: how far the ray of the next pixel turns away
vec3 mirrored(vec3 w, vec3 r, vec3 c0, float spread) {
	vec3 cloth = 1.0 - exp(-6.0 * cloth_tint);      // about as bright as the screen shows it
	// another ball?
	float near = 1e9;
	int other = -1;
	for (int i = 0; i < count; i++) {
		vec3 c = balls[i].xyz - w;
		float b = dot(c, r);
		float d2 = dot(c, c) - b * b;
		if (balls[i].w < 0.5 || distance(balls[i].xyz, c0) < radius || b < 0.0 || d2 > radius * radius) {
			continue;
		}
		float t = b - sqrt(radius * radius - d2);
		if (t < near) {
			near = t;
			other = i;
		}
	}
	if (other >= 0) {
		vec3 d = (w + r * near - balls[other].xyz) / radius;
		float lod = log2(max(near * spread / radius * 163.0, 1.0));      // 163 texels to the radian
#if defined(ULTRA) && !defined(QUICK)
		vec3 there = w + r * near;
		vec3 seen = paint_of(other, d, lod) * (0.10 + 0.95 * lamp_light(there, d, balls[other].xyz) + 0.5 * cloth * (0.5 - 0.5 * d.y));
		seen *= mix(0.15, 1.0, smoothstep(-1.0, -0.4, d.y));
		return mix(seen, vec3(1.6), 0.75 * lamp_seen(there, reflect(r, d)));
#elif defined(ULTRA)
		return mix(paint_of(other, d, lod) * mix(0.25, 1.0, smoothstep(-1.0, 0.6, d.y)), vec3(1.6), 0.75 * lamp_seen(w + r * near, reflect(r, d)));
#else
		return paint_of(other, d, lod) * mix(0.25, 1.0, smoothstep(-1.0, 0.6, d.y));
#endif
	}
	// else the inside of a box: the bed below, the cushions round it, the hall above
	vec2 wall = (sign(r.xz) * bed_half - w.xz) / (abs(r.xz) + 1e-5) * sign(r.xz);
	float t_wall = min(wall.x, wall.y);
	float y = w.y + r.y * t_wall;
	if (y < 0.0) {
		vec2 hit = w.xz + r.xz * (w.y / -r.y);
		float d = length(hit - c0.xz) / radius;
#if defined(ULTRA) && !defined(QUICK)
		cloth *= mix(0.25, 1.15, lamp_light(vec3(hit.x, 0.001, hit.y), vec3(0.0, 1.0, 0.0), c0));
#endif
		return cloth * (1.0 - 0.92 * pow(1.0 - smoothstep(0.0, 1.12, d), 1.2));   // its own shadow
	}
	float px = fwidth(y) + 0.0005;
	vec2 far = (sign(r.xz) * hall_half - w.xz) / (abs(r.xz) + 1e-5) * sign(r.xz);
	vec3 there = w + r * min(far.x, far.y);
	vec3 around = textureLod(hall, there, log2(max(spread * 163.0, 1.0))).rgb;
	around *= 1.0 - 0.9 * smoothstep(0.50, 0.68, normalize(there).y);      // the lamps up there are drawn by fragment()
	return mix(cloth * 0.5, around, smoothstep(0.04 - px, 0.04 + px, y));
}
