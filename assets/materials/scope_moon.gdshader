shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
// The moon in the telescope: the painted face, cut round; its alpha is the piece that has been shot off.
uniform sampler2D face : source_color, filter_linear_mipmap, repeat_disable;

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	vec4 t = texture(face, UV);
	ALBEDO = t.rgb * vec3(0.80, 0.85, 0.95) * (1.0 - 0.35 * smoothstep(0.75, 1.0, r));
	ALPHA = t.a * smoothstep(0.985, 0.965, r);
}
