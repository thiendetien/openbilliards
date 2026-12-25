// Copyright (c) 2026 Bida Sim fork authors.
//
// red_arena.gdshader — everything in the red arena except the table. Unlit, like
// room.gdshader: the lamp's spill, the strip at the foot of the barrier and the
// red stage light are worked out here. The paint comes with the vertices, so a
// kind of surface is one draw however many pieces it has.
shader_type spatial;
render_mode unshaded, shadows_disabled;

uniform int kind = 0;             // 0 plain, 1 floor, 2 wall, 3 barrier, 4 metal, 5 lit
uniform float floor_y;
uniform float lamp_h = 1.77;      // lamp above the floor [m]
uniform vec2 table_half = vec2(0.8, 1.42);
uniform vec3 ring = vec3(4.4, 5.4, 2.2);    // barrier: half size x, z and the cut of its corners [m]
uniform float gate = 1.1;                   // half width of the way in, at +z
uniform sampler2D weave : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;

varying vec3 p;   // from the middle of the floor
varying vec3 n;

void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - vec3(0.0, floor_y, 0.0);
	n = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

// distance to an octagon of half size o.xy with its corners cut by o.z; < 0 inside
float octagon(vec2 at, vec3 o) {
	vec2 a = abs(at);
	return max(max(a.x - o.x, a.y - o.y), (a.x + a.y - o.x - o.y + o.z) * 0.70711);
}

float line(float d, float w) {
	float px = fwidth(d);
	return (1.0 - smoothstep(w, w + px * 1.5, abs(d))) * clamp(w * 3.0 / px, 0.0, 1.0);
}

void fragment() {
	vec3 base = COLOR.rgb;
	vec3 to = vec3(0.0, lamp_h, 0.0) - p;
	float d2 = dot(to, to);
	float down = max(to.y, 0.0) / sqrt(d2);
	float spill = 5.0 * down * max(dot(n, to), 0.0) / sqrt(d2) / (d2 + 1.0);
	vec3 light = vec3(1.0, 0.96, 0.9) * spill;
	float inside = octagon(p.xz, ring);

	if (kind == 1) {
		float px = max(fwidth(inside), 0.0005);
		float in_ring = 1.0 - smoothstep(-px, px, inside);
		// three darker bands round the table, and the way in
		float e = octagon(p.xz, vec3(1.25, 1.9, 0.9));
		float epx = max(fwidth(e), 0.0005);
		float u = e / 0.46 - 0.25;
		float band = clamp((abs(fract(u) - 0.5) - 0.25) * 0.46 / epx + 0.5, 0.0, 1.0);
		band *= smoothstep(0.0, epx, e) * (1.0 - smoothstep(1.27 - epx, 1.27 + epx, e));
		float path = smoothstep(1.38 - epx, 1.38 + epx, e) * (1.0 - smoothstep(gate - 0.15 - px, gate - 0.15 + px, abs(p.x))) * step(0.0, p.z);
		vec3 red = base * (1.0 - 0.42 * max(band, path * 0.55));
		// outside: the same carpet for a stride and a half, then dark boards
		float far_px = smoothstep(1.45 - px, 1.45 + px, inside);
		base = mix(red, vec3(0.055, 0.055, 0.062), far_px);
		base *= mix(0.78, 1.22, texture(weave, p.xz * 1.7).r);
		// the table hides the lamp straight below it
		vec2 s = smoothstep(table_half, table_half + table_half * 1.1, abs(p.xz));
		float shade = 1.0 - 0.90 * (1.0 - s.x) * (1.0 - s.y);
		light = light * shade * 0.55 + vec3(0.30) * in_ring * mix(0.45, 1.0, shade) + vec3(0.13);
		// the strip at the foot of the barrier, none across the way in
		float open = smoothstep(gate - 0.2, gate + 0.6, abs(p.x)) + step(p.z, 0.0);
		light += vec3(1.0, 0.86, 0.74) * exp(inside / 0.42) * 0.70 * in_ring * min(open, 1.0);
	} else if (kind == 2) {
		float along = abs(n.x) > abs(n.z) ? p.z : p.x;
		base *= 1.0 - 0.6 * line((fract(along / 1.5) - 0.5) * 1.5, 0.012);
		light = vec3(0.15, 0.13, 0.13) + vec3(0.65, 0.17, 0.13) * smoothstep(6.8, 2.2, p.y) * 0.5;
	} else if (kind == 3) {
		// inside faces are lit from their foot, the padded top by the lamp
		float faces_in = max(dot(n, normalize(vec3(-p.x, 0.0, -p.z))), 0.0);
		light = light * 1.3 + vec3(0.17) + vec3(0.30) * max(n.y, 0.0);
		light += vec3(1.0, 0.92, 0.84) * faces_in * (0.14 + 0.62 * exp(-p.y / 0.16));
	} else if (kind == 4) {
		vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
		vec3 r = reflect(-v, normalize(n));
		light = vec3(0.10) + vec3(0.20, 0.17, 0.17) * smoothstep(-0.2, 0.9, r.y)
			+ vec3(0.8) * pow(max(dot(r, normalize(to)), 0.0), 8.0) + vec3(0.55, 0.07, 0.05) * smoothstep(0.1, 0.9, -r.y);
	} else if (kind == 5) {
		light = vec3(1.0);
	} else {
		// the stands: red stage light from over the table, dying out towards the top
		vec3 over = normalize(vec3(-p.x, 7.0 - p.y, -p.z));
		float stands = smoothstep(4.8, 7.0, length(p.xz));
		light += vec3(0.17, 0.16, 0.17);
		light += vec3(1.0, 0.36, 0.28) * stands * (0.10 + 0.75 * max(dot(normalize(n), over), 0.0)) * smoothstep(5.0, 1.0, p.y);
	}
	ALBEDO = base * light;
}
