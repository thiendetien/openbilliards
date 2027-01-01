// Copyright (c) 2026 Bida Sim fork authors.
//
// table.gdshaderinc — rails, castings, metal strip and body of the table. Lights itself
// like the balls and the cue do; the grain follows the rail the point is on.
// Shared by table.gdshader and table_lit.gdshader (LIT).
#include "tonemap.gdshaderinc"
#include "cue_shadow.gdshaderinc"
#ifdef LIT
#include "lit.gdshaderinc"
uniform samplerCube hall : source_color, filter_linear_mipmap;   // from the middle of the bed (tools/hall_mirrors.gd)
uniform vec3 hall_half = vec3(4.7, 4.6, 5.5);     // how far off its walls and its roof are

// The hall from `p` along `r`, `blur`: how rough the mirror is.
vec3 hall_seen(vec3 p, vec3 r, float blur) {
	vec3 far = (vec3(sign(r.x) * hall_half.x, r.y > 0.0 ? hall_half.y : -0.72, sign(r.z) * hall_half.z) - p) / (abs(r) + 1e-4) * sign(r);
	vec3 there = p + r * min(far.x, min(far.y, far.z));
	float turn = max(length(fwidth(r)), blur * 2.0);
	return textureLod(hall, there, log2(max(turn * 163.0, 1.0))).rgb;      // 163 texels to the radian
}
#endif

uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;   // x across, y along
uniform sampler2D touch : repeat_enable, filter_linear_mipmap_anisotropic;   // hands and scratches (tools/wear.py)
uniform int what = 0;                     // 0 wood, 1 satin casting, 2 polished strip, 3 lacquered body, 4 foot, 5 black wood, 6 chrome
uniform vec2 bed_half = vec2(0.683, 1.318);       // to the back of the cushions
uniform float lamp_y = 1.05;
uniform bool shades = false;              // two round lamps instead of the two rows of panels
uniform bool frame = false;               // one bright frame instead (ArenaLamp)
uniform vec3 plate = vec3(1.0);           // the metal of the castings: white for chrome
uniform vec3 stain = vec3(1.0);           // what the black wood is stained with
uniform vec3 edge = vec3(0.040, 0.046, 0.058);       // the light of the hall on the cut edges of the legs

uniform float satin = 0.0;                // 1: brushed castings and smooth wood, for a dark hall with few lamps

uniform float gloss = 0.0;                // 1: the black wood freshly polished, for the opening film; quieter while somebody aims

varying vec3 at;
varying vec3 up_n;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up_n = mat3(MODEL_MATRIX) * NORMAL;
}

vec3 wood(vec2 p) {                       // metres: across, along
	float warp = texture(grain, vec2(p.x * 1.5, p.y * 0.35)).r;
	float ring = 0.5 + 0.5 * sin((p.x * 42.0 + warp * 9.0) * 6.283 * 0.5);
	float streak = texture(grain, vec2(p.x * 9.0 + 0.2, p.y * 0.8)).r;
	float pore = smoothstep(0.60, 0.78, texture(grain, vec2(p.x * 26.0, p.y * 3.0)).r);
	vec3 c = mix(vec3(0.020, 0.014, 0.011), vec3(0.135, 0.092, 0.066), 0.55 * ring + 0.65 * streak - 0.12);
	return max(c, vec3(0.008)) * (1.0 - 0.5 * pore);
}

// What the chrome sees of the studio (studio.gd): the lit floor with the shadow of the
// table on it, the blue banners round the stage, the dark stands, a glow of the curtains.
vec3 studio(vec3 p, vec3 r) {
	const vec2 stage = vec2(4.7, 5.5);
	const float floor_y = -0.72;
	vec2 to = (sign(r.xz) * stage - p.xz) / (abs(r.xz) + 1e-4) * sign(r.xz);
	float wall = min(to.x, to.y);
	float down = r.y < -0.001 ? (floor_y - p.y) / r.y : 1e6;
	if (down < wall) {
		vec2 q = p.xz + r.xz * down;
		float out_of = max(abs(q.x) - 0.78, abs(q.y) - 1.42);
		// people, chairs, stands: they break the light up into uprights where the metal turns
		float az = atan(r.z, r.x);
		float dark = smoothstep(0.90, 0.995, abs(sin(az * 2.0 + 0.55))) * clamp(1.3 - 2.0 * fwidth(az), 0.0, 1.0);
		return (1.0 - 0.80 * dark) * vec3(0.46, 0.46, 0.48) * mix(0.04, 1.35, smoothstep(-0.15, 1.05, out_of)) * mix(1.0, 0.06, smoothstep(1.9, 3.9, length(q)));
	}
	vec3 q = p + r * wall;
	float h = q.y - floor_y;
	float corner = smoothstep(2.6, 5.0, min(abs(q.x), abs(q.z)));
	const vec3 banner = vec3(0.085, 0.100, 0.165);
	vec3 stands = mix(vec3(0.030, 0.034, 0.060), vec3(0.42, 0.05, 0.03), corner * smoothstep(5.0, 1.0, h));
	vec3 c = mix(banner, stands, smoothstep(0.82, 1.08, h));
	return mix(vec3(0.05), c, smoothstep(-0.05, 0.22, h));
}

void fragment() {
	vec3 n = normalize(up_n);
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	bool side_rail = abs(at.x) - bed_half.x > abs(at.z) - bed_half.y;
	vec2 p = side_rail ? vec2(at.x + at.y, at.z) : vec2(at.z + at.y + 0.37, at.x + 5.0);
	vec3 base;
	float mirror;                         // how much it reflects head on
	float blur;
	if (what == 0) {
		base = wood(p);
		mirror = 0.04;
		blur = 0.05;
	} else if (what == 1) {
		float brushed = texture(grain, vec2(p.x * 40.0, p.y * 2.0)).r;
		base = vec3(0.115, 0.118, 0.125) * (0.88 + 0.24 * brushed);
		mirror = 0.22;
		blur = 0.22;
	} else if (what == 2) {
		base = vec3(0.30, 0.30, 0.31);
		mirror = 0.65;
		blur = 0.03;
	} else if (what == 5) {
		float pores = texture(grain, vec2(p.x * 22.0, p.y * 1.6)).r;
		float figure = texture(grain, vec2(p.x * 6.0, p.y * 0.5)).r;
		base = stain * vec3(0.0085, 0.0092, 0.0112) * mix(0.80 + 0.45 * figure + 0.15 * pores, 1.05 + 0.12 * figure, satin);
		mirror = 0.040 * (0.85 + 0.3 * pores);
		blur = mix(mix(0.10, 0.04, satin), 0.012, gloss);
	} else if (what == 6) {
		base = vec3(0.60, 0.60, 0.61) * plate;
		mirror = mix(0.74, 0.52, smoothstep(0.6, 0.9, n.y));    // the plates lie under a black roof
		blur = mix(0.02, 0.16, satin);
	} else if (what == 7) {               // the collars of the pockets: hard rubber
		base = vec3(0.030, 0.029, 0.029);
		mirror = 0.03;
		blur = 0.25;
	} else if (what == 8) {               // mother of pearl
		base = vec3(0.80, 0.80, 0.82);
		mirror = 0.05;
		blur = 0.05;
	} else {
		base = what == 4 ? vec3(0.16, 0.16, 0.17) : vec3(0.022, 0.022, 0.025);
		mirror = 0.05;
		blur = 0.08;
	}
	float shade = cue_light(at);
	// Hands have been on it: only where it mirrors something does that show.
	vec2 hands = what == 4 || what == 3 ? vec2(0.0) : texture(touch, p / 0.62).rg * smoothstep(0.5, 0.9, n.y);
	blur += 0.05 * hands.r;
	if (what == 1) {                      // satin: light falls off away from the lamp
		vec2 out_by = max(abs(at.xz) - vec2(0.62, 1.25), vec2(0.0));
		base *= mix(1.25, 0.55, smoothstep(0.0, 0.20, length(out_by)));
	}
	if (what == 6 && n.y > 0.7) {         // the plates: polished by hand, bright towards the lamp
		vec2 off = max(abs(at.xz) - vec2(0.62, 1.25), vec2(0.0));
		float swirl = texture(grain, at.xz * vec2(3.0, 2.0)).r;
		base *= mix(1.30, 0.42, smoothstep(0.0, 0.19, length(off))) * (0.88 + 0.24 * mix(swirl, 0.5, satin));
	}
	float lit = 0.22 + 0.80 * clamp(n.y, 0.0, 1.0) + 0.10 * clamp(-n.y, 0.0, 1.0);
	lit += (what == 1 ? 0.05 : 0.18) * (1.0 - abs(n.y));                              // the hall lights the sides
#ifdef LIT
	vec4 light = light_at(UV2, shade);
	vec3 col = base * (light.rgb + 0.10 * light.a) * (what == 6 ? 0.90 : 1.0);      // metal scatters little
#else
	vec3 col = base * lit * shade;
#endif
	if (what == 5) {                      // the cut edges of the legs catch the spots in the corners of the hall
		col += edge * smoothstep(0.82, 1.0, 2.0 * abs(n.x * n.z)) * smoothstep(1.7, -0.2, v.y + abs(n.y));
	}

	if (what == 6) {                      // the sides of the castings belly out a little
		n = normalize(n + vec3(0.0, (at.y + 0.030) * 1.7 * (1.0 - abs(n.y)), 0.0));
	}
	vec3 r = reflect(-v, n);
	float ndv = clamp(dot(n, v), 0.0, 1.0);
	float fres = mirror + (1.0 - mirror) * (what == 5 ? mix(0.55, 1.0, gloss) : 0.55) * pow(1.0 - ndv, 5.0);
	if (what == 5) {                      // an edge seen side on is thinner than a pixel, and would sparkle
		fres *= smoothstep(0.0, 0.12, ndv);
	}
	// the hall: dark floor, a lighter band at the height of the stands, dark roof
	vec3 hall_col = mix(vec3(0.035, 0.035, 0.045), vec3(0.20, 0.19, 0.20), smoothstep(-0.25, 0.10, r.y));
	hall_col = mix(hall_col, vec3(0.05), smoothstep(0.25, 0.60, r.y));
	if (what == 5) {                      // satin: the same hall_col, blurred
		hall_col = mix(vec3(0.090, 0.092, 0.100), vec3(0.075, 0.095, 0.170), smoothstep(-0.30, 0.05, r.y));
		hall_col = mix(hall_col, vec3(0.030), smoothstep(0.10, 0.45, r.y));
	} else if (what == 6) {
		hall_col = studio(at, r);
	}
#ifdef LIT
	// a corner that sees nothing of the hall mirrors the dark next to it
	hall_col = hall_seen(at, r, blur) * mix(1.0, smoothstep(0.0, 0.8, light.a), 0.85);
	if (what == 6) {                      // people and chairs break the light of the floor up where the metal turns
		float az = atan(r.z, r.x);
		float dark = smoothstep(0.90, 0.995, abs(sin(az * 2.0 + 0.55))) * clamp(1.3 - 2.0 * fwidth(az), 0.0, 1.0);
		hall_col *= mix(mix(1.35, 2.1, smoothstep(0.1, -0.2, r.y)) * (1.0 - 0.7 * dark * smoothstep(0.15, -0.1, r.y)), 0.75, satin);
	}
#endif
	if (what == 6) {
		hall_col *= plate;
	}
	col = mix(col, hall_col, fres * (1.0 - 0.30 * hands.r));
	if (r.y > 0.05) {
		vec2 hit = at.xz + r.xz * (lamp_y - at.y) / r.y;
		float bar = max(abs(abs(hit.x) - 0.40) - 0.13, abs(hit.y) - 0.86);
		if (shades) {
			hit.y -= hit.y < 0.0 ? -0.62 : 0.62;
			bar = length(hit) - 0.17;
		}
		if (frame) {
			vec2 q = abs(hit) - vec2(0.45, 0.89);
			bar = abs(length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - 0.06) - 0.05;
		}
		float panes = 1.0;                // polished, it shows the panels of the lamp one by one, and the bar along their middle
		if (gloss > 0.0 && !shades && !frame) {
			float fine = max(fwidth(hit.y), 0.012);
			panes = 1.0 - 0.6 * max(smoothstep(-fine, fine, 0.02 - (0.215 - abs(fract(hit.y / 0.43) - 0.5) * 0.43)), 1.0 - smoothstep(-fine, fine, abs(abs(hit.x) - 0.40) - 0.008));
		}
#ifdef LIT
		// under the rail the table itself stands between the lamp and what would mirror it
		shade *= max(smoothstep(-0.060, -0.045, at.y), smoothstep(0.10, 0.35, light.g));
#endif
		float soft = max(fwidth(bar), blur);
		// on a tight curve the lamp is thinner than a pixel: spread it, or it sparkles
		float thin = clamp(0.25 / fwidth(bar), 0.0, 1.0);
		// round the lamp's image the grease lights up in a haze, a scratch flashes
		float round_it = exp(-max(bar, 0.0) * 5.0) * shade;
		col += (vec3(0.055) * hands.r + vec3(0.09) * hands.g) * round_it * (what == 6 ? 0.8 : 1.0);
		col = mix(col, what == 6 ? sqrt(plate) : vec3(1.0), (1.0 - 0.28 * hands.r) * min(fres * (what == 1 ? 0.9 : what == 5 ? mix(2.5, 3.4 * panes, gloss) : 2.5), what == 6 ? 0.96 : 0.9) * shade * thin * (1.0 - smoothstep(-soft, soft, bar)));
	}
	ALBEDO = inverse_aces(clamp(col, vec3(0.0), vec3(1.0)));
}
