// Copyright (c) 2026 Bida Sim fork authors.
//
// street_wet.gdshader — the ground of the pool hall on the rainy street: cement tiles with
// the damp of a wet night on them, and the road outside, which the rain never leaves alone.
// Both mirror the hall as the camera of tools/hall_mirrors.gd saw it.
shader_type spatial;
render_mode unshaded, shadows_disabled;

uniform sampler2D light : source_color, filter_linear_mipmap, repeat_disable;       // as baked
uniform sampler2D tile : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform samplerCube hall : source_color, filter_linear_mipmap;
uniform bool road = false;
uniform float gain = 1.0;
const vec3 LOW = vec3(-3.4, -0.72, -14.5);     // the walls, the floor and the shops across
const vec3 HIGH = vec3(3.4, 3.08, 4.9);

varying vec3 p;

void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 c = texture(light, UV).rgb * gain;
	if (!road) {
		vec3 t = texture(tile, p.xz / 0.40).rgb;
		c *= mix(vec3(dot(t, vec3(0.33))), t, 0.80);      // worn
	}
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float damp = texture(noise, p.xz * 0.23).r * 0.65 + texture(noise, p.xz * 0.9 + 0.3).r * 0.35;
	vec2 bump = (vec2(texture(noise, p.xz * 1.7).r, texture(noise, p.zx * 1.7 + 0.5).r) - 0.5) * 0.030;
	float wet;
	if (road) {
		wet = smoothstep(0.30, 0.62, damp);
		// drops: rings that open and fade, each cell in its own time
		for (int k = 0; k < 2; k++) {
			vec2 q = p.xz * (k == 0 ? 3.1 : 4.7) + float(k) * 7.3;
			vec2 cell = floor(q);
			vec3 h = fract(sin(vec3(dot(cell, vec2(127.1, 311.7)), dot(cell, vec2(269.5, 183.3)), dot(cell, vec2(419.2, 371.9)))) * 43758.5);
			float t = fract(TIME * (0.9 + 0.5 * h.z) + h.x);
			vec2 d = q - cell - 0.3 - 0.4 * h.xy;
			float r = length(d);
			bump += d / (r + 0.01) * sin((r - t * 0.45) * 55.0) * smoothstep(0.09, 0.0, abs(r - t * 0.45)) * (1.0 - t) * 0.16;
		}
		bump *= 1.6;
	} else {
		// what people carried in from the street: wettest at the door
		wet = 0.30 + 0.70 * smoothstep(0.62, 0.36, damp + 0.055 * (p.z + 3.0));
	}
	vec3 r = normalize(vec3(-v.x + bump.x, max(v.y, 0.03), -v.z + bump.y));
	vec3 far = (mix(LOW, HIGH, step(vec3(0.0), r)) - p) / (sign(r) * max(abs(r), vec3(1e-4)));
	vec3 there = p + r * min(far.x, min(far.y, far.z));
	float blur = mix(5.2, road ? 2.2 : 2.6, wet);
	vec3 seen = textureLod(hall, there, blur).rgb;
	// the table stands in the way, and over it hang the lamps
	vec2 past = p.xz + r.xz * 0.60 / r.y;
	float table = smoothstep(-0.10, 0.10, max(abs(past.x) - 0.76, abs(past.y) - 1.40));
	vec2 up = p.xz + r.xz * 1.80 / r.y;
	up.y -= 0.8 * clamp(round(up.y / 0.8), -1.0, 1.0);
	float lamp = smoothstep(0.20 + 0.16 * (1.2 - wet), 0.12, length(up));
	seen = (seen + vec3(1.0, 0.86, 0.62) * lamp) * mix(0.06, 1.0, table);
	float fres = mix(0.025, road ? 0.09 : 0.085, wet) + mix(0.22, road ? 0.55 : 0.70, wet) * pow(1.0 - clamp(v.y, 0.0, 1.0), road ? 3.0 : 4.0);
	ALBEDO = c * (road ? 1.0 : mix(1.0, 0.80, wet * wet)) + seen * fres;
}
