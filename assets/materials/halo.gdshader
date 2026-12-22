shader_type spatial;
// Soft glow round a flame (effects of the type "halo"): a card that turns to the camera, a little pulled towards it so that the
// candle itself does not cut it. The scale of the node is the size of the card. Flickers slowly, every flame in its own rhythm.
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, shadows_disabled, fog_disabled;

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 color : source_color = vec3(1.0, 0.62, 0.28);
uniform float energy = 0.35;

varying float flicker;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float ph = fract(sin(dot(o, vec3(12.99, 37.7, 78.23))) * 437.58) * 6.28;
	flicker = 0.9 + 0.07 * sin(TIME * 6.1 + ph) + 0.05 * sin(TIME * 13.7 + ph * 2.0);
	vec3 center = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec2 s = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	vec3 v = center + vec3(VERTEX.xy * s, 0.0) - normalize(center) * min(0.3, s.x * 0.25);
	POSITION = PROJECTION_MATRIX * vec4(v, 1.0);
	VERTEX = v;
}

void fragment() {
	ALBEDO = color * energy * flicker;
	ALPHA = texture(tex, UV).a * smoothstep(0.5, 2.0, -VERTEX.z);
}
