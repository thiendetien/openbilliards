// Copyright (c) 2026 Bida Sim fork authors.
//
// studio.gdshader — the studio hall. Its light was worked out beforehand
// (tools/blender/studio.py), so this only shows it, with a breath of haze.
shader_type spatial;
render_mode unshaded, shadows_disabled;

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool per_vertex = false;      // the light comes with the corners, times the printed atlas
uniform float gain = 1.0;
uniform vec3 haze = vec3(0.0065, 0.0085, 0.0155);
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform float grain_scale = 0.0;      // per metre of floor, 0: none
uniform float grain_depth = 0.20;     // how far it goes either way
uniform float sheen = 0.0;            // the floor gives back a little of the hall, 0: nothing does

varying vec3 p;

void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// What a satin floor shows at a low angle: the lamp past the table, the line of light and
// the boards at the edge of the stage, the red corners. All of it soft.
vec3 mirrored(vec3 r, float rough) {
	const vec2 stage = vec2(4.42, 5.22);
	vec2 to = (stage - sign(r.xz) * p.xz) / (abs(r.xz) + 1e-3);
	float wall = min(to.x, to.y);
	float h = r.y * wall;
	vec3 q = p + r * wall;
	vec3 c = vec3(0.16, 0.36, 1.0) * 0.55 * exp(-h * 7.0) + vec3(0.030, 0.055, 0.170) * smoothstep(1.25, 0.45, h);
	float corner = smoothstep(2.4, 4.6, min(abs(q.x), abs(q.z)));
	c += vec3(0.42, 0.055, 0.025) * corner * smoothstep(0.7, 1.6, h) * smoothstep(6.0, 1.8, h);
	vec2 up = p.xz + r.xz * 1.77 / r.y;
	float lamp = 1.0 - smoothstep(-rough, rough, max(abs(abs(up.x) - 0.545) - 0.28, abs(up.y) - 1.42));
	vec2 past = p.xz + r.xz * 0.62 / r.y;
	float table = smoothstep(-0.12, 0.12, max(abs(past.x) - 0.76, abs(past.y) - 1.40));
	float clear = smoothstep(0.2, 1.5, max(abs(p.x) - 0.75, abs(p.z) - 1.40));      // the table stands in its way
	return c * clear + vec3(0.9, 0.87, 0.82) * lamp * table;
}

void fragment() {
	vec3 c = texture(picture, UV).rgb;
	if (per_vertex) {
		c *= COLOR.rgb * COLOR.rgb * 2.0;     // stored as sqrt(light / 2)
	}
	if (grain_scale > 0.0) {
		c *= 1.0 + grain_depth * (2.0 * texture(grain, p.xz * grain_scale).r - 1.0);
	}
	if (sheen > 0.0) {
		vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
		vec2 bump = (texture(grain, p.xz * 0.37).rg - 0.5) * 0.05;
		vec3 r = normalize(vec3(-v.x + bump.x, max(v.y, 0.02), -v.z + bump.y));
		float fres = 0.022 + 0.42 * pow(1.0 - clamp(v.y, 0.0, 1.0), 4.0);
		c += mirrored(r, 0.30) * fres * sheen / gain * 0.5;
	}
	float far = length(VERTEX);
	c = c * gain * mix(1.0, 0.82, smoothstep(6.0, 20.0, far)) + haze * (1.0 - exp(-max(far - 1.5, 0.0) * 0.16));
	ALBEDO = c;
}
