shader_type spatial;
// The light of an old beacon: a soft column, brightest in its middle and near the fire, gone at the top.
render_mode unshaded, blend_add, cull_back, depth_draw_never, fog_disabled, shadows_disabled;

uniform vec3 color : source_color = vec3(0.55, 0.78, 1.0);
uniform float energy = 0.55;

varying float up;

void vertex() {
	up = clamp(VERTEX.y / 34.0 + 0.5, 0.0, 1.0);
}

void fragment() {
	float mid = pow(clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 2.6);
	float slow = 0.88 + 0.12 * sin(TIME * 1.3 - up * 9.0);
	ALBEDO = color * energy * mid * slow * pow(1.0 - up, 1.7) * smoothstep(0.0, 0.03, up);
}
