// Copyright (c) 2026 Bida Sim fork authors.
//
// menu_back.gdshader — the ground of a page of the menu: a photograph out of focus
// (tools/blender/menu_grounds.py) that drifts slowly, and a window in it where the table shows.
shader_type canvas_item;

uniform vec2 size = vec2(1280.0, 720.0);
uniform vec4 window = vec4(0.0);       // x, y, width, height; none: 0
uniform float moves = 1.0;             // 0: stands still
uniform float fresh = 1.0;             // how much of the new picture there is, the rest is the last one
uniform sampler2D wall : source_color, filter_linear, repeat_disable;
uniform sampler2D last : source_color, filter_linear, repeat_disable;

void fragment() {
	vec2 p = UV * size;
	vec2 pic = vec2(textureSize(wall, 0));
	vec2 seen = size / max(size.x / pic.x, size.y / pic.y) / pic;     // all over the page, never stretched
	float t = TIME * moves;
	seen *= 0.79 + 0.045 * sin(t * 0.19);                            // nearer and farther
	vec2 at = 0.5 + vec2(sin(t * 0.17), sin(t * 0.13 + 1.3)) * 0.062 + (UV - 0.5) * seen;
	// and the colours flow a little into each other, as things out of focus do when one moves
	at += vec2(sin(UV.y * 5.0 + t * 0.42), cos(UV.x * 4.0 - t * 0.36)) * 0.014;
	vec3 c = mix(texture(last, at).rgb, texture(wall, at).rgb, fresh);
	// a wide light wanders over it, as from a lamp that swings a little
	vec2 lamp = vec2(0.5 + 0.42 * sin(t * 0.27 + 0.6), 0.45 + 0.30 * sin(t * 0.21));
	c *= 0.86 + 0.34 * exp(-4.5 * dot(UV - lamp, UV - lamp));
	c *= 1.0 - 0.10 * pow(abs(UV.y - 0.5) * 2.0, 2.0);
	c += (fract(52.9829 * fract(dot(FRAGCOORD.xy, vec2(0.06711, 0.00584)))) - 0.5) / 255.0;   // no bands
	vec2 q = abs(p - window.xy - window.zw * 0.5) - window.zw * 0.5;
	COLOR = vec4(c, max(q.x, q.y) < 0.0 && window.z > 0.0 ? 0.0 : 1.0);
}
