shader_type spatial;
// Standing wall of drifting mist: a few quads one behind the other (fx "mist_wall" in the level JSON). Fades at its edges and
// near the camera. `amount` 0 = gone (ring opened, dawn).
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(0.85, 0.05, 0.12);
uniform float amount : hint_range(0.0, 1.0) = 1.0;
uniform float density = 0.42;
uniform float layer = 0.0;
uniform float aspect = 2.0;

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
	vec2 p = vec2(UV.x * aspect, UV.y) * 3.2 + layer * 5.7;
	float t = TIME * 0.11;
	float n = vnoise(p + vec2(t, t * 0.6)) * 0.55 + vnoise(p * 2.1 + vec2(-t * 1.4, t)) * 0.30 + vnoise(p * 4.7 + vec2(t * 2.0, 0.0)) * 0.15;
	float side = smoothstep(0.0, 0.16, UV.x) * smoothstep(1.0, 0.84, UV.x);
	float up = 1.0 - UV.y; // 0 at the ground
	float tall = smoothstep(1.0, 0.25, up + (n - 0.5) * 0.7);
	float foot = smoothstep(0.0, 0.08, up);
	ALBEDO = color * (0.12 + 2.2 * n * n);
	if (OUTPUT_IS_SRGB) {
		ALBEDO *= 4.5; // Compatibility blends in sRGB: the same colour came out almost black
	}
	ALPHA = clamp(smoothstep(0.22, 0.80, n + 0.15 * tall) * density, 0.0, 1.0) * side * tall * foot * amount * smoothstep(0.6, 3.0, -VERTEX.z);
}
