// Copyright (c) 2026 Bida Sim fork authors.
//
// vignette.gdshader — the corners of the picture fall off a little, as through a lens.
shader_type canvas_item;
render_mode unshaded;

uniform float strength = 0.5;

void fragment() {
	vec2 d = (UV - 0.5) * vec2(1.75, 1.55);
	float a = strength * smoothstep(0.55, 1.25, length(d));
	float noise = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	COLOR = vec4(0.0, 0.0, 0.0, a + (noise - 0.5) / 255.0 * step(0.001, a));
}
