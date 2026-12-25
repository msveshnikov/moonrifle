shader_type spatial;
render_mode unshaded, cull_front, fog_disabled, shadows_disabled;
// The sky behind the forest in the telescope: every ring has its own hour, so night and morning stand side by side.

uniform vec4 day = vec4(0.0);        // 1 where the sun is up, one number per ring
uniform vec4 az = vec4(0.0);         // where the rings are, radians, 0 = -Z, right is positive
varying vec3 dir;

void vertex() {
	dir = normalize(VERTEX);
}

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

void fragment() {
	vec3 d = normalize(dir);
	float a = atan(d.x, -d.z);
	vec4 w = smoothstep(vec4(0.36), vec4(0.10), abs(vec4(a) - az)) * day;
	float sun = clamp(max(max(w.x, w.y), max(w.z, w.w)), 0.0, 1.0);
	float h = max(d.y, 0.0);
	vec3 night = mix(vec3(0.075, 0.03, 0.12), vec3(0.008, 0.016, 0.07), smoothstep(-0.02, 0.35, d.y));
	vec3 dawn = mix(vec3(1.0, 0.50, 0.22), vec3(0.16, 0.24, 0.50), smoothstep(-0.02, 0.42, d.y));
	vec2 cp = vec2(a * 9.0, d.y * 26.0);
	float n = vnoise(cp) * 0.5 + vnoise(cp * 2.1 + 3.0) * 0.26 + vnoise(cp * 4.4 + 7.0) * 0.15 + vnoise(cp * 9.3 + 1.0) * 0.09;
	float cloud = smoothstep(0.50, 0.80, n) * smoothstep(0.02, 0.12, d.y);
	night += vec3(0.05, 0.05, 0.11) * cloud;
	dawn += vec3(0.42, 0.20, 0.12) * cloud;
	vec2 sp = vec2(a * 110.0, d.y * 120.0);
	vec2 si = floor(sp);
	float r = hash(si + 3.7);
	float star = step(0.93, r) * smoothstep(0.17, 0.0, length(fract(sp) - 0.5 - 0.3 * (vec2(hash(si + 1.3), hash(si + 8.1)) - 0.5)));
	night += star * (0.5 + 0.5 * sin(TIME * (1.0 + 4.0 * hash(si)) + r * 90.0)) * 0.9 * smoothstep(0.03, 0.2, d.y);
	ALBEDO = mix(night, dawn, sun);
}
