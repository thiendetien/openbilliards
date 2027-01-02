// Copyright (c) 2026 Bida Sim fork authors.
//
// menu_back.gdshader — the ground of a page of the menu: a photograph, mostly out of focus
// (tools/blender/menu_grounds.py) that drifts slowly, and a window in it where the table shows.
shader_type canvas_item;

uniform vec2 size = vec2(1280.0, 720.0);
uniform vec4 window = vec4(0.0);       // x, y, width, height; none: 0
uniform float moves = 1.0;             // 0: stands still
uniform float fresh = 1.0;             // how much of the new picture there is, the rest is the last one
uniform sampler2D wall : source_color, filter_linear, repeat_disable;
uniform sampler2D last : source_color, filter_linear, repeat_disable;

uniform float calm = 0.0;              // 1: something in it is sharp, so it hardly moves and its foot stays at the foot of the page
uniform float last_calm = 0.0;

vec3 seen_in(sampler2D photo, vec2 uv, float t, float still) {
	vec2 pic = vec2(textureSize(photo, 0));
	vec2 seen = size / max(size.x / pic.x, size.y / pic.y) / pic;     // all over the page, never stretched
	vec2 drift = vec2(sin(t * 0.17), sin(t * 0.13 + 1.3));
	// out of focus: nearer and farther, and the colours flow a little into each other
	vec2 soft = 0.5 + drift * 0.062 + (uv - 0.5) * seen * (0.79 + 0.045 * sin(t * 0.19));
	soft += vec2(sin(uv.y * 5.0 + t * 0.42), cos(uv.x * 4.0 - t * 0.36)) * 0.014;
	// sharp: as a camera that sways a little
	float near = 0.955 + 0.015 * sin(t * 0.19);
	vec2 firm = vec2(0.5, 0.985) + drift * vec2(0.014, 0.006) + (uv - vec2(0.5, 1.0)) * seen * near;
	return texture(photo, mix(soft, firm, still)).rgb;
}

void fragment() {
	vec2 p = UV * size;
	float t = TIME * moves;
	vec3 c = mix(seen_in(last, UV, t, last_calm), seen_in(wall, UV, t, calm), fresh);
	c *= 1.0 - 0.5 * mix(last_calm, calm, fresh) * smoothstep(0.24, 0.06, UV.y);      // the words at the top stay readable
	// a wide light wanders over it, as from a lamp that swings a little
	vec2 lamp = vec2(0.5 + 0.42 * sin(t * 0.27 + 0.6), 0.45 + 0.30 * sin(t * 0.21));
	c *= 0.86 + 0.34 * exp(-4.5 * dot(UV - lamp, UV - lamp));
	c *= 1.0 - 0.10 * pow(abs(UV.y - 0.5) * 2.0, 2.0);
	c += (fract(52.9829 * fract(dot(FRAGCOORD.xy, vec2(0.06711, 0.00584)))) - 0.5) / 255.0;   // no bands
	vec2 q = abs(p - window.xy - window.zw * 0.5) - window.zw * 0.5;
	COLOR = vec4(c, max(q.x, q.y) < 0.0 && window.z > 0.0 ? 0.0 : 1.0);
}
