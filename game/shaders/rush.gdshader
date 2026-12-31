// Copyright (c) 2026 Bida Sim fork authors.
//
// rush.gdshader — the picture smeared outwards from its middle: the camera of the film runs
// forward faster than the shutter closes (intro.gd).
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform float smear = 0.0;                // how far, of the way from the middle

void fragment() {
	vec2 way = (SCREEN_UV - 0.5) * smear;
	float start = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	vec3 sum = vec3(0.0);
	for (int i = 0; i < 10; i++) {
		sum += texture(screen, SCREEN_UV - way * (float(i) + start) / 10.0).rgb;
	}
	COLOR = vec4(sum / 10.0, 1.0);
}
