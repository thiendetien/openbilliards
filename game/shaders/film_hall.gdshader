// Copyright (c) 2026 Bida Sim fork authors.
//
// film_hall.gdshader — a hall whose light Blender worked out, shown as Blender shows it
// (film.gdshaderinc). Smooth things give back the lamps and the hall around them.
shader_type spatial;
render_mode unshaded, shadows_disabled;

#include "film.gdshaderinc"

uniform sampler2D picture : filter_linear_mipmap_anisotropic, repeat_disable;       // sqrt(light / bright)
uniform float bright = 1.0;
uniform sampler2D art : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool per_vertex = false;          // light at the corners, as sqrt(light / 4), times the printed atlas; alpha: how rough
uniform float dim = 1.0;                              // what stands behind the table keeps back
uniform bool outside = false;             // only shown
uniform float dado = -9.0;                // the walls are glossy paint up to here

varying vec3 p;
varying vec3 n;

void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	n = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 c;
	float rough = 1.0;
	if (per_vertex) {
		c = COLOR.rgb * COLOR.rgb * 4.0 * texture(art, UV).rgb;
		rough = COLOR.a;
	} else {
		c = texture(picture, UV).rgb;
		c *= c * bright;
		rough = p.y < dado ? 0.40 : 1.0;
	}
	if (!outside && rough < 0.9) {
		vec3 m = normalize(n);
		vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
		float nv = clamp(dot(m, v), 0.0, 1.0);
		float a = rough * rough;
		float f = 0.04 + (max(1.0 - rough, 0.04) - 0.04) * pow(1.0 - nv, 5.0);
		// where little light comes, little is there to be mirrored
		float open = smoothstep(0.0, 0.05, dot(c, vec3(0.4)));
		c += around(p, reflect(-v, m), 8.0 + log2(a * 0.7 + 0.004)) * f * mix(0.35, 1.0, open);
		for (float e = -0.62; e < 1.0; e += 1.24) {
			c += glint(vec3(0.0, 1.03, e) - p, WARM, 0.06, m, v, rough) * open;
		}
	}
	ALBEDO = develop(c * dim);
}
