// Copyright (c) 2026 Bida Sim fork authors.
//
// rain.gdshader — rain on a sheet that hangs across the street (UV in metres), lit by the
// lamps and the signs behind it.
shader_type spatial;
render_mode unshaded, shadows_disabled, blend_add, depth_draw_never, cull_disabled;

uniform float seed = 0.0;
uniform float strength = 0.022;

void fragment() {
	float px = fwidth(UV.x);
	float sum = 0.0;
	for (int k = 0; k < 2; k++) {
		float wide = k == 0 ? 0.050 : 0.083;               // metres of street to a drop
		float x = UV.x + UV.y * 0.035;                     // a little wind
		float column = floor(x / wide);
		vec2 h = fract(sin(vec2(column * 12.99 + seed, column * 78.23 + seed * 3.1 + float(k))) * 43758.5);
		float fall = UV.y + TIME * (7.2 + 2.2 * h.x) + h.y * 40.0;
		float every = 1.3 + 1.7 * h.x;
		float t = fract(fall / every) * every;             // metres above the foot of the drop
		float line = max(0.0014, px * 0.5);
		float off = abs(x - (column + 0.2 + 0.6 * h.y) * wide);
		sum += smoothstep(line * 1.6, line * 0.4, off) * smoothstep(0.0, 0.05, t) * smoothstep(0.42, 0.10, t) * 0.0014 / line;
	}
	ALBEDO = vec3(0.62, 0.72, 0.90) * sum * strength;
}
