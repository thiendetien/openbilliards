// Copyright (c) 2026 Bida Sim fork authors.
//
// cloth.gdshader — worsted cloth: the weave tinted with the chosen colour, no gloss.
shader_type spatial;
render_mode cull_disabled, specular_disabled;   // swept jaw faces wind either way

#include "cue_shadow.gdshaderinc"

uniform vec3 tint : source_color = vec3(0.3);
uniform sampler2D weave : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float repeat_m = 0.024;   // one repeat of the weave; UVs are in metres

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = tint * texture(weave, UV / repeat_m).r;
	ALBEDO *= COLOR.r * cue_light(at);      // vertex colour: the shaded front of the cushions
	ROUGHNESS = 1.0;
	// The engine's area light breaks down where a face looks straight at the eye and
	// leaves a speck there: keep the normal a hair off that direction.
	if (distance(NORMAL, VIEW) < 0.04) {
		NORMAL = normalize(VIEW + vec3(0.04, 0.0, 0.0));
	}
}
