// Copyright (c) 2026 Bida Sim fork authors.
//
// soften.gdshader — a picture, smaller and softer (backdrop.gd): each place from the ones round it,
// less and less outwards, close enough together that nothing shows twice.
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D shown : source_color, filter_linear, repeat_disable;       // from a viewport of the screen's colours
uniform sampler2D light : filter_linear, repeat_disable;                     // from one that keeps plain light
uniform bool plain = false;

void fragment() {
	vec2 step_ = SCREEN_PIXEL_SIZE * 0.75;
	vec3 sum = vec3(0.0);
	float all = 0.0;
	for (int y = -2; y <= 2; y++) {
		for (int x = -2; x <= 2; x++) {
			float w = exp(-0.40 * float(x * x + y * y));
			vec2 at = UV + vec2(float(x), float(y)) * step_;
			sum += w * (plain ? textureLod(light, at, 0.0).rgb : textureLod(shown, at, 0.0).rgb);
			all += w;
		}
	}
	COLOR = vec4(sum / all, 1.0);
}
