// Copyright (c) 2026 Bida Sim fork authors.
//
// ball.gdshader — polished phenolic ball with art-directed lighting. The scene
// lamps are tuned for the cloth and wash balls out, so the ball lights itself:
// the top shows exactly the texture colour, the underside falls into shade,
// and the lamp frame reflects on it. The result is pre-distorted by the
// inverse of the ACES tonemapper so the screen shows those colours unchanged.
shader_type spatial;
render_mode unshaded;

uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic;
uniform float exposure = 1.1;   // must match Environment.tonemap_exposure
uniform float lamp_y = 1.05;                    // world height of the lamp
uniform vec2 lamp_half = vec2(0.80, 1.42);      // half size along world x, z
uniform float lamp_bar = 0.17;
uniform float lamp_corner = 0.14;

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

void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 base = texture(paint, UV).rgb;

	// lamp above (world y is up): full colour on top, deep shade underneath
	float lit = smoothstep(-0.75, 0.85, dot(n, normalize(vec3(0.1, 1.0, 0.2))));
	vec3 col = base * mix(0.10, 1.08, lit);
	float ndv = clamp(dot(n, v), 0.0, 1.0);
	col *= mix(0.72, 1.0, sqrt(ndv));   // the silhouette reads darker, rounder

	// glossy coat: a true reflection of the lamp frame hung over the table:
	// follow the mirrored ray up to the lamp's plane and test the frame there
	vec3 r = reflect(-v, n);
	vec3 w = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (r.y > 0.05) {
		vec2 hit = w.xz + r.xz * (lamp_y - w.y) / r.y;
		vec2 d = abs(hit) - (lamp_half - lamp_corner);
		float edge = length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0) - lamp_corner;
		float bar = abs(edge + lamp_bar * 0.5) - lamp_bar * 0.5;   // < 0 on the frame
		// only the two long bars, short of the corners: a whole ring hides the number
		bar = max(bar, abs(hit.y) - lamp_half.y * 0.62);
		// made of three panels each
		float part = lamp_half.y * 0.62 * 2.0 / 3.0;
		bar = max(bar, 0.035 - abs(abs(hit.y) - part * 0.5));
		float soft = clamp(fwidth(bar), 0.02, 0.3);
		col = mix(col, vec3(1.0), 0.7 * (1.0 - smoothstep(-soft, soft, bar)));
		col += vec3(0.08) * exp(-max(bar, 0.0) * 5.0);   // haze round the bars
	}
	float fres = pow(1.0 - ndv, 4.0);
	col += vec3(0.20, 0.19, 0.18) * fres * smoothstep(-0.3, 0.5, r.y);

	col *= smoothstep(-0.16, 0.01, w.y);   // no light down in the pockets (the cloth is y = 0)

	ALBEDO = inverse_aces(clamp(col, vec3(0.0), vec3(1.0)));
}
