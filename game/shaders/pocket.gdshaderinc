// Copyright (c) 2026 Bida Sim fork authors.
//
// pocket.gdshaderinc — how much light gets down a pocket. World space, the bed at y = 0.

const vec2 CORNER = vec2(0.656, 1.291);
const vec2 SIDE = vec2(0.7025, 0.0);
const float MOUTH = 0.058;

// what the opening above still lets in at height y
float pocket_light(float y) {
	float d = max(0.015 - y, 0.0);
	return sqrt(MOUTH * MOUTH / (MOUTH * MOUTH + d * d));
}

// 1 in the pocket, 0 where a ball has rolled off under the bed
float pocket_open(vec3 p) {
	vec2 at = abs(p.xz);
	vec2 c = at.y > 0.5 ? CORNER : SIDE;
	vec2 inward = at.y > 0.5 ? vec2(-0.7071) : vec2(-1.0, 0.0);
	return 1.0 - smoothstep(0.035, 0.085, dot(at - c, inward)) * smoothstep(0.02, 0.05, -p.y);
}
