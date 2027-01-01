// Copyright (c) 2026 Bida Sim fork authors.
//
// menu_back.gdshader — the ground of a page of the menu: a panelled wall in the dark
// (tools/blender/stills.py), and a window in it where the table shows.
shader_type canvas_item;

uniform vec2 size = vec2(1280.0, 720.0);
uniform vec4 window = vec4(0.0);       // x, y, width, height; none: 0
uniform float lean = 0.0875;           // of the window (game_menu.gd: Slant.LEAN)
uniform float light = 1.0;
uniform sampler2D wall : source_color, filter_linear, repeat_disable;

void fragment() {
	vec2 p = UV * size;
	vec2 pic = vec2(textureSize(wall, 0));
	vec2 seen = size / max(size.x / pic.x, size.y / pic.y) / pic;     // all over the page, never stretched
	vec3 c = texture(wall, (1.0 - seen) * vec2(0.5, 0.35) + UV * seen).rgb * light;
	vec2 q = p - window.xy - window.zw * 0.5;
	q.x += q.y * lean;
	q = abs(q) - window.zw * 0.5;
	COLOR = vec4(c, max(q.x, q.y) < 0.0 && window.z > 0.0 ? 0.0 : 1.0);
}
