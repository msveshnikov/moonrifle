shader_type spatial;
// BEAM_* cards: soft additive moonlight, fades when seen edge-on and close to the camera, drifting dust.
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

uniform sampler2D beam : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 tint : source_color = vec4(0.45, 0.62, 1.0, 1.0);
uniform float energy = 0.35;

void fragment() {
	float a = texture(beam, UV).a;
	float face = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float dust = 0.85 + 0.15 * sin(UV.x * 40.0 + TIME * 0.25) * sin(UV.y * 9.0 - TIME * 0.35);
	ALBEDO = tint.rgb * energy;
	ALPHA = a * dust * smoothstep(0.02, 0.45, face) * smoothstep(0.4, 2.0, -VERTEX.z);
}
