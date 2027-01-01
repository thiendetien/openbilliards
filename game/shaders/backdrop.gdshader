// Copyright (c) 2026 Bida Sim fork authors.
//
// backdrop.gdshader — the picture of the hall (backdrop.gd) behind everything else, out of focus.
// The engine's own blur spreads each place evenly over a disc: thin things, such as letters, then show
// twice, as if one saw double. These pictures were softened from the middle outwards (soften.gdshader).
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "tonemap.gdshaderinc"

uniform sampler2D picture : source_color, filter_linear, repeat_disable;
uniform sampler2D soft : filter_linear, repeat_disable;
uniform sampler2D softer : filter_linear, repeat_disable;
uniform float far = 3.0;              // from here on it is blurred [m in front of the camera]
uniform float over = 1.6;             // and wholly this much further
uniform float floor_y = -0.72;
uniform vec3 walls = vec3(4.7, 3.5, 5.5);      // about: they only tell how far off a place is

// Without the squares a small picture shows when it is drawn large.
vec3 smooth_(sampler2D from, vec2 uv) {
	vec2 size = vec2(textureSize(from, 0));
	vec2 p = uv * size - 0.5;
	vec2 f = fract(p);
	p = floor(p);
	vec2 f2 = f * f;
	vec2 f3 = f2 * f;
	vec2 w0 = (1.0 - f) * (1.0 - f) * (1.0 - f) / 6.0;
	vec2 w1 = (4.0 - 6.0 * f2 + 3.0 * f3) / 6.0;
	vec2 w3 = f3 / 6.0;
	vec2 w2 = 1.0 - w0 - w1 - w3;
	vec2 a = w0 + w1;
	vec2 b = w2 + w3;
	vec2 from_a = (p - 0.5 + w1 / a) / size;
	vec2 from_b = (p + 1.5 + w3 / b) / size;
	return (textureLod(from, from_a, 0.0).rgb * a.x + textureLod(from, vec2(from_b.x, from_a.y), 0.0).rgb * b.x) * a.y
		+ (textureLod(from, vec2(from_a.x, from_b.y), 0.0).rgb * a.x + textureLod(from, from_b, 0.0).rgb * b.x) * b.y;
}

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1e-7, 1.0);      // as far off as there is
}

void fragment() {
	vec4 p = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 0.5, 1.0);
	vec3 ray = mat3(INV_VIEW_MATRIX) * (p.xyz / -p.z);              // one metre forwards
	vec3 box = vec3(sign(ray.x) * walls.x, ray.y < 0.0 ? floor_y : walls.y, sign(ray.z) * walls.z);
	vec3 hit = (box - CAMERA_POSITION_WORLD) / (abs(ray) + 1e-5) * sign(ray);
	float much = smoothstep(0.0, 1.0, (min(hit.x, min(hit.y, hit.z)) - far) / over) * 2.0;
	vec3 c;
	if (much >= 1.0) {
		c = smooth_(softer, SCREEN_UV);
		if (much < 2.0) {
			c = mix(smooth_(soft, SCREEN_UV), c, much - 1.0);
		}
	} else {
		c = textureLod(picture, SCREEN_UV, 0.0).rgb;
		if (much > 0.0) {
			c = mix(c, smooth_(soft, SCREEN_UV), much);
		}
	}
	ALBEDO = inverse_aces(c);
}
