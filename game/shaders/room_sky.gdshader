// Copyright (c) 2026 Bida Sim fork authors.
//
// room_sky.gdshader — what glossy things see around the table: a dim pool hall
// with a rectangular LED frame overhead. Only used for reflections (the visible
// background stays a flat colour); it is what makes the balls look polished.
shader_type sky;

// soft-edged rectangle, 1 inside
float panel(vec2 p, vec2 c, vec2 half_size) {
	vec2 d = abs(p - c) - half_size;
	return 1.0 - smoothstep(-0.02, 0.02, max(d.x, d.y));
}

void sky() {
	float up = EYEDIR.y;
	// walls fade from a dark floor to a faintly lit ceiling
	vec3 col = mix(vec3(0.015, 0.012, 0.01), vec3(0.09, 0.08, 0.07), smoothstep(-0.2, 0.6, up));
	// a warm band at eye level: distant room lights along the walls
	col += vec3(0.10, 0.08, 0.06) * exp(-pow((up - 0.12) / 0.07, 2.0));
	if (up > 0.2) {
		// the rectangular lamp frame, seen from the middle of the table
		vec2 p = EYEDIR.xz / up;
		float lamp = panel(p, vec2(0.0), vec2(0.76, 1.35)) - panel(p, vec2(0.0), vec2(0.60, 1.19));
		col += vec3(2.6, 2.55, 2.45) * lamp;
	}
	COLOR = col;
}
