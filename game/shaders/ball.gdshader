// Copyright (c) 2026 Bida Sim fork authors.
//
// ball.gdshader — polished phenolic ball with art-directed lighting. The scene
// lamps are tuned for the cloth and wash balls out, so the ball lights itself:
// the top shows exactly the texture colour, the underside falls into shade,
// and one lamp softbox reflects on it. The result is pre-distorted by the
// inverse of the ACES tonemapper so the screen shows those colours unchanged.
shader_type spatial;
render_mode unshaded;

uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic;
uniform float exposure = 1.1;   // must match Environment.tonemap_exposure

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

float softbox(vec2 p, vec2 centre, vec2 half_size) {
	vec2 d = abs(p - centre) - half_size;
	float edge = length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0);
	return 1.0 - smoothstep(-0.03, 0.05, edge);
}

void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 base = texture(paint, UV).rgb;

	// lamp above (world y is up): full colour on top, deep shade underneath
	float lit = smoothstep(-0.75, 0.85, dot(n, normalize(vec3(0.1, 1.0, 0.2))));
	vec3 col = base * mix(0.10, 1.08, lit);
	float ndv = clamp(dot(n, v), 0.0, 1.0);
	col *= mix(0.72, 1.0, sqrt(ndv));   // the silhouette reads darker, rounder

	// glossy coat. Key highlight: a softbox fixed to the upper left of the
	// view, so every ball reads as polished from any camera (as in product
	// photos); plus the real reflection of the lamps beside the table.
	vec3 r = reflect(-v, n);
	vec2 h = NORMAL.xy - vec2(-0.52, 0.55);
	float tilt = 0.55;
	h = mat2(vec2(cos(tilt), sin(tilt)), vec2(-sin(tilt), cos(tilt))) * h;
	float key = softbox(h, vec2(0.0), vec2(0.13, 0.06));
	col = mix(col, vec3(1.0), 0.92 * key);
	col += vec3(0.13) * exp(-dot(h, h) * 14.0);   // soft bloom round it
	if (r.y > 0.2) {
		vec2 p = r.xz / r.y;
		col = mix(col, vec3(1.0), 0.40 * softbox(p, vec2(-0.75, 0.05), vec2(0.10, 0.28)));
		col = mix(col, vec3(1.0), 0.25 * softbox(p, vec2(0.75, -0.35), vec2(0.07, 0.24)));
	}
	float fres = pow(1.0 - ndv, 4.0);
	col += vec3(0.20, 0.19, 0.18) * fres * smoothstep(-0.3, 0.5, r.y);

	ALBEDO = inverse_aces(clamp(col, vec3(0.0), vec3(1.0)));
}
