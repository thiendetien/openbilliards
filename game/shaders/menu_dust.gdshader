// Copyright (c) 2026 Bida Sim fork authors.
//
// menu_dust.gdshader — chalk dust in the light of a lamp, out of focus, over the ground of a
// page (scripts/menu_ground.gd). Each speck finds its own way from its number and the time.
shader_type canvas_item;
render_mode blend_add, unshaded;

uniform vec2 size = vec2(1280.0, 720.0);
uniform vec4 window = vec4(0.0);
uniform float moves = 1.0;
uniform float pushed = 0.0;            // how far turning the pages has carried it
uniform vec3 tint : source_color = vec3(1.0, 0.86, 0.66);

varying float glow;
varying float soft;
varying vec2 place;

float dice(float n) { return fract(sin(n * 12.9898 + 4.1) * 43758.5453); }

void vertex() {
	float n = float(INSTANCE_ID) + 1.0;
	float near = pow(dice(n), 3.2);                          // few are near, and those are large
	float r = mix(0.0014, 0.082, near) * size.y;
	float t = TIME * moves + dice(n * 3.1) * 300.0;
	float fast = mix(0.35, 1.0, near);
	vec2 way = vec2(dice(n * 1.7), dice(n * 2.3))
		+ vec2(0.0065 * (dice(n * 5.3) - 0.3), -0.0055 * (0.4 + dice(n * 7.9))) * t * fast
		+ vec2(sin(t * 0.21 + n), sin(t * 0.17 + n * 2.0)) * 0.016
		+ vec2(pushed * fast, 0.0);
	vec2 edge = vec2(r) / size;
	way = fract(way) * (1.0 + 2.0 * edge) - edge;            // gone at one side, back at the other
	place = way * size + VERTEX * r;
	VERTEX = place;
	float flicker = 0.5 + 0.5 * sin(t * (0.35 + 0.4 * dice(n * 9.1)));
	glow = mix(0.36, 0.050, pow(near, 0.22)) * mix(0.15, 1.0, flicker * flicker);
	soft = mix(0.60, 0.09, near);
}

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float disc = 1.0 - smoothstep(1.0 - soft, 1.0, d);
	vec2 q = abs(place - window.xy - window.zw * 0.5) - window.zw * 0.5;
	float out_of_it = window.z > 0.0 ? smoothstep(0.0, 24.0, max(q.x, q.y)) : 1.0;
	COLOR = vec4(tint * glow * disc * (0.75 + 0.25 * d * d) * out_of_it, 1.0);
}
