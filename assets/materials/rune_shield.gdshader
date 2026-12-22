shader_type spatial;
// Leo's shield of runes: a disc of light with two rings, turning rune strokes between them and a soft hexagonal net inside.
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(0.34, 0.62, 1.0);
uniform float power = 0.0;                  // 0 hidden .. 1 raised
uniform float flash = 0.0;                  // a blow lands on it
uniform float burn = 0.0;                   // 0 fresh .. 1 about to go out

float ring(float r, float at, float w) {
	return exp(-pow((r - at) / w, 2.0));
}

float hex(vec2 p) {
	p = abs(p);
	float c = max(dot(p, normalize(vec2(1.0, 1.73))), p.x);
	return c;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float open = smoothstep(0.0, 1.0, power);
	float edge = 0.92 * open + 0.02;
	float k = r / max(edge, 0.01);
	float g = ring(k, 0.95, 0.022) * 1.3 + ring(k, 0.70, 0.014) * 0.8 + ring(k, 0.36, 0.010) * 0.35;
	// strokes between the rings, twelve cells that turn slowly
	float turn = a / 6.28318 * 12.0 + TIME * 0.35;
	float cell = floor(turn);
	vec2 q = vec2(fract(turn) * 2.0 - 1.0, (k - 0.825) / 0.105);
	float h = fract(sin(cell * 12.9898) * 43758.5);
	float bar = step(abs(q.y), 0.8);
	float s = exp(-pow((q.x + 0.28) * 9.0, 2.0)) * bar;
	s += exp(-pow((q.x - q.y * (h > 0.5 ? 0.4 : -0.4) - 0.05) * 8.0, 2.0)) * bar * step(q.x, 0.45);
	s += exp(-pow((q.x - 0.32 + abs(q.y) * h * 0.6) * 9.0, 2.0)) * bar * step(0.3, h);
	g += s * 0.9 * step(0.72, k) * step(k, 0.93);
	// the net inside
	vec2 u = p * 5.0;
	vec2 f1 = mod(u, vec2(1.0, 1.732)) - vec2(0.5, 0.866);
	vec2 f2 = mod(u + vec2(0.5, 0.866), vec2(1.0, 1.732)) - vec2(0.5, 0.866);
	float d = min(hex(f1), hex(f2));
	g += smoothstep(0.44, 0.5, d) * 0.20 * smoothstep(0.70, 0.1, k);
	g += 0.05 * step(k, 0.95);
	g += flash * (exp(-k * k * 3.0) * 1.5 + ring(k, 1.0 - flash * 0.7, 0.10)) * step(k, 1.05);
	float flicker = 1.0 - burn * (0.35 + 0.35 * sin(TIME * 38.0));
	ALBEDO = mix(color, vec3(0.9, 0.96, 1.0), clamp(flash * 0.7 + g * 0.12, 0.0, 1.0)) * g * open * flicker * 1.5;
}
