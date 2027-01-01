// Copyright (c) 2026 Bida Sim fork authors.
//
// ball.gdshaderinc — polished phenolic ball with art-directed lighting. The scene
// lamps are tuned for the cloth and wash balls out, so the ball lights itself. What
// makes it look polished is what it mirrors: the cloth in its lower half with a sharp
// horizon, the cushions, the other balls as they lie, the lamp and the hall it stands in. The result is pre-distorted by
// the inverse of the ACES tonemapper so the screen shows those colours unchanged.
// Shared by ball.gdshader and ball_ultra.gdshader (ULTRA).

#include "mirror.gdshaderinc"
#include "pocket.gdshaderinc"

uniform int layer = 0;                          // this one's
uniform vec3 stain = vec3(1.0);                  // of the resin
uniform float bounce = 1.0;                     // how much of its colour the cloth throws up at it
uniform float lamps = 1.0;                       // how bright the lamps show on it (0: the app's icon)

#ifdef ULTRA
uniform vec3 cue_tip = vec3(0.0, 100.0, 0.0);
uniform vec3 cue_butt = vec3(0.0, 100.0, 1.0);
uniform vec3 cue_front = vec3(0.62, 0.46, 0.28);      // about the colour of its shaft

// How much of the cue the ray meets (x), how far off (y) and where along it (z).
vec3 cue_met(vec3 w, vec3 r, float spread) {
	vec3 u = cue_butt - cue_tip;
	vec3 o = w - cue_tip;
	float uu = dot(u, u);
	float ur = dot(u, r);
	float s = clamp((dot(o, u) - ur * dot(o, r)) / max(uu - ur * ur, 1e-6), 0.0, 1.0);
	float t = max(dot(u * s - o, r), 0.0);
	s = clamp(dot(o + r * t, u) / uu, 0.0, 1.0);
	float off = length(o + r * t - u * s);
	float px = spread * t + 0.0004;
	return vec3(1.0 - smoothstep(-px, px, off - mix(0.0062, 0.0145, s)), t, s);
}
#endif

void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 w = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 c0 = NODE_POSITION_WORLD;
	vec3 base = texture(paints, vec3(UV, float(layer))).rgb * stain;
	float ndv = clamp(dot(n, v), 0.0, 1.0);

	// The lamp above leaves the belly dark but for what the cloth throws back: that makes it round.
	float lit = smoothstep(-0.52, 0.62, n.y);
#ifdef ULTRA
	lit = mix(lit, min(lamp_light(w, n, c0), 1.12), 0.80);
#endif
	vec3 cloth = 1.0 - exp(-6.0 * cloth_tint);
	vec3 col = base * (vec3(0.012) + 0.95 * bounce * cloth * cloth * (0.5 - 0.5 * n.y) + 1.02 * lit);
	col = max(mix(vec3(dot(col, vec3(0.3, 0.5, 0.2))), col, 1.10), vec3(0.0));      // lacquer deepens a colour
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
	float fres = (0.045 + 0.60 * pow(1.0 - ndv, 5.0));
	vec3 turn = fwidth(r);
	float wide = max(turn.x, max(turn.y, turn.z));
	col = col * (1.0 - fres) + mirrored(w, r, c0, wide) * fres;
	float clear = 1.0;                    // how much of the lamp the cue leaves to be seen
#ifdef ULTRA
	fres = 0.05 + 0.75 * pow(1.0 - ndv, 5.0);
	vec3 met = cue_met(w, r, wide);
	clear = 1.0 - met.x;
	col = mix(col, col * 0.75 + mix(cue_front, vec3(0.05, 0.04, 0.035), smoothstep(0.50, 0.52, met.z)) * (fres + 0.05), met.x);
#endif
	if (r.y > 0.05) {
		// the lamp: two rows of bright panels, or one bright frame
		vec2 hit = w.xz + r.xz * (lamp_y - w.y) / r.y;
		vec2 a = vec2(abs(abs(hit.x) - 0.40) - 0.13, abs(hit.y) - 0.86);
		float pane = 0.02 - (0.215 - abs(fract(hit.y / 0.43) - 0.5) * 0.43);
		float bar = max(a.x, a.y);
		float grid = 0.0;
		if (!ring_lamp && !shades) {
			float thin = max(fwidth(hit.y), 0.004);
			float mid = abs(abs(hit.x) - 0.40) - 0.008;      // and a bar along the middle
			grid = 0.30 * max(smoothstep(-thin, thin, pane), 1.0 - smoothstep(-thin, thin, mid));
		}
		if (ring_lamp) {
			vec2 q = abs(hit) - vec2(0.45, 0.89);
			a = vec2(abs(length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - 0.06) - 0.05);
			bar = a.x;
		}
		if (shades) {
			hit.y -= hit.y < 0.0 ? -0.62 : 0.62;
			a = vec2(length(hit) - 0.19);
			bar = a.x;
		}
		float soft = clamp(fwidth(max(a.x, a.y)), 0.006, 0.3);
		col = mix(col, vec3(1.0, 0.985, 0.96), clear * lamps * 0.80 * (1.0 - grid) * (1.0 - smoothstep(-soft, soft, bar)));
		col += vec3(0.05) * exp(-max(max(a.x, a.y), 0.0) * 6.0);   // haze round them
		// and the little spots under the ceiling of the halls with a frame (club.gd, theatre.gd)
		vec2 up = w.xz + r.xz * (4.5 - w.y) / r.y;
		vec2 cell = abs(fract(up / 2.6) - 0.5) * 2.6;
		float spot = length(cell);
		float px = max(fwidth(up.x) + fwidth(up.y), 0.01);
		float inside = step(3.0, abs(up.x)) * step(abs(up.x), 5.2) * step(abs(up.y), 5.2);
		col += (ring_lamp ? lamps : 0.0) * vec3(0.9) * inside * (1.0 - smoothstep(0.05, 0.05 + px, spot)) * min(0.25 / px, 1.0);
	}

	// down a pocket the light only comes from above, through a hole that gets smaller: what
	// faces the walls goes dark first (the cloth is y = 0)
	float sunk = smoothstep(0.02, -0.05, c0.y - radius);
	float open = pocket_light(w.y);
	col *= mix(1.0, open * mix(0.10, 1.12, smoothstep(-0.25, 1.0, n.y)), sunk) * pocket_open(w);

	ALBEDO = inverse_aces(clamp(col, vec3(0.0), vec3(1.0)));
#ifdef ULTRA
	ALBEDO *= 1.0 + 2.5 * lamps * clear * lamp_seen(w, r) * (0.4 + fres);      // brighter than white: it glows a little
#endif
}
