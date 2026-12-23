shader_type sky;
// Painted sky for `outside` and `greenhouse`: gradient, haze at the horizon, one huge moon (or a soft sun at dawn), slow-looking
// clouds lit by it, stars. Everything is still on purpose: without TIME the radiance map is computed only once.
// Set through LevelBuilder.apply_preset from "sky" in the level JSON.

uniform vec3 top_color : source_color = vec3(0.10, 0.15, 0.32);
uniform vec3 horizon_color : source_color = vec3(0.28, 0.30, 0.50);
uniform vec3 haze_color : source_color = vec3(0.45, 0.20, 0.40);
uniform vec3 moon_color : source_color = vec3(0.86, 0.91, 1.0);
uniform vec3 moon_dir = vec3(-0.2, 0.44, -0.875);
uniform float moon_size = 0.14;      // angular radius, radians
uniform sampler2D moon_face : source_color, filter_linear_mipmap, repeat_disable, hint_default_white;      // tools/make_moon.py; A = the part that has not broken out
uniform float moon_light = 0.62;     // brighter than about 0.7 burns the seas and craters out
uniform float clouds : hint_range(0.0, 1.0) = 0.8;
uniform float stars : hint_range(0.0, 1.0) = 0.8;

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) {
	float s = 0.0, a = 0.5;
	for (int i = 0; i < 5; i++) {
		s += a * vnoise(p);
		p = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 2.03 + 7.1;
		a *= 0.5;
	}
	return s;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = max(d.y, 0.0);
	vec3 c = mix(horizon_color, top_color, smoothstep(0.0, 0.55, h));
	c = mix(haze_color, c, smoothstep(-0.05, 0.16, d.y));
	vec3 m = normalize(moon_dir);
	float ang = acos(clamp(dot(d, m), -1.0, 1.0));
	float glow = exp(-ang * 7.0) * 0.40 + exp(-ang * 2.4) * 0.05;

	// stars
	vec2 sp = vec2(atan(d.x, -d.z) * 60.0, d.y * 75.0);
	vec2 si = floor(sp);
	float r = hash(si + 3.7);
	float star = step(0.94, r) * smoothstep(0.20, 0.0, length(fract(sp) - 0.5 - 0.3 * (vec2(hash(si + 1.3), hash(si + 8.1)) - 0.5)));
	c += star * stars * (0.35 + 0.65 * fract(r * 77.0)) * smoothstep(0.06, 0.35, d.y);

	// the disc: a painted face; the sun of the morning is small and has none
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), m));
	vec3 up = cross(m, right);
	vec2 q = vec2(dot(d, right), dot(d, up)) / sin(moon_size);
	float disc = smoothstep(1.0, 0.975, length(q)) * step(0.0, dot(d, m));
	float big = step(0.05, moon_size);
	vec4 tex = texture(moon_face, vec2(0.5 - q.x * 0.496, 0.5 - q.y * 0.496));
	vec3 face = mix(moon_color, tex.rgb * moon_color, big);
	float there = disc * mix(1.0, tex.a, big);

	// clouds, flattened towards the horizon
	vec2 cp = d.xz / (h + 0.22);
	float f = fbm(cp * 1.7 + 2.0);
	float cl = smoothstep(0.46, 0.74, f) * clouds * smoothstep(0.0, 0.12, d.y);
	float edge = smoothstep(0.46, 0.58, f) * (1.0 - smoothstep(0.58, 0.80, f));
	c = mix(c, face * mix(1.25, moon_light, big), there);
	c += moon_color * glow * (1.0 - disc) * 0.55;
	vec3 cloud = mix(horizon_color * 0.75, top_color, 0.35) + moon_color * (edge * 0.42 + 0.05) * (glow * 1.5 + 0.015);
	c = mix(c, cloud, cl * mix(0.85, 0.30, disc));
	COLOR = c;
}
