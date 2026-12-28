// Copyright (c) 2026 Bida Sim fork authors.
//
// aim_marks.gdshader — the marks of practice (aim_marks.gd): a laser line on the cue
// ball, the sticker on the dead spot, a ring round the pocket meant.
shader_type spatial;
render_mode unshaded, shadows_disabled, cull_disabled, depth_draw_never;

uniform int what = 0;                 // 0 laser · 1 sticker · 2 ring
uniform vec3 red : source_color = vec3(1.0, 0.07, 0.05);
uniform float half_width = 0.0004;    // of the laser's bright middle [m]

const float GLOW = 5.0;               // how far its glow reaches, in half widths

void vertex() {
	if (what == 0) {
		VERTEX.y = UV.x * half_width * GLOW;
	}
}

void fragment() {
	if (what == 0) {
		float x = abs(UV.x) * GLOW;
		float core = 1.0 - smoothstep(0.7, 1.3, x);
		ALBEDO = mix(red, vec3(0.95, 0.008, 0.006), core);
		ALPHA = max(core, 0.30 * pow(max(1.0 - x / GLOW, 0.0), 2.0));
	} else {
		float d = length(UV * 2.0 - 1.0);
		float soft = fwidth(d);
		float inside = 1.0 - smoothstep(1.0 - soft, 1.0, d);
		if (what == 1) {
			ALBEDO = mix(vec3(0.95), red, 1.0 - smoothstep(0.68 - soft, 0.68 + soft, d));
			ALPHA = inside;
		} else {
			ALBEDO = red;
			ALPHA = 0.9 * inside * smoothstep(0.93 - soft, 0.93, d);
		}
	}
}
