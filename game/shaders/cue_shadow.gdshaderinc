// Copyright (c) 2026 Bida Sim fork authors.
//
// The light the cue keeps off a surface: its width against its distance, straight
// below most. Set by TableBuilder.set_cue.

uniform vec3 cue_tip = vec3(0.0, 100.0, 0.0);      // world; far away = no cue
uniform vec3 cue_butt = vec3(0.0, 100.0, 1.0);

float cue_light(vec3 at) {
	vec3 along = cue_butt - cue_tip;
	float s = dot(at - cue_tip, along) / dot(along, along);
	vec3 to = cue_tip + along * clamp(s, 0.0, 1.0) - at;
	float d2 = dot(to, to) + 1e-6;
	float wide = mix(0.0065, 0.0140, clamp(s, 0.0, 1.0));
	return 1.0 - min(1.15 * wide * max(to.y, 0.0) / d2, 0.85);
}
