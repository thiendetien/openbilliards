// Copyright (c) 2026 Bida Sim fork authors.
//
// ball_shadow.gdshader — the dark on the cloth round one ball, worked out where it is
// drawn: a close one under its belly, and what the ball really keeps off of the big lamp
// over the table. That one is faint and leans away from the middle of the table.
// The square is laid at the foot of the ball and scaled up by main.gd as the ball rises.
shader_type spatial;
render_mode unshaded, depth_draw_never;

uniform float radius = 0.028575;
uniform float close = 1.12;           // how far the close one reaches [ball radii]
uniform float cast = 0.80;            // how dark the lamp's shadow gets; the hall lights it too. 0: none, for slow devices
uniform float around = 0.0;            // the wide soft dark round its foot, where it keeps the hall off
uniform bool shades = false;          // two round lamps instead
const vec2 LAMP = vec2(0.53, 1.12);   // the two rows of light (x), and the ends of them (z)
const float LAMP_Y = 1.05;

varying vec3 at;
varying flat vec3 ball;               // its middle
varying flat float rise;              // how far off the cloth it is

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	rise = (length(MODEL_MATRIX[0].xyz) - 1.0) / 6.0;
	ball = MODEL_MATRIX[3].xyz + vec3(0.0, radius + rise, 0.0);
}

void fragment() {
	float x = length(at.xz - ball.xz) / (radius * close * (1.0 + 6.0 * rise));
	float under = 0.92 * (1.0 - smoothstep(0.22, 1.0, x)) * (1.0 - clamp(rise * 4.0, 0.0, 0.9));
	float wide = length(at.xz - ball.xz) / (radius * 2.6);
	under = 1.0 - (1.0 - under) * (1.0 - around * pow(1.0 - min(wide, 1.0), 1.6) * (1.0 - clamp(rise * 8.0, 0.0, 1.0)));
	// ten pieces of the lamp: how much of each the ball hides from this place
	vec3 to = ball - at;
	float hidden = 0.0;
	float all = 1e-6;
	// seen from above it would be a ring round the ball: none there
	float down = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz).y;
	float dark = cast * (shades ? 0.72 : 1.0) * (1.0 - smoothstep(0.50, 0.85, down));
	for (int i = 0; i < 10 && dark > 0.0; i++) {
		vec3 way = vec3((float(i & 1) * 2.0 - 1.0) * LAMP.x, LAMP_Y, (float(i >> 1) - 2.0) * 0.5 * LAMP.y) - at;
		if (shades) {
			way = vec3((float(i >> 1) - 2.0) * 0.045, LAMP_Y, (float(i & 1) * 2.0 - 1.0) * 0.62) - at;
		}
		float d2 = dot(way, way);
		float light = 1.0 / (d2 * d2);
		float along = dot(to, way) / sqrt(d2);
		float past = sqrt(max(dot(to, to) - along * along, 0.0));
		float soft = 0.004 + (shades ? 0.09 : 0.13) * max(along, 0.0);            // a piece is about as wide as it is far away / 5
		hidden += light * step(0.0, along) * (1.0 - smoothstep(radius - soft, radius + soft, past));
		all += light;
	}
	ALBEDO = vec3(0.0);
	ALPHA = 1.0 - (1.0 - under) * (1.0 - dark * hidden / all);
}
