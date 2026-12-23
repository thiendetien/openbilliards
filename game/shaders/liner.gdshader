// Copyright (c) 2026 Bida Sim fork authors.
//
// liner.gdshader — leather inside the pockets: dark grey at the rim, black at the
// bottom, a little lighter where it faces the middle of the table.
shader_type spatial;
render_mode unshaded, cull_disabled;

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;      // the bed is at height 0
}

void fragment() {
	float light = smoothstep(-0.11, 0.045, at.y);
	ALBEDO = vec3(0.021, 0.0207, 0.0222) * (0.06 + 0.94 * light * light);
}
