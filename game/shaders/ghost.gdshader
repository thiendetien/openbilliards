// Copyright (c) 2026 Bida Sim fork authors.
//
// The teacher's ghost ball: ivory one can see through, with a golden rim.
shader_type spatial;
render_mode unshaded, cull_back;

void fragment() {
	float n = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = 1.0 - smoothstep(0.36 - fwidth(n), 0.36 + fwidth(n), n);
	ALBEDO = mix(vec3(0.80, 0.74, 0.58) * mix(0.55, 1.0, n), vec3(0.95, 0.52, 0.02), rim);
	ALPHA = mix(0.62, 1.0, rim);
}
