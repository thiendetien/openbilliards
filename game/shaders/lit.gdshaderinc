// Copyright (c) 2026 Bida Sim fork authors.
//
// lit.gdshaderinc — the light of the lamp as Cycles worked it out (tools/blender/table_light.py),
// and the hall as the table mirrors it. UV2 is the place in the picture.

uniform sampler2D light_map : filter_linear_mipmap, repeat_disable;
uniform vec3 cloth_bounce : source_color = vec3(0.3);     // the colour of the cloth
const float LIGHT_RANGE = 1.6;       // table_light_pack.py
const float BRIGHT = 2.0 ;           // how much brighter the cloth is than its tint says

// rgb: the light there, white = 1; a: how open the place lies to the hall
vec4 light_at(vec2 uv2, float cue) {
	vec3 l = texture(light_map, uv2).rgb;
	l.rg *= l.rg * LIGHT_RANGE;
	return vec4(vec3(1.0, 0.965, 0.915) * l.r * cue + mix(cloth_bounce, vec3(dot(cloth_bounce, vec3(0.3, 0.6, 0.1))), 0.35) * BRIGHT * l.g, l.b);
}
