// Copyright (c) 2026 Bida Sim fork authors.
//
// backdrop.gdshader — the picture of the hall (backdrop.gd) behind everything else.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "tonemap.gdshaderinc"

uniform sampler2D picture : source_color, filter_linear, repeat_disable;

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1e-7, 1.0);      // as far off as there is
}

void fragment() {
	ALBEDO = inverse_aces(texture(picture, SCREEN_UV).rgb);
}
