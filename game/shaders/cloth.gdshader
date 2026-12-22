// Copyright (c) 2026 Bida Sim fork authors.
//
// cloth.gdshader — worsted cloth: the weave tinted with the chosen colour, no gloss.
shader_type spatial;
render_mode cull_disabled, specular_disabled;   // swept jaw faces wind either way

uniform vec3 tint : source_color = vec3(0.3);
uniform sampler2D weave : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 cue_tip = vec3(0.0, 100.0, 0.0);      // world; far away = no cue
uniform vec3 cue_butt = vec3(0.0, 100.0, 1.0);
uniform float repeat_m = 0.024;   // one repeat of the weave; UVs are in metres

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = tint * texture(weave, UV / repeat_m).r;
	// the light the cue keeps off: its width against its distance, straight below most
	vec3 along = cue_butt - cue_tip;
	float s = dot(at - cue_tip, along) / dot(along, along);
	vec3 to = cue_tip + along * clamp(s, 0.0, 1.0) - at;
	float d2 = dot(to, to) + 1e-6;
	float wide = mix(0.0065, 0.0140, clamp(s, 0.0, 1.0));
	ALBEDO *= 1.0 - min(1.15 * wide * max(to.y, 0.0) / d2, 0.85);
	ROUGHNESS = 1.0;
	// The engine's area light breaks down where a face looks straight at the eye and
	// leaves a speck there: keep the normal a hair off that direction.
	if (distance(NORMAL, VIEW) < 0.04) {
		NORMAL = normalize(VIEW + vec3(0.04, 0.0, 0.0));
	}
}
