// Copyright (c) 2026 Bida Sim fork authors.
//
// room.gdshader — everything in the arena except the table. No real light
// reaches it: the spill of the table lamp and the wall washers are worked out
// here, so the whole room costs one cheap unlit draw per surface on a phone.
shader_type spatial;
render_mode unshaded, shadows_disabled;

uniform int kind = 0;             // 0 plain, 1 carpet, 2 wall, 3 barrier, 4 metal, 5 lit, 6 people (spectators.gd)
uniform vec3 paint : source_color = vec3(0.2);
uniform float floor_y;
uniform float lamp_h = 1.77;      // lamp above the floor [m]
uniform vec2 table_half = vec2(0.8, 1.42);
uniform sampler2D weave : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;

varying vec3 p;   // from the middle of the floor
varying vec3 n;
varying flat vec4 who;

void vertex() {
	who = INSTANCE_CUSTOM;
	if (kind == 6) {                   // breathing, and now and then a shift in the seat
		float t = TIME * 0.9 + who.a * 40.0;
		float high = smoothstep(0.5, 1.2, VERTEX.y);
		VERTEX.x += high * 0.018 * sin(t * 0.37) * sin(t * 0.21 + 1.0);
		VERTEX.z += high * 0.006 * sin(t);
	}
	p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - vec3(0.0, floor_y, 0.0);
	n = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

// a line of width w every step_size, faded out before it can shimmer
float groove(float x, float step_size, float w) {
	float px = fwidth(x);
	float d = abs(fract(x / step_size + 0.5) - 0.5) * step_size;
	return (1.0 - smoothstep(w, w + px * 1.5, d)) * clamp(w * 3.0 / px, 0.0, 1.0);
}

// coloured stage lamps high over the stands: they change along them
vec3 stage(vec3 at, vec3 normal) {
	float turn = atan(at.z, at.x);
	float mixing = smoothstep(-0.5, 0.5, sin(turn * 4.0 + 0.6));
	vec3 colour = mix(vec3(0.95, 0.10, 0.16), vec3(0.16, 0.20, 1.0), mixing);
	vec3 back = normalize(vec3(-at.x * 0.02, 1.0, -at.z * 0.02));
	vec3 in_front = normalize(vec3(-at.x, 5.0, -at.z));
	float stands = smoothstep(6.3, 7.2, max(abs(at.x), abs(at.z)));
	return colour * stands * (0.10 + 0.55 * max(dot(normal, in_front), 0.0) + 0.25 * max(dot(normal, back), 0.0));
}

void fragment() {
	vec3 base = paint * COLOR.rgb;
	// the lamp shines down only
	vec3 to = vec3(0.0, lamp_h, 0.0) - p;
	float d2 = dot(to, to);
	float down = max(to.y, 0.0) / sqrt(d2);
	float spill = 5.0 * down * max(dot(n, to), 0.0) / sqrt(d2) / (d2 + 1.0);
	vec3 light = vec3(0.075, 0.072, 0.07) + vec3(1.0, 0.96, 0.9) * spill;

	if (kind == 1) {
		// the table hides the lamp: straight below its edge all of it, further out less
		vec2 s = smoothstep(table_half, table_half + table_half * 1.37, abs(p.xz));
		light *= 1.0 - 0.93 * (1.0 - s.x) * (1.0 - s.y);
		base *= mix(0.62, 1.38, texture(weave, p.xz * 1.7).r);
	} else if (kind == 2) {
		float along = abs(n.x) > 0.5 ? p.z : p.x;
		base *= 1.0 - 0.75 * groove(along + 0.6, 1.2, 0.012);
		// washers between the panels, shining up and down the wall
		float dx = (fract(along / 3.6 + 0.5) - 0.5) * 3.6;
		float dy = p.y - 3.1;
		float spread = 0.22 + 0.42 * abs(dy);
		float wash = exp(-dx * dx / (spread * spread)) * exp(-abs(dy) * 0.95) * 0.30 / spread;
		light += vec3(1.0, 0.72, 0.42) * wash;
		light *= smoothstep(6.5, 4.0, p.y);
	} else if (kind == 3) {
		// a lit banner: blue running into wine red, with a row of rail diamonds
		float along = abs(n.x) > 0.5 ? p.z : p.x;
		float px = fwidth(along) + 0.001;
		base = mix(base, vec3(0.24, 0.02, 0.045), smoothstep(0.25, 0.75, abs(fract(along / 7.0) * 2.0 - 1.0)));
		float dx = abs(fract(along / 0.9) - 0.5) * 0.9;
		float rhomb = dx / 0.055 + abs(p.y - 0.42) / 0.12;
		base = mix(base, vec3(0.80, 0.62, 0.28), 1.0 - smoothstep(1.0 - px * 9.0, 1.0 + px * 9.0, rhomb));
		light += vec3(0.13) * smoothstep(0.0, 0.7, p.y);
	} else if (kind == 4) {
		vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
		vec3 r = reflect(-v, normalize(n));
		float lamp = max(dot(r, normalize(to)), 0.0);
		light = vec3(0.05) + vec3(0.16) * smoothstep(-0.2, 0.9, r.y) + vec3(1.3) * pow(lamp, 10.0) + stage(p * 1.15, n) * 0.35;
	} else if (kind == 5) {
		light = vec3(1.0);
	} else if (kind == 6) {
		float part = floor(UV.x + 0.5);
		vec3 skin = mix(vec3(0.62, 0.40, 0.28), vec3(0.30, 0.17, 0.11), who.r * who.r);
		vec3 hair = who.g < 0.75 ? vec3(0.025, 0.02, 0.018) : mix(vec3(0.12, 0.06, 0.03), vec3(0.35, 0.34, 0.33), step(0.9, who.g));
		vec3 trousers = mix(vec3(0.03, 0.035, 0.05), vec3(0.10, 0.12, 0.20), who.b);
		base = part == 0.0 ? base : part == 1.0 ? skin : part == 2.0 ? hair : part == 3.0 ? trousers
			: part == 4.0 ? vec3(0.04) : (who.b < 0.5 ? skin : base);
		// the lamp-lit table shines back at the first rows
		// they sit in the dark: colour on hair and shoulders, a little from the table
		vec3 pn = normalize(n);
		light = vec3(0.018) + stage(p, pn) * (0.07 + 0.38 * smoothstep(0.45, 1.0, pn.y));
		light += vec3(0.75, 0.80, 0.85) * 1.6 * max(dot(normalize(n), normalize(to)), 0.0) / (d2 * 0.12 + 1.0) * 0.07;
	} else {
		light += stage(p, normalize(n)) * 0.22;
		// the washers behind the stands catch the tops of the seats and steps
		light += vec3(1.0, 0.72, 0.42) * 0.22 * max(n.y, 0.0) * smoothstep(6.0, 9.5, length(p.xz));
	}
	ALBEDO = base * light;
}
