shader_type spatial;
// Forest ground (Mobile and Compatibility). Vertex colour = splat weights painted by blender/scripts/terrain.py:
// R dirt path, G needles and leaves, B cobble/rock, the rest is moss. UVs are world XZ in metres.
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D moss : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D litter : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ground_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float tile = 2.4;
uniform float brightness = 1.35;
uniform float path_brightness = 1.7;
uniform float normal_strength = 0.8;
uniform vec3 tint = vec3(1.0);

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

// second, rotated and larger sample hides the tiling
vec3 tex2(sampler2D t, vec2 uv) {
	return mix(texture(t, uv).rgb, texture(t, mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * uv * 0.37).rgb, 0.4);
}

void fragment() {
	vec2 uv = wpos.xz / tile;
	vec3 w = COLOR.rgb;
	vec3 m = tex2(moss, uv);
	// break the vertex-sized blend with fine noise
	float n = vnoise(wpos.xz * 1.7) * 0.6 + vnoise(wpos.xz * 5.3) * 0.4;
	w = clamp((w - 0.42 + (n - 0.5) * 0.6) * 2.8 + 0.5, 0.0, 1.0) * smoothstep(0.02, 0.12, w);
	vec3 c = mix(m, tex2(litter, uv), w.g);
	c = mix(c, tex2(dirt, uv) * path_brightness, w.r);
	// steep banks: project the rock from the side instead of stretching it
	vec3 an = abs(wnrm);
	vec2 side = an.x > an.z ? wpos.zy : wpos.xy;
	c = mix(c, mix(texture(rock, side / tile * 0.9).rgb, tex2(rock, uv * 0.9), smoothstep(0.60, 0.80, an.y)), w.b);
	ALBEDO = c * brightness * tint;
	NORMAL_MAP = texture(ground_normal, uv).rgb;
	NORMAL_MAP_DEPTH = normal_strength;
	ROUGHNESS = mix(0.95, 0.8, w.b);
	SPECULAR = 0.25;
}
