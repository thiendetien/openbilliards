// Copyright (c) 2026 Bida Sim fork authors.
//
// cloth.gdshaderinc — worsted cloth: the weave tinted with the chosen colour, no gloss.
// Shared by cloth.gdshader and cloth_lit.gdshader (LIT).
#include "cue_shadow.gdshaderinc"
#ifdef LIT
#include "lit.gdshaderinc"
uniform float gain = 1.0;         // the screen brightness of a cloth in full light
uniform float pool = 0.0;         // how much the light gathers in the middle of the table, 0: even all over
uniform float sheen = 0.0;        // how much of the lamp shows in the nap where the eye skims over it
uniform float uneven = 0.0;       // how much the nap lies this way and that
#ifdef ULTRA
uniform sampler2D fibres : filter_linear_mipmap_anisotropic, repeat_enable;      // tools/ultra_skins.py
#endif
uniform sampler2D nap : filter_linear_mipmap, repeat_enable;
uniform float fill = 0.0;         // light from all round the hall, for one whose lamps only reach the bed
#endif

uniform vec3 tint : source_color = vec3(0.3);
uniform sampler2D weave : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float repeat_m = 0.024;   // one repeat of the weave; UVs are in metres

// Chalk lines on the bed: the head string, and the break box from there to the head rail.
uniform vec2 chalked = vec2(0.0);   // half width and half length of the table [m]; 0 = no lines
const float CHALK_WIDE = 0.002;     // [m]
const float CHALK = 0.06;           // how much of it is left on the cloth

// What play has left on the bed (tools/wear.py), 0.5: clean. 0: the shader skips it.
uniform sampler2D wear : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float worn = 0.0;

// The name of the hall on the face of the cushions, the side towards the balls (tools/cloth_print.py).
uniform sampler2D words : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float printed = 0.0;        // how strong the ink is, 0: none
uniform vec3 ink = vec3(0.0);
uniform float line_of = 0.0;        // which of the LINES it is
const float LINES = 6.0;
const vec2 WORDS = vec2(0.240, 0.030);      // [m]
const float WORDS_AT = 0.0195;      // the middle of them above the bed; the nose is at 0.0365
const float ON_LONG = 0.93;         // how far from the middle of the table along the long rails
const float ON_SHORT = 0.36;

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// How much of a pixel `off` from the middle of a line lies on it, `past` its ends or not.
// Far off, thinner than a pixel, a line gets fainter instead of breaking up.
float chalk(float off, float past, float px) {
	return clamp((max(CHALK_WIDE, px) * 0.5 - abs(off)) / px + 0.5, 0.0, 1.0) * min(CHALK_WIDE / px, 1.0) * step(past, 0.0);
}

void fragment() {
	vec2 px = fwidth(UV) + 1e-6;
	float from_string = UV.y + chalked.y * 0.5;      // the head rail is towards -y
	float line = max(
		chalk(from_string, abs(UV.x) - (chalked.x - 0.025), px.y),
		chalk(abs(UV.x) - chalked.x / 3.0, max(from_string, -from_string - (chalked.y * 0.5 - 0.06)), px.x));
	line *= 0.8 + 0.2 * sin(UV.x * 41.0 + UV.y * 23.0) * sin(UV.x * 17.0 - UV.y * 31.0 + 1.0);   // worn
	ALBEDO = mix(tint, vec3(0.55), line * CHALK) * texture(weave, UV / repeat_m).r;
	if (worn > 0.0) {
		float w = (texture(wear, UV / (2.0 * chalked) + 0.5).r - 0.5) * 2.0;
		ALBEDO = mix(ALBEDO, ALBEDO * 0.62 + vec3(0.014, 0.036, 0.048), max(-w, 0.0) * worn);   // blue dust
		ALBEDO = mix(ALBEDO, ALBEDO * 1.25 + vec3(0.035), max(w, 0.0) * worn);                   // rubbed pale
	}
	if (printed > 0.0) {
		bool long_rail = abs(at.x) - 0.635 > abs(at.z) - 1.27;
		vec2 away = long_rail ? vec2(sign(at.x), 0.0) : vec2(0.0, sign(at.z));
		float along = dot(at.xz, vec2(-away.y, away.x));
		along -= long_rail ? sign(along) * ON_LONG : ON_SHORT;
		vec2 q = vec2(along, WORDS_AT - at.y) / WORDS + 0.5;
		vec2 in_it = step(vec2(0.0), q) * step(q, vec2(1.0));
		ALBEDO = mix(ALBEDO, ink, printed * texture(words, vec2(q.x, (q.y + line_of) / LINES)).r * in_it.x * in_it.y);
	}
#ifdef LIT
	// the nap: hairs standing up catch the light where the eye skims over them
	float skim = 1.0 - abs(dot(normalize(NORMAL), VIEW));
	skim *= skim * skim;
	ALBEDO = (ALBEDO * (0.95 + 0.30 * skim) + vec3(0.003 + 0.011 * skim)) * gain;
#ifdef ULTRA
	float hair = texture(fibres, at.xz / 0.080).r * 0.6 + texture(fibres, mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80)) * at.xz / 0.131).r * 0.4 - 0.5;
	ALBEDO *= max(1.0 + hair * (1.7 + 2.2 * skim), 0.0);
#endif
	if (uneven > 0.0) {
		float lie = texture(nap, at.xz * vec2(7.0, 5.0)).r * 0.5 + texture(nap, at.zx * vec2(19.0, 23.0)).r * 0.5 - 0.5;
		ALBEDO *= 1.0 + uneven * lie * (0.6 + 1.4 * skim);
	}
	if (pool > 0.0) {
		float far = smoothstep(0.10, 1.25, length(at.xz / vec2(0.74, 1.36)));
		ALBEDO *= mix(vec3(1.0), mix(vec3(1.42, 1.38, 1.30), vec3(0.34, 0.38, 0.46), far), pool);
	}
	if (sheen > 0.0) {
		vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
		vec2 up = at.xz - v.xz / max(v.y, 0.04) * 1.05;                 // where the lamp's height is met
		vec2 off = max(abs(up) - vec2(0.45, 0.95), 0.0);
		ALBEDO += (ALBEDO * 0.9 + vec3(0.05, 0.048, 0.045)) * sheen * exp(-dot(off, off) * 1.1) * pow(1.0 - clamp(v.y, 0.0, 1.0), 2.5);
	}
	vec4 light = light_at(UV2, cue_light(at));
	ALBEDO *= light.rgb + fill * mix(0.45, 1.0, light.a) * (1.0 - smoothstep(0.0, 0.55, light.g));      // only where the lamps do not reach
#else
	ALBEDO *= COLOR.r * cue_light(at);      // vertex colour: the shaded front of the cushions
	ROUGHNESS = 1.0;
	// The engine's area light breaks down where a face looks straight at the eye and
	// leaves a speck there: keep the normal a hair off that direction.
	if (distance(NORMAL, VIEW) < 0.04) {
		NORMAL = normalize(VIEW + vec3(0.04, 0.0, 0.0));
	}
#endif
}
