// Copyright (c) 2026 Bida Sim fork authors.
//
// studio.gdshader — the studio hall. Its light was worked out beforehand
// (tools/blender/studio.py), so this only shows it, with a breath of haze.
shader_type spatial;
render_mode unshaded, shadows_disabled;

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool per_vertex = false;      // the light comes with the corners, times the printed atlas
uniform float gain = 1.0;
uniform vec3 haze = vec3(0.0065, 0.0085, 0.0155);
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform float grain_scale = 0.0;      // per metre of floor, 0: none

varying vec3 p;

void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 c = texture(picture, UV).rgb;
	if (per_vertex) {
		c *= COLOR.rgb * COLOR.rgb * 2.0;     // stored as sqrt(light / 2)
	}
	if (grain_scale > 0.0) {
		c *= mix(0.80, 1.20, texture(grain, p.xz * grain_scale).r);
	}
	float far = length(VERTEX);
	c = c * gain * mix(1.0, 0.82, smoothstep(6.0, 20.0, far)) + haze * (1.0 - exp(-max(far - 1.5, 0.0) * 0.16));
	ALBEDO = c;
}
