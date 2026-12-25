// Copyright (c) 2026 Bida Sim fork authors.
//
// studio_glow.gdshader — light you can see: lit panels, lenses, and the cones their
// light draws in the haze (added on top; bright at the lamp, gone at the far end).
shader_type spatial;
render_mode unshaded, shadows_disabled, blend_add, depth_draw_never, cull_disabled;

uniform float strength = 0.085;
uniform vec3 warm : source_color = vec3(1.0, 0.74, 0.44);
uniform vec3 cold : source_color = vec3(0.22, 0.32, 0.70);

void fragment() {
	float along = 1.0 - UV.y;                             // 1 at the lamp (glTF turns v over)
	float edge = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float near = smoothstep(0.3, 1.6, length(VERTEX));    // never a sheet across the lens
	ALBEDO = mix(warm, cold, step(0.5, UV.x)) * strength * pow(along, 2.2) * edge * edge * near;
}
