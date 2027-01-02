// Copyright (c) 2026 Bida Sim fork authors.
//
// cue.gdshaderinc — a turned, lacquered cue. Lights itself like the balls do, so shaft
// and balls match. COLOR is the paint of a piece (sRGB), UV = (round, metres from the
// tip), UV2 = (what it is made of, how far along its piece 0..1).
// Shared by cue.gdshader and cue_ultra.gdshader (ULTRA).

#ifdef ULTRA
#include "mirror.gdshaderinc"
uniform sampler2D timber : repeat_enable, filter_linear_mipmap_anisotropic;      // tools/ultra_skins.py
uniform sampler2D hide : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float wooden = 1.0;                     // the shaft: wood, not carbon
uniform float thread = 0.0;                     // the handle is wound with linen
#else
#include "tonemap.gdshaderinc"
uniform vec3 cloth_tint : source_color = vec3(0.3);
uniform float lamp_y = 1.05;
#endif

uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
// The painted parts of a playing cue, unrolled (tools/cues.py).
uniform sampler2D shaft_art : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D fore_art : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D wrap_art : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D sleeve_art : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D ring_art : source_color, repeat_enable, filter_linear_mipmap_anisotropic;   // collar, a ring, the end: one after the other
uniform float shaft_gloss = 0.55;                            // wood is only waxed, carbon shines

const float PLAIN = 0.0;
const float MAPLE = 1.0;
const float METAL = 2.0;
const float CARBON = 3.0;
const float MATT = 4.0;
const float TIP = 5.0;
const float HARD_TIP = 6.0;
const float SHAFT = 7.0;
const float BUTT = 8.0;
const float BUTT_AT = 0.755;                                 // where the butt begins [m]
const vec3 CHALK = vec3(0.045, 0.17, 0.36);

varying vec3 at;
varying vec3 up_n;
varying vec3 axis;                                           // from the tip to the butt
varying float thick;                                         // its radius here [m]

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up_n = mat3(MODEL_MATRIX) * NORMAL;
	axis = mat3(MODEL_MATRIX) * vec3(0.0, 0.0, 1.0);
	thick = length(VERTEX.xy);
}

vec3 maple(vec3 c, vec2 uv) {
	float long_grain = texture(grain, vec2(uv.x * 2.0, uv.y * 0.9)).r;
	float fine = texture(grain, vec2(uv.x * 7.0 + 0.3, uv.y * 3.0)).r;
	float fleck = smoothstep(0.66, 0.80, texture(grain, vec2(uv.x * 5.0, uv.y * 14.0)).r);
	return c * (0.80 + 0.26 * long_grain + 0.12 * fine) * mix(vec3(1.0), vec3(0.86, 0.78, 0.66), 0.45 * fleck);
}

// The part of the butt that is `mm` behind the joint. The slopes come from outside: they are
// of no use where one part gives way to the next.
vec4 butt(float round_it, float mm, vec2 dx, vec2 dy) {
	#define PART(tex, from, to) textureGrad(tex, vec2(round_it, clamp((mm - from) / (to - from), 0.002, 0.998)), dx / vec2(1.0, to - from), dy / vec2(1.0, to - from))
	#define RING(from, start, long) textureGrad(ring_art, vec2(round_it, (start + clamp(mm - from, 0.1, long - 0.1)) / 39.0), dx / vec2(1.0, 39.0), dy / vec2(1.0, 39.0))
	if (mm < 5.5) return RING(0.0, 0.0, 5.5);
	if (mm < 325.5) return PART(fore_art, 5.5, 325.5);
	if (mm < 334.5) return RING(325.5, 5.5, 9.0);
	if (mm < 581.5) return PART(wrap_art, 334.5, 581.5);
	if (mm < 590.5) return RING(581.5, 5.5, 9.0);
	if (mm < 695.5) return PART(sleeve_art, 590.5, 695.5);
	return RING(695.5, 14.5, 24.5);
}

#ifdef ULTRA
float bright(vec3 c) {
	return dot(c, vec3(0.3, 0.5, 0.2));
}

// What the lacquer shows in direction r: the balls, the bed it lies over, the hall.
vec3 around(vec3 r, float spread) {
	vec3 away = vec3(0.0, -99.0, 0.0);
	vec2 in_bed = bed_half - abs(at.xz);
	if (min(in_bed.x, in_bed.y) > 0.0) {
		vec3 a = normalize(axis);
		float aside = length(r.xz - a.xz * dot(r.xz, a.xz)) / max(-r.y, 0.001);      // its own shadow on the cloth
		return mirrored(at, r, away, spread) * (r.y < 0.0 ? mix(0.30, 1.0, smoothstep(0.0, 1.6, aside)) : 1.0);
	}
	vec3 cloth = 1.0 - exp(-6.0 * cloth_tint);
	vec3 far = textureLod(hall, r, log2(max(spread * 163.0, 1.0))).rgb * (1.0 - 0.9 * smoothstep(0.50, 0.68, r.y));
	if (r.y > -0.02) {
		return far * 1.5 + 0.05 + 0.10 * smoothstep(0.2, 0.9, r.y);
	}
	vec2 hit = abs(at.xz + r.xz * (at.y / -r.y)) - bed_half;
	float off = max(hit.x, hit.y);
	far = far * 1.5 + 0.05 * smoothstep(-0.6, 0.6, r.y);
	return mix(cloth * 0.8, mix(vec3(0.035), far, smoothstep(0.14, 0.20, off)), smoothstep(-0.02, 0.05, off));
}

// The cue on the Ultra level: lit by the lamp as large as it is, under the balls' shadows, each of its
// materials with its own surface. `fine`: how much of it a pixel covers [mm].
vec3 finely(vec3 n, vec3 v, vec3 base, float what, float gloss, float metal, float mm, vec2 uv, float s, vec2 dx, vec2 dy, float fine) {
	vec3 ax = normalize(axis);
	vec3 rd = cross(ax, n);                     // round it
	float z = uv.y * 1000.0;                    // from the tip [mm]
	float girth = 6283.0 * thick;               // round it [mm]
	vec2 slope = vec2(0.0);                     // of the surface: round, along
	float rough = mix(0.10, 0.015, gloss);      // how blurred the lamp is in it [m, at the lamp]
	vec2 brushed = vec2(0.0);                   // and how much it is drawn out: round, along
	float sheen = gloss;
	float hollow = 1.0;                         // light that does not get in
	float see = 1.0 - smoothstep(0.15, 0.6, fine);      // small things fade before they flicker

	if (what == SHAFT && wooden > 0.5 || what == MAPLE) {
		vec2 q = vec2(uv.x * 40.0 / 300.0 * 1.0, z / 1200.0);
		vec3 wood = texture(timber, q * vec2(1.0, 0.8)).rgb;
		float fibre = texture(grain, vec2(uv.x * 9.0, uv.y * 2.3)).r;
		base *= (0.90 + 0.24 * (wood.b - 0.35)) * (0.93 + 0.14 * fibre) * (1.0 - 0.28 * wood.g);
		// the fibres lean in and out: bands that light up and go out as the cue turns
		float lean = texture(grain, vec2(uv.x * 1.5 + 0.2, uv.y * 1.1)).r - 0.5;
		base *= 1.0 + 0.55 * lean * dot(v, ax);
		slope.x = (fibre - texture(grain, vec2(uv.x * 9.0 + 0.02, uv.y * 2.3)).r) * 0.22;
		rough = 0.13;
		brushed = vec2(0.055, 0.0);
		sheen = 0.60;
	} else if (what == SHAFT) {                 // carbon under clear lacquer
		float cell = bright(base);
		base *= 0.75 + 2.2 * pow(max(1.0 - abs(dot(normalize(v + vec3(0.0, 1.0, 0.0)), ax)), 0.0), 6.0) * smoothstep(0.0, 0.05, cell);
		rough = 0.03;
	} else if (what == CARBON) {                // woven two over two: half the threads run along, half round
		vec2 t = vec2(uv.x * round(girth / 2.6), z / 2.6);
		vec2 f = fract(t) - 0.5;
		float over = step(2.0, mod(floor(t.x) + floor(t.y), 4.0));
		float bow = mix(f.y, f.x, over);
		vec3 strand = mix(rd, ax, over);
		float shine = pow(max(1.0 - abs(dot(normalize(v + vec3(0.0, 1.0, 0.0)), strand)), 0.0), 3.0);
		base = mix(base, base * (0.35 + 1.9 * shine) * (1.0 - 1.3 * bow * bow), 1.0 - smoothstep(0.5, 1.4, fine));
		rough = 0.02;
	} else if (what == MATT) {                  // rubber
		vec2 q = vec2(uv.x * 2.0, z / 42.0);
		float h = texture(hide, q).r;
		slope = (vec2(texture(hide, q + vec2(0.006, 0.0)).r, texture(hide, q + vec2(0.0, 0.006)).r) - h) * 0.55;
		sheen = 0.25;
		rough = 0.45;
		brushed = vec2(0.10);
	} else if (what == TIP) {                   // pressed layers of leather on the side, crumbs of chalk on top
		float side = smoothstep(1.9, 2.6, z);
		float layer = 0.5 + 0.5 * cos(z / 0.72 * 6.283 + 2.0 * texture(grain, vec2(uv.x, 0.3)).r);
		base *= 1.0 - side * 0.38 * pow(layer, 6.0) * see;
		vec2 q = vec2(uv.x * 3.0, z / 7.0);
		float h = texture(hide, q * 1.7).r + 0.6 * texture(grain, q * vec2(1.0, 2.0)).r;
		float hx = texture(hide, q * 1.7 + vec2(0.01, 0.0)).r + 0.6 * texture(grain, q * vec2(1.0, 2.0) + vec2(0.01, 0.0)).r;
		float hz = texture(hide, q * 1.7 + vec2(0.0, 0.01)).r + 0.6 * texture(grain, q * vec2(1.0, 2.0) + vec2(0.0, 0.01)).r;
		slope = (vec2(hx, hz) - h) * 1.5 * see;
		base *= 0.78 + 0.34 * h;
		sheen = 0.22 * side;                    // its side is burnished
		rough = 0.30;
	} else if (what == PLAIN && z < 30.0) {     // the ferrule: turned, polished, a little see-through
		slope.y = 0.010 * sin(z / 0.32 * 6.283) * see;
		base *= vec3(1.0, 0.985, 0.95);
		rough = 0.05;
		sheen = 0.8;
	} else if (what == BUTT && gloss < 0.9 && metal < 0.5) {      // the handle, and what is as dull as it
		float dull = 1.0 - smoothstep(0.14, 0.9, gloss);
		if (mm > 334.5 && mm < 581.5) {
			vec2 q = vec2(uv.x, (mm - 334.5) / 247.0);
			vec2 gx = dx / vec2(1.0, 247.0);
			vec2 gy = dy / vec2(1.0, 247.0);
			vec2 e = vec2(0.0025, 0.0008);
			float h = bright(sqrt(textureGrad(wrap_art, q, gx, gy).rgb));
			slope = (vec2(bright(sqrt(textureGrad(wrap_art, q + vec2(e.x, 0.0), gx, gy).rgb)), bright(sqrt(textureGrad(wrap_art, q + vec2(0.0, e.y), gx, gy).rgb))) - h) * mix(4.5, 0.5, thread) * dull;
			vec2 g = vec2(uv.x * 2.0, mm / 42.0);      // the grain of the hide
			float deep = texture(hide, g).r;
			slope += (vec2(texture(hide, g + vec2(0.006, 0.0)).r, texture(hide, g + vec2(0.0, 0.006)).r) - deep) * 0.5 * (1.0 - thread);
			base *= mix(0.75 + 0.5 * deep, 1.0, thread);
			float turn = mm / 0.62 + uv.x;          // wound: thread by thread
			float cord = fract(turn) - 0.5;
			slope.y -= thread * cord * 1.3 * see;
			hollow = mix(1.0, 1.0 - 2.4 * cord * cord * see, thread);
			hollow *= 1.0 - thread * 0.10 * (1.0 - see);
		}
		sheen = mix(0.45, 0.22, thread);
		rough = 0.30;
		brushed = vec2(0.05, 0.05);
	}
	if (metal > 0.5) {                          // turned on a lathe: fine grooves round it
		slope.y += (texture(grain, vec2(0.37, z * 0.043)).r - 0.5) * 0.10 * (1.0 - smoothstep(0.1, 0.5, fine));
		brushed = vec2(0.0, 0.05);
		rough = 0.05;
	}
	// a hair of dark where two parts meet
	float joint = 9.0;
	if (what == BUTT) {
		joint = min(min(abs(mm - 5.5), min(abs(mm - 325.5), abs(mm - 334.5))), min(min(abs(mm - 581.5), abs(mm - 590.5)), abs(mm - 695.5)));
	}
	hollow *= 1.0 - 0.55 * (1.0 - smoothstep(0.05, 0.16 + fine, joint)) * min(0.25 / max(fine, 0.01), 1.0);

	n = normalize(n - rd * slope.x - ax * slope.y);
	float ndv = clamp(dot(n, v), 0.0, 1.0);

	// light
	vec3 cloth = 1.0 - exp(-6.0 * cloth_tint);
	vec2 out_by = abs(at.xz) - bed_half;
	float over_bed = 1.0 - smoothstep(-0.03, 0.12, max(out_by.x, out_by.y));
	float lamp = min(lamp_light(at, n, vec3(0.0, -99.0, 0.0)), 1.12);
	// (out there the room lights it too: the hand, the wrap and the inlays are to be seen)
	float lit = mix(lamp, max(lamp, 0.80 * smoothstep(-0.9, 0.7, n.y)), 1.0 - 0.75 * over_bed);
	float below = 0.5 - 0.5 * n.y;
	vec3 thrown = cloth * cloth * over_bed * mix(0.35, 1.0, smoothstep(0.0, 0.06, at.y - thick));      // its own shadow lies there
	vec3 col = base * (vec3(0.045) + 1.25 * thrown * below + 1.03 * lit) * hollow;
	for (int i = 0; i < count; i++) {           // and what a ball close by keeps off, or throws at it
		vec3 c = balls[i].xyz - at;
		float d2 = dot(c, c);
		if (balls[i].w > 0.5 && d2 < 0.02) {
			float there = max(dot(n, c), 0.0) / sqrt(d2) * min(radius * radius / d2, 1.0);
			col = mix(col, base * paint_of(i, -normalize(c), 5.0) * 0.45, 0.75 * there);
		}
	}

	// the coat
	vec3 wide3 = fwidth(reflect(-v, normalize(up_n)));
	float wide = max(max(wide3.x, max(wide3.y, wide3.z)), rough * 1.4);
	float fres = sheen * (0.06 + 0.60 * pow(1.0 - ndv, 5.0) * (1.0 - min(rough * 1.8, 0.8)));
	vec3 r = reflect(-v, n);
	vec3 seen = around(r, wide);
	col = mix(col * (1.0 - fres) + seen * fres, (seen + 0.05) * (0.35 + base), metal);
	float glow = 0.0;
	for (int i = -2; i <= 2; i++) {
		vec3 tilted = normalize(n + (rd * brushed.x + ax * brushed.y) * float(i) * 0.5);
		glow += lamp_blurred(at, reflect(-v, tilted), max(rough, fwidth(at.x) + 0.01)) * 0.2;
	}
	float strong = mix(sheen * clamp(0.80 - 1.3 * rough, 0.16, 0.8), 0.9, metal) * hollow;
	col = mix(col, mix(vec3(1.0, 0.985, 0.96), 0.4 + 0.75 * base, metal), glow * strong);
	return inverse_aces(clamp(col, vec3(0.0), vec3(1.0))) * (1.0 + 1.6 * glow * strong * step(rough, 0.06));
}
#endif

void fragment() {
	vec3 n = normalize(up_n);
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 base = pow(COLOR.rgb, vec3(2.2));
	float what = floor(UV2.x + 0.5);
	float gloss = 1.0;
	float mm = (UV.y - BUTT_AT) * 1000.0;
	vec2 dx = dFdx(UV) * vec2(1.0, 1000.0);
	vec2 dy = dFdy(UV) * vec2(1.0, 1000.0);
	float metal = what == METAL ? 1.0 : 0.0;
	if (what == MAPLE) {
		base = maple(base, UV);
		gloss = 0.55;                          // a shaft is only waxed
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
	} else if (what == SHAFT) {
		base = texture(shaft_art, vec2(UV.x, UV2.y)).rgb;
		gloss = shaft_gloss;
	} else if (what == BUTT) {                 // its alpha: 0 metal, 0.25 leather, thread, 0.5 lacquer, 1 mother of pearl
		vec4 skin = butt(UV.x, mm, dx, dy);
		base = skin.rgb;
		metal = 1.0 - smoothstep(0.04, 0.16, skin.a);
		gloss = mix(1.0, 0.14, 1.0 - smoothstep(0.06, 0.14, abs(skin.a - 0.25)));
		float pearl = smoothstep(0.55, 0.95, skin.a);
		// layers of shell: the colour runs through green, blue and rose as the cue turns
		float layer = dot(base, vec3(1.6)) + 1.7 * dot(n, v) + 0.9 * n.y + UV.y * 9.0;
		vec3 play = 0.5 + 0.5 * cos(6.283 * (layer + vec3(0.62, 0.30, 0.12)));
		base = mix(base, base * (0.55 + 1.5 * play) + 0.05 * play, pearl);
	} else if (what == PLAIN && UV.y < 0.02) { // a breath of it on the ferrule
		base = mix(base, CHALK, 0.22 * (1.0 - smoothstep(0.007, 0.013, UV.y)));
	}

#ifdef ULTRA
	ALBEDO = finely(n, v, base, what, gloss, metal, mm, UV, UV2.y, dx, dy, fwidth(UV.y) * 1000.0);
#else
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
#endif
}
