// Copyright (c) 2026 Bida Sim fork authors.
//
// film.gdshaderinc — for halls whose light is kept as it is, developed
// here the way Blender develops a picture, and mirrored by whatever shines (tools/film.gd).
uniform sampler3D film : filter_linear, repeat_disable;
uniform samplerCube seen : filter_linear_mipmap;      // from the middle of the room, EYE

const vec3 EYE = vec3(0.0, 0.58, 0.0);
uniform vec3 room_low = vec3(-3.4, -0.72, -4.9);
uniform vec3 room_high = vec3(3.4, 3.08, 4.9);
uniform bool closed = false;                          // no way out: not the hall on the rainy street
const float LINTEL = 2.62;                            // the top of the way out to the street
const float ACROSS = -13.5;
const float ROAD = -0.86;
const vec3 WARM = vec3(1.0, 0.72, 0.42) * 7.4;        // of a bulb over the table, per steradian
const vec3 STREET = vec3(1.0, 0.62, 0.28) * 33.4;

vec3 develop(vec3 light) {
	vec3 at = (log2(max(light, vec3(0.0)) + 0.000244140625) + 12.0) / 17.0;
	return textureLod(film, clamp(at, 0.0, 1.0) * (47.0 / 48.0) + 0.5 / 48.0, 0.0).rgb;
}

// Where a ray from p in the room (or on the street) ends.
vec3 ends(vec3 p, vec3 r) {
	vec3 d = sign(r) * max(abs(r), vec3(1e-4));
	vec3 far = (mix(room_low, room_high, step(vec3(0.0), r)) - p) / d;
	float t = min(far.x, min(far.y, far.z));
	bool out_there = p.z < room_low.z;
	if (!closed && (out_there || (t == far.z && r.z < 0.0 && p.y + r.y * t < LINTEL))) {
		t = (ACROSS - p.z) / min(d.z, -1e-4);
		if (r.z > -1e-3) {
			t = 12.0;
		}
		if (r.y < 0.0) {
			t = min(t, (ROAD - p.y) / d.y);
		}
	}
	return p + r * t;
}

vec3 around(vec3 p, vec3 r, float mip) {
	return textureLod(seen, ends(p, r) - EYE, mip).rgb;
}

// A bulb mirrored in something rough (GGX); `power` per steradian, `size` its radius.
vec3 glint(vec3 to, vec3 power, float size, vec3 n, vec3 v, float rough) {
	float d2 = dot(to, to);
	vec3 l = to / sqrt(d2);
	float nl = dot(n, l);
	if (nl <= 0.0) {
		return vec3(0.0);
	}
	vec3 h = normalize(l + v);
	float a = rough * rough + size / (2.0 * sqrt(d2));
	float a2 = a * a;
	float nh = clamp(dot(n, h), 0.0, 1.0);
	float q = nh * nh * (a2 - 1.0) + 1.0;
	float nv = max(dot(n, v), 0.02);
	float vis = 0.5 / (nl * sqrt(nv * nv * (1.0 - a2) + a2) + nv * sqrt(nl * nl * (1.0 - a2) + a2));
	float f = 0.04 + 0.96 * pow(1.0 - clamp(dot(l, h), 0.0, 1.0), 5.0);
	return power * (min(a2 / (PI * q * q), 400.0) * vis * f * nl / d2);
}
