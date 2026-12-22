shader_type spatial;
// Crimson star on the WEAK_spot socket: a quad that turns to the camera and is pulled a little towards it, so that the body
// hides it only when the spot is really on the far side.
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(1.0, 0.06, 0.05);
uniform float energy = 1.7;
uniform float glow : hint_range(0.0, 1.0) = 1.0;
uniform float pull = 0.1;

void vertex() {
	vec3 center = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 v = center + vec3(VERTEX.xy * size, 0.0);
	v -= normalize(center) * pull;
	POSITION = PROJECTION_MATRIX * vec4(v, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float fade = smoothstep(1.0, 0.35, r);
	float t = TIME * 0.35;
	vec2 q = mat2(vec2(cos(t), sin(t)), vec2(-sin(t), cos(t))) * p;
	vec2 d = abs(vec2(p.x + p.y, p.x - p.y)) * 0.7071;
	float rays = 0.012 / (abs(p.x) + 0.012) * 0.012 / (abs(p.y) + 0.012) * 9.0; // upright cross
	rays += 0.007 / (d.x + 0.012) * 0.007 / (d.y + 0.012) * 9.0;                // small diagonal cross
	float sparks = pow(max(0.0, sin(atan(q.y, q.x) * 7.0)), 6.0) * 0.12 / (r + 0.25);
	float core = exp(-r * r * 260.0) * 1.35 + exp(-r * r * 9.0) * 0.26;
	float pulse = 0.8 + 0.2 * sin(TIME * 5.3);
	float a = (core + min(rays, 0.8) + sparks) * fade * pulse * glow;
	ALBEDO = mix(color, vec3(1.0, 0.75, 0.65), clamp(core - 0.7, 0.0, 1.0)) * a * energy;
}
