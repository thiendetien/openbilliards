// Copyright (c) 2026 Bida Sim fork authors.
//
// cue.gdshader — a turned, lacquered cue. Lights itself like the balls do, so shaft
// and balls match. COLOR is the paint of a piece (sRGB), UV = (round, metres from the
// tip), UV2 = (what it is made of, how far along its piece 0..1).
shader_type spatial;
render_mode unshaded;

#include "tonemap.gdshaderinc"

uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 cloth_tint : source_color = vec3(0.3);
uniform vec3 front : source_color = vec3(0.8, 0.65, 0.45);    // wood the points are let into
uniform vec3 veneer : source_color = vec3(0.8);
uniform float lamp_y = 1.05;
uniform sampler2D art : source_color, repeat_enable, filter_linear_mipmap_anisotropic;   // a painted butt, unrolled (tools/cues.py)

const float PLAIN = 0.0;
const float MAPLE = 1.0;
const float DARK_WOOD = 2.0;
const float POINTS = 3.0;
const float WRAP = 4.0;
const float METAL = 5.0;
const float CARBON = 6.0;
const float MATT = 7.0;
const float TIP = 8.0;
const float HARD_TIP = 9.0;
const float ART = 10.0;
const vec2 ART_AT = vec2(0.755, 0.720);                      // where it begins, how long it is [m]
const vec3 CHALK = vec3(0.045, 0.17, 0.36);

varying vec3 at;
varying vec3 up_n;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up_n = mat3(MODEL_MATRIX) * NORMAL;
}

vec3 maple(vec3 c, vec2 uv) {
	float long_grain = texture(grain, vec2(uv.x * 2.0, uv.y * 0.9)).r;
	float fine = texture(grain, vec2(uv.x * 7.0 + 0.3, uv.y * 3.0)).r;
	float fleck = smoothstep(0.66, 0.80, texture(grain, vec2(uv.x * 5.0, uv.y * 14.0)).r);
	return c * (0.80 + 0.26 * long_grain + 0.12 * fine) * mix(vec3(1.0), vec3(0.86, 0.78, 0.66), 0.45 * fleck);
}

vec3 dark_wood(vec3 c, vec2 uv) {
	float g = texture(grain, vec2(uv.x * 2.0 + 0.5, uv.y * 1.6)).r;
	float vein = texture(grain, vec2(uv.x * 4.0, uv.y * 2.3 + 0.4)).r;
	return c * (0.55 + 0.9 * g) + c * 0.9 * smoothstep(0.55, 0.75, vein);
}

void fragment() {
	vec3 n = normalize(up_n);
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 base = pow(COLOR.rgb, vec3(2.2));
	float what = floor(UV2.x + 0.5);
	float gloss = 1.0;
	float metal = what == METAL ? 1.0 : 0.0;
	if (what == MAPLE) {
		base = maple(base, UV);
		gloss = 0.55;                          // a shaft is only waxed
	} else if (what == DARK_WOOD) {
		base = dark_wood(base, UV);
	} else if (what == POINTS) {
		// four long points and four short ones between them, each edged with veneer
		vec3 wood = dark_wood(base, UV);
		vec3 light = maple(front, UV);
		float along = UV2.y;
		float off_l = abs(fract(UV.x * 4.0) - 0.5) * 0.25;
		float off_s = abs(fract(UV.x * 4.0 + 0.5) - 0.5) * 0.25;
		float half_l = (along - 0.06) * 0.125 / 0.80;
		float half_s = (along - 0.45) * 0.125 / 0.55;
		float inside = max(half_l - off_l, half_s - off_s);
		float px = fwidth(inside) + 1e-5;
		base = mix(light, veneer, smoothstep(-px, px, inside));
		base = mix(base, vec3(0.02), smoothstep(-px, px, inside - 0.006));
		base = mix(base, wood, smoothstep(-px, px, inside - 0.010));
	} else if (what == WRAP) {                 // speckled linen, wound round
		float thread = 0.5 + 0.5 * cos(UV.y * 6283.0 / 0.9);
		float seen = clamp(0.0006 / fwidth(UV.y), 0.0, 1.0);
		float speck = step(0.62, texture(grain, vec2(UV.x * 9.0, UV.y * 60.0)).r);
		base *= mix(1.0, 0.65 + 0.7 * thread, seen);
		base += vec3(0.10) * speck * (0.4 + 0.6 * seen);
		gloss = 0.12;
	} else if (what == CARBON) {
		float weave = 0.5 + 0.5 * cos((UV.x * 60.0 + UV.y * 900.0) * 6.283);
		base *= mix(1.0, 0.8 + 0.4 * weave, clamp(0.0008 / fwidth(UV.y), 0.0, 1.0));
	} else if (what == MATT) {
		gloss = 0.0;
	} else if (what == TIP) {                  // leather, chalked on top and wearing off down its side
		float rough = texture(grain, vec2(UV.x * 3.0, UV.y * 600.0)).r;   // (as fine around as along)
		float dust = texture(grain, vec2(UV.x + 0.4, UV.y * 200.0)).r;
		base *= 0.75 + 0.5 * rough;
		float chalk = 1.0 - smoothstep(0.0016, 0.0046, UV.y + (dust - 0.5) * 0.0045);
		base = mix(base, CHALK * (0.75 + 0.5 * rough), chalk * (0.80 + 0.20 * dust));
		gloss = 0.0;
	} else if (what == HARD_TIP) {             // black phenolic: a dull shine, chalk hardly holds on it
		float dust = texture(grain, vec2(UV.x + 0.4, UV.y * 200.0)).r;
		base = mix(base, CHALK, 0.30 * smoothstep(0.45, 0.75, dust) * (1.0 - smoothstep(0.0010, 0.0035, UV.y)));
		gloss = 0.45;
	} else if (what == ART) {                  // its alpha: 0 metal, 0.5 lacquer, 1 mother of pearl
		vec4 paint = texture(art, vec2(UV.x, clamp((UV.y - ART_AT.x) / ART_AT.y, 0.0005, 0.9995)));
		base = paint.rgb;
		metal = 1.0 - smoothstep(0.10, 0.40, paint.a);
		float pearl = smoothstep(0.55, 0.95, paint.a);
		// layers of shell: the colour runs through green, blue and rose as the cue turns
		float layer = dot(base, vec3(1.6)) + 1.7 * dot(n, v) + 0.9 * n.y + UV.y * 9.0;
		vec3 play = 0.5 + 0.5 * cos(6.283 * (layer + vec3(0.62, 0.30, 0.12)));
		base = mix(base, base * (0.55 + 1.5 * play) + 0.05 * play, pearl);
	} else if (what == PLAIN && UV.y < 0.02) { // a breath of it on the ferrule
		base = mix(base, CHALK, 0.22 * (1.0 - smoothstep(0.007, 0.013, UV.y)));
	}

	vec3 cloth = 1.0 - exp(-6.0 * cloth_tint);
	float under = 1.0 - smoothstep(0.68, 1.1, abs(at.x)) * 0.3;       // out from under the lamp
	under = min(under, 1.0 - smoothstep(1.35, 1.9, abs(at.z)) * 0.3);
	float lit = smoothstep(-0.9, 0.8, n.y);
	vec3 low = vec3(0.13) + 0.20 * cloth * under;
	vec3 col = base * mix(low, vec3(1.02), lit) * under;

	vec3 r = reflect(-v, n);
	float ndv = clamp(dot(n, v), 0.0, 1.0);
	float fres = (0.05 + 0.45 * pow(1.0 - ndv, 4.0)) * gloss;
	vec3 seen = mix(cloth * 0.8 * under, vec3(0.02), smoothstep(-0.03, 0.05, r.y));
	fres = mix(fres, 0.75, metal);
	seen = mix(seen, mix(seen, vec3(0.30), smoothstep(0.0, 0.9, r.y)) * (0.4 + base), metal);
	col = mix(col, seen, fres);
	if (r.y > 0.05 && gloss > 0.0) {
		vec2 hit = at.xz + r.xz * (lamp_y - at.y) / r.y;
		float bar = max(abs(abs(hit.x) - 0.40) - 0.13, abs(hit.y) - 0.86);
		float soft = max(fwidth(bar), mix(0.22, 0.03, gloss));          // wax blurs it
		col = mix(col, vec3(1.0), mix(0.62 * gloss, 0.9, metal) * (1.0 - smoothstep(-soft, soft, bar)));
	}
	ALBEDO = inverse_aces(clamp(col, vec3(0.0), vec3(1.0)));
}
