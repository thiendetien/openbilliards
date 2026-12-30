// Copyright (c) 2026 Bida Sim fork authors.
//
// menu_back.gdshader — the ground of a page of the menu: slate with a few leaning blades
// of light, and a window in it where the table shows.
shader_type canvas_item;

uniform vec2 size = vec2(1280.0, 720.0);
uniform vec4 window = vec4(0.0);       // x, y, width, height; none: 0
uniform float lean = 0.18;             // of the window and the blades (slant.gd)
uniform float cover = 1.0;             // how much of the table behind it hides
uniform vec3 low : source_color = vec3(0.047, 0.086, 0.114);
uniform vec3 high : source_color = vec3(0.098, 0.180, 0.239);
uniform vec3 blade : source_color = vec3(0.310, 0.639, 0.780);

float band(float x, float at, float wide) {
	return smoothstep(at, at + 1.5, x) * (1.0 - smoothstep(at + wide, at + wide + 1.5, x));
}

void fragment() {
	vec2 p = UV * size;
	vec3 c = mix(high, low, clamp(UV.y * 0.75 + UV.x * 0.35, 0.0, 1.0));
	float x = p.x + p.y * lean;                    // the lean of the cuts in the tiles
	float fall = 1.0 - UV.y * 0.8;
	c += blade * fall * (0.055 * band(x, size.x * 0.10, 150.0) + 0.030 * band(x, size.x * 0.10 + 176.0, 26.0)
		+ 0.045 * band(x, size.x * 0.66, 260.0) + 0.030 * band(x, size.x * 0.66 + 290.0, 40.0) + 0.040 * band(x, size.x * 1.12, 120.0));
	vec2 q = p - window.xy - window.zw * 0.5;
	q.x += q.y * lean;
	q = abs(q) - window.zw * 0.5;
	COLOR = vec4(c, max(q.x, q.y) < 0.0 && window.z > 0.0 ? 0.0 : cover);
}
