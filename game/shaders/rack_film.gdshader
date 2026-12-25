// Copyright (c) 2026 Bida Sim fork authors.
//
// rack_film.gdshader — the template under the rack, drawn from its measures so its edges
// stay sharp close up: a black plastic strip through the places of the balls, a window
// at each, the light catching its cut edge, a thin shadow where it lies on the cloth.
shader_type spatial;
render_mode unshaded, depth_draw_never;

#include "tonemap.gdshaderinc"
#include "cue_shadow.gdshaderinc"

const float STEP = 0.02858;               // half a ball to the side per row [m]
const float ROW = 0.0495;                 // row to row
const float HALF = 0.0076;                // half width of the strip
const float KNOB = 0.0084;                // and of its rounded corners

varying vec2 p;                           // from the front ball: across, towards the back [m]
varying vec3 at;

void vertex() {
	p = VERTEX.xy;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float bar(vec2 q, vec2 a, vec2 b) {
	vec2 along = b - a;
	return length(q - a - along * clamp(dot(q - a, along) / dot(along, along), 0.0, 1.0));
}

// A window: a small lozenge, `turn` its long axis.
float window(vec2 q, vec2 c, vec2 turn) {
	q -= c;
	q = abs(vec2(dot(q, turn), dot(q, vec2(-turn.y, turn.x))));
	return (q.x * 0.0031 + q.y * 0.0055 - 0.0031 * 0.0055) / length(vec2(0.0031, 0.0055)) - 0.0003;
}

// How far outside the plastic a place is (negative: on it).
float film(vec2 q) {
	q.x = abs(q.x);
	vec2 wing = vec2(3.0 * STEP, 3.0 * ROW);
	vec2 notch = vec2(STEP, 3.0 * ROW);
	vec2 back = vec2(0.0, 4.0 * ROW);
	float d = min(bar(q, vec2(0.0), wing), min(bar(q, wing, notch), bar(q, notch, back))) - HALF;
	float knob = min(length(q), min(length(q - wing), length(q - back))) - KNOB;
	float melt = clamp(0.5 + 0.5 * (d - knob) / 0.0030, 0.0, 1.0);      // one runs into the other
	d = mix(d, knob, melt) - 0.0030 * melt * (1.0 - melt);
	vec2 slant = vec2(0.5, 0.8660);
	float hole = window(q, vec2(0.0), vec2(1.0, 0.0));
	hole = min(hole, window(q, vec2(STEP, ROW), vec2(slant.x, -slant.y).yx * vec2(-1.0, 1.0)));
	hole = min(hole, window(q, vec2(2.0 * STEP, 2.0 * ROW), slant));
	hole = min(hole, window(q, wing, slant));
	hole = min(hole, window(q, notch, vec2(slant.y, slant.x)));
	hole = min(hole, window(q, back, vec2(1.0, 0.0)));
	return max(d, -hole);
}

void fragment() {
	float d = film(p);
	float px = max(fwidth(p.x) + fwidth(p.y), 1e-5) * 0.7;
	float on = clamp(0.5 - d / px, 0.0, 1.0);

	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	// it never lies quite flat
	vec3 n = normalize(vec3(0.012 * sin(p.y * 61.0 + p.x * 23.0), 1.0, 0.012 * sin(p.x * 74.0 - p.y * 17.0)));
	vec3 r = reflect(-v, n);
	float fres = 0.045 + 0.60 * pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 5.0);
	vec2 hit = at.xz + r.xz * 1.05 / max(r.y, 0.03);
	float lamp = max(abs(abs(hit.x) - 0.40) - 0.13, abs(hit.y) - 0.86);
	lamp = 1.0 - smoothstep(-0.16, 0.16, lamp);
	vec3 col = vec3(0.010, 0.010, 0.011) + fres * mix(vec3(0.10, 0.11, 0.14), vec3(1.0, 0.98, 0.94) * 1.3, lamp);
	// the cut edge: half a millimetre that takes the light, brighter when it is wide enough to see
	float edge = (1.0 - smoothstep(0.0002, 0.0006 + px, -d)) * clamp(0.0006 / px, 0.0, 1.0);
	col += vec3(0.055) * edge;
	col *= cue_light(at);

	float shadow = 0.30 * (1.0 - smoothstep(0.0, 0.0007, d)) * clamp(0.0007 / px, 0.0, 1.0);
	ALPHA = mix(shadow, 1.0, on);
	ALBEDO = inverse_aces(col) * on;
}
