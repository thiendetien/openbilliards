// Copyright (c) 2026 Bida Sim fork authors.
//
// ball.gdshader — polished phenolic ball with art-directed lighting. The scene
// lamps are tuned for the cloth and wash balls out, so the ball lights itself. What
// makes it look polished is what it mirrors: the cloth in its lower half with a sharp
// horizon, the cushions, the other balls and the lamp. The result is pre-distorted by
// the inverse of the ACES tonemapper so the screen shows those colours unchanged.
shader_type spatial;
render_mode unshaded;

uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic;
uniform float exposure = 1.1;   // must match Environment.tonemap_exposure
uniform float lamp_y = 1.05;                    // world height of the lamp
uniform float radius = 0.028575;
uniform vec3 cloth_tint : source_color = vec3(0.3);
uniform vec2 bed_half = vec2(0.635, 1.27);      // nose to nose, along world x, z
uniform int count = 0;                          // balls to mirror
uniform vec4 balls[10];                         // world centre, 1 = on the table
uniform vec3 paints[10];                        // linear

vec3 rtt_fit(vec3 v) {
	return (v * (v + 0.0245786) - 0.000090537) / (v * (0.983729 * v + 0.432951) + 0.238081);
}

vec3 inverse_aces(vec3 t) {
	const mat3 to_rrt = mat3(
		vec3(0.59719, 0.35458, 0.04823) * 1.8,
		vec3(0.07600, 0.90834, 0.01566) * 1.8,
		vec3(0.02840, 0.13383, 0.83777) * 1.8);
	const mat3 to_rgb = mat3(
		vec3(1.60475, -0.53108, -0.07367),
		vec3(-0.10208, 1.10813, -0.00605),
		vec3(-0.00327, -0.07276, 1.07602));
	vec3 y = t * rtt_fit(vec3(1.8)).x * inverse(to_rgb);
	y = clamp(y, vec3(0.0), vec3(0.97));
	// solve rtt_fit(x) = y for x (positive root of the quadratic)
	vec3 a = 1.0 - 0.983729 * y;
	vec3 b = 0.0245786 - 0.432951 * y;
	vec3 c = -0.000090537 - 0.238081 * y;
	vec3 x = (-b + sqrt(max(b * b - 4.0 * a * c, vec3(0.0)))) / (2.0 * a);
	return max(x * inverse(to_rrt), vec3(0.0)) / exposure;
}

// what the ball mirrors, worked out ray by ray (world space, y up, cloth at y = 0)
vec3 mirrored(vec3 w, vec3 r, vec3 c0) {
	vec3 cloth = 1.0 - exp(-6.0 * cloth_tint);      // about as bright as the screen shows it
	// another ball?
	float near = 1e9;
	vec3 seen = vec3(0.0);
	for (int i = 0; i < count; i++) {
		vec3 c = balls[i].xyz - w;
		float b = dot(c, r);
		float d2 = dot(c, c) - b * b;
		if (balls[i].w < 0.5 || distance(balls[i].xyz, c0) < radius || b < 0.0 || d2 > radius * radius) {
			continue;
		}
		float t = b - sqrt(radius * radius - d2);
		if (t < near) {
			near = t;
			seen = paints[i] * mix(0.25, 1.0, smoothstep(-1.0, 0.6, (r.y * t - c.y) / radius));
		}
	}
	if (near < 1e8) {
		return seen;
	}
	// else the inside of a box: the bed below, the cushions round it, the dark hall above
	vec2 wall = (sign(r.xz) * bed_half - w.xz) / (abs(r.xz) + 1e-5) * sign(r.xz);
	float t_wall = min(wall.x, wall.y);
	float y = w.y + r.y * t_wall;
	if (y < 0.0) {
		vec2 hit = w.xz + r.xz * (w.y / -r.y);
		float d = length(hit - c0.xz) / radius;
		return cloth * (1.0 - 0.9 * pow(1.0 + d * d, -1.5));   // its own shadow
	}
	float px = fwidth(y) + 0.0005;
	return mix(cloth * 0.5, vec3(0.015, 0.014, 0.016), smoothstep(0.04 - px, 0.04 + px, y));
}

void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 w = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 c0 = NODE_POSITION_WORLD;
	vec3 base = texture(paint, UV).rgb;
	float ndv = clamp(dot(n, v), 0.0, 1.0);

	// lamp above, light thrown back by the cloth below
	float lit = smoothstep(-0.95, 0.75, dot(n, normalize(vec3(0.1, 1.0, 0.2))));
	vec3 cloth = 1.0 - exp(-6.0 * cloth_tint);
	vec3 col = base * mix(vec3(0.12) + 0.18 * cloth, vec3(1.08), lit);
	// no light gets in where it touches the cloth or a neighbour
	col *= mix(0.12, 1.0, smoothstep(-1.0, -0.4, n.y + max(c0.y - radius, 0.0) * 40.0));
	for (int i = 0; i < count; i++) {
		vec3 c = balls[i].xyz - w;
		float d2 = dot(c, c);
		if (balls[i].w > 0.5 && distance(balls[i].xyz, c0) > radius && d2 < 0.02) {
			col *= 1.0 - 0.75 * max(dot(n, c), 0.0) / sqrt(d2) * min(radius * radius / d2, 1.0);
		}
	}

	// clear polished coat
	vec3 r = reflect(-v, n);
	float fres = 0.07 + 0.55 * pow(1.0 - ndv, 3.5);
	col = col * (1.0 - fres) + mirrored(w, r, c0) * fres;
	if (r.y > 0.05) {
		// the lamp: two rows of bright panels
		vec2 hit = w.xz + r.xz * (lamp_y - w.y) / r.y;
		vec2 a = vec2(abs(abs(hit.x) - 0.40) - 0.13, abs(hit.y) - 0.86);
		float pane = 0.02 - (0.215 - abs(fract(hit.y / 0.43) - 0.5) * 0.43);
		float bar = max(max(a.x, a.y), pane);
		float soft = clamp(fwidth(max(a.x, a.y)), 0.006, 0.3);
		col = mix(col, vec3(1.0), 0.93 * (1.0 - smoothstep(-soft, soft, bar)));
		col += vec3(0.05) * exp(-max(max(a.x, a.y), 0.0) * 6.0);   // haze round them
		// and the little spots under the ceiling
		vec2 up = w.xz + r.xz * (4.5 - w.y) / r.y;
		vec2 cell = abs(fract(up / 2.6) - 0.5) * 2.6;
		float spot = length(cell);
		float px = max(fwidth(up.x) + fwidth(up.y), 0.01);
		float inside = step(3.0, abs(up.x)) * step(abs(up.x), 5.2) * step(abs(up.y), 5.2);
		col += vec3(0.9) * inside * (1.0 - smoothstep(0.05, 0.05 + px, spot)) * min(0.25 / px, 1.0);
	}

	col *= smoothstep(-0.16, 0.01, w.y);   // no light down in the pockets (the cloth is y = 0)

	ALBEDO = inverse_aces(clamp(col, vec3(0.0), vec3(1.0)));
}
