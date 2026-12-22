// Copyright (c) 2026 Bida Sim fork authors.
//
// table.gdshader — rails, castings, metal strip and body of the table. Lights itself
// like the balls and the cue do; the grain follows the rail the point is on.
shader_type spatial;
render_mode unshaded;

#include "tonemap.gdshaderinc"
#include "cue_shadow.gdshaderinc"

uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;   // x across, y along
uniform int what = 0;                     // 0 wood, 1 satin casting, 2 polished strip, 3 lacquered body, 4 foot
uniform vec2 bed_half = vec2(0.683, 1.318);       // to the back of the cushions
uniform float lamp_y = 1.05;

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
	} else {
		base = what == 4 ? vec3(0.16, 0.16, 0.17) : vec3(0.022, 0.022, 0.025);
		mirror = 0.05;
		blur = 0.08;
	}
	float shade = cue_light(at);
	if (what == 1) {                      // satin: light falls off away from the lamp
		vec2 out_by = max(abs(at.xz) - vec2(0.62, 1.25), vec2(0.0));
		base *= mix(1.25, 0.55, smoothstep(0.0, 0.20, length(out_by)));
	}
	float lit = 0.22 + 0.80 * clamp(n.y, 0.0, 1.0) + 0.10 * clamp(-n.y, 0.0, 1.0);
	lit += (what == 1 ? 0.05 : 0.18) * (1.0 - abs(n.y));                              // the hall lights the sides
	vec3 col = base * lit * shade;

	vec3 r = reflect(-v, n);
	float ndv = clamp(dot(n, v), 0.0, 1.0);
	float fres = mirror + (1.0 - mirror) * 0.55 * pow(1.0 - ndv, 5.0);
	// the hall: dark floor, a lighter band at the height of the stands, dark roof
	vec3 hall = mix(vec3(0.035, 0.035, 0.045), vec3(0.20, 0.19, 0.20), smoothstep(-0.25, 0.10, r.y));
	hall = mix(hall, vec3(0.05), smoothstep(0.25, 0.60, r.y));
	col = mix(col, hall, fres);
	if (r.y > 0.05) {
		vec2 hit = at.xz + r.xz * (lamp_y - at.y) / r.y;
		float bar = max(abs(abs(hit.x) - 0.40) - 0.13, abs(hit.y) - 0.86);
		float soft = max(fwidth(bar), blur);
		// on a tight curve the lamp is thinner than a pixel: spread it, or it sparkles
		float thin = clamp(0.25 / fwidth(bar), 0.0, 1.0);
		col = mix(col, vec3(1.0), min(fres * (what == 1 ? 0.9 : 2.5), 0.9) * shade * thin * (1.0 - smoothstep(-soft, soft, bar)));
	}
	ALBEDO = inverse_aces(clamp(col, vec3(0.0), vec3(1.0)));
}
