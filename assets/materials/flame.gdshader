shader_type spatial;
// 4-frame flame flipbook for the FLAME_* cards (the mesh UVs show frame 0). Turns around Y towards the camera is
// not needed: every flame is two crossed cards. Set instance uniform `lit` to 0 to put the fire out.
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

uniform sampler2D sheet : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0, 0.62, 0.26, 1.0);
uniform float energy = 1.35;
uniform float fps = 9.0;
uniform float lit : hint_range(0.0, 1.0) = 1.0;

varying float phase;

void vertex() {
	vec3 o = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	phase = floor(fract(sin(dot(floor(o.xz * 2.0), vec2(12.9898, 78.233))) * 43758.5453) * 4.0);
}

void fragment() {
	float f = TIME * fps + phase;
	float a = mod(floor(f), 4.0), b = mod(floor(f) + 1.0, 4.0);
	vec4 c = mix(texture(sheet, UV + vec2(a * 0.25, 0.0)), texture(sheet, UV + vec2(b * 0.25, 0.0)), fract(f));
	float core = smoothstep(0.35, 1.0, c.a);
	ALBEDO = mix(tint.rgb, vec3(1.0, 0.93, 0.72), core) * energy;
	ALPHA = c.a * lit;
}
