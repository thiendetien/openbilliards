// Copyright (c) 2026 Bida Sim fork authors.
//
// ball.gdshader — polished phenolic ball with art-directed lighting. The scene
// lamps are tuned for the cloth and wash balls out, so the ball lights itself. What
// makes it look polished is what it mirrors: the cloth in its lower half with a sharp
// horizon, the cushions, the other balls as they lie, the lamp and the hall it stands in. The result is pre-distorted by
// the inverse of the ACES tonemapper so the screen shows those colours unchanged.
shader_type spatial;
render_mode unshaded;

uniform sampler2DArray paints : source_color, filter_linear_mipmap_anisotropic;   // of every ball
uniform int layer = 0;                          // this one's
uniform float lamp_y = 1.05;                    // world height of the lamp
uniform float radius = 0.028575;
uniform vec3 cloth_tint : source_color = vec3(0.3);
uniform vec2 bed_half = vec2(0.635, 1.27);      // nose to nose, along world x, z
uniform int count = 0;                          // balls to mirror
uniform vec4 balls[10];                         // world centre, 1 = on the table
uniform vec4 lies[10];                          // how each is turned: a quaternion, own frame to world
uniform samplerCube hall : source_color, filter_linear_mipmap;   // from the middle of the bed (tools/hall_mirrors.gd)
uniform vec2 hall_half = vec2(4.7, 5.5);        // about how far off its walls are
uniform bool ring_lamp = false;                 // ArenaLamp's frame, or the studio's two rows of panels

uniform int chalk_count = 0;                    // what the tip has left on the cue ball
uniform vec4 chalk[8];                          // where, in the ball's own frame; w: how much

varying vec3 own;                               // direction from its middle, in its own frame

#include "tonemap.gdshaderinc"
#include "pocket.gdshaderinc"

// What is painted on ball i where it faces `d`. SphereMesh: u round the equator from +z.
vec3 paint_of(int i, vec3 d, float lod) {
	vec3 u = -lies[i].xyz;
	d += 2.0 * cross(u, cross(u, d) + lies[i].w * d);
	vec2 uv = vec2(fract(atan(d.x, d.z) / TAU), acos(clamp(d.y, -1.0, 1.0)) / PI);
	return textureLod(paints, vec3(uv, float(i)), lod).rgb;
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
		return paint_of(other, d, lod) * mix(0.25, 1.0, smoothstep(-1.0, 0.6, d.y));
	}
	// else the inside of a box: the bed below, the cushions round it, the hall above
	vec2 wall = (sign(r.xz) * bed_half - w.xz) / (abs(r.xz) + 1e-5) * sign(r.xz);
	float t_wall = min(wall.x, wall.y);
	float y = w.y + r.y * t_wall;
	if (y < 0.0) {
		vec2 hit = w.xz + r.xz * (w.y / -r.y);
		float d = length(hit - c0.xz) / radius;
		return cloth * (1.0 - 0.92 * pow(1.0 - smoothstep(0.0, 1.12, d), 1.2));   // its own shadow
	}
	float px = fwidth(y) + 0.0005;
	vec2 far = (sign(r.xz) * hall_half - w.xz) / (abs(r.xz) + 1e-5) * sign(r.xz);
	vec3 there = w + r * min(far.x, far.y);
	vec3 around = textureLod(hall, there, log2(max(spread * 163.0, 1.0))).rgb;
	return mix(cloth * 0.5, around, smoothstep(0.04 - px, 0.04 + px, y));
}

float hash(vec3 p) {
	p = fract(p * 0.3183 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// How much chalk lies here: a dab some 4 mm across, ragged, with a little dust round it.
float chalked(vec3 d) {
	float most = 0.0;
	float mm = radius * 1000.0;
	for (int i = 0; i < chalk_count; i++) {
		float off = distance(d, chalk[i].xyz) * mm;
		if (off < 4.5) {
			vec3 q = d * mm + chalk[i].yzx * 40.0;
			float grit = 0.6 * noise(q * 1.3) + 0.4 * noise(q * 3.7);
			float dab = 1.0 - smoothstep(1.5, 2.5, off + (grit - 0.5) * 2.6);
			float dust = 0.45 * (1.0 - smoothstep(1.5, 4.5, off)) * smoothstep(0.35, 0.75, grit);
			most = max(most, max(dab * (0.62 + 0.38 * grit), dust) * chalk[i].w);
		}
	}
	return most;
}

void vertex() {
	own = VERTEX;
}

void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 w = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 c0 = NODE_POSITION_WORLD;
	vec3 base = texture(paints, vec3(UV, float(layer))).rgb;
	float dull = chalk_count > 0 ? chalked(normalize(own)) : 0.0;
	base = mix(base, vec3(0.030, 0.170, 0.360), min(1.1 * dull, 0.94));
	float ndv = clamp(dot(n, v), 0.0, 1.0);

	// lamp above, light thrown back by the cloth below
	float lit = smoothstep(-0.95, 0.75, dot(n, normalize(vec3(0.1, 1.0, 0.2))));
	vec3 cloth = 1.0 - exp(-6.0 * cloth_tint);
	vec3 col = base * mix(vec3(0.12) + 0.18 * cloth, vec3(1.08), lit);
	// no light gets in where it touches the cloth or a neighbour
	col *= mix(0.12, 1.0, smoothstep(-1.0, -0.4, n.y + max(c0.y - radius, 0.0) * 40.0));
	for (int i = 0; i < count; i++) {
		vec3 c = balls[i].xyz - w;
		float d2 = dot(c, c);
		if (balls[i].w > 0.5 && distance(balls[i].xyz, c0) > radius && d2 < 0.02) {
			col *= 1.0 - 0.75 * max(dot(n, c), 0.0) / sqrt(d2) * min(radius * radius / d2, 1.0);
		}
	}

	// clear polished coat
	vec3 r = reflect(-v, n);
	float fres = (0.07 + 0.55 * pow(1.0 - ndv, 3.5)) * (1.0 - 0.8 * dull);
	vec3 turn = fwidth(r);
	col = col * (1.0 - fres) + mirrored(w, r, c0, max(turn.x, max(turn.y, turn.z))) * fres;
	if (r.y > 0.05) {
		// the lamp: two rows of bright panels, or one bright frame
		vec2 hit = w.xz + r.xz * (lamp_y - w.y) / r.y;
		vec2 a = vec2(abs(abs(hit.x) - 0.40) - 0.13, abs(hit.y) - 0.86);
		float pane = 0.02 - (0.215 - abs(fract(hit.y / 0.43) - 0.5) * 0.43);
		float bar = max(max(a.x, a.y), pane);
		if (ring_lamp) {
			vec2 q = abs(hit) - vec2(0.45, 0.89);
			a = vec2(abs(length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - 0.06) - 0.05);
			bar = a.x;
		}
		float soft = clamp(fwidth(max(a.x, a.y)), 0.006, 0.3);
		col = mix(col, vec3(1.0), 0.93 * (1.0 - 0.75 * dull) * (1.0 - smoothstep(-soft, soft, bar)));
		col += vec3(0.05) * exp(-max(max(a.x, a.y), 0.0) * 6.0);   // haze round them
		// and the little spots under the ceiling
		vec2 up = w.xz + r.xz * (4.5 - w.y) / r.y;
		vec2 cell = abs(fract(up / 2.6) - 0.5) * 2.6;
		float spot = length(cell);
		float px = max(fwidth(up.x) + fwidth(up.y), 0.01);
		float inside = step(3.0, abs(up.x)) * step(abs(up.x), 5.2) * step(abs(up.y), 5.2);
		col += vec3(0.9) * inside * (1.0 - smoothstep(0.05, 0.05 + px, spot)) * min(0.25 / px, 1.0);
	}

	// down a pocket the light only comes from above, through a hole that gets smaller: what
	// faces the walls goes dark first (the cloth is y = 0)
	float sunk = smoothstep(0.02, -0.05, c0.y - radius);
	float open = pocket_light(w.y);
	col *= mix(1.0, open * mix(0.10, 1.12, smoothstep(-0.25, 1.0, n.y)), sunk) * pocket_open(w);

	ALBEDO = inverse_aces(clamp(col, vec3(0.0), vec3(1.0)));
}
