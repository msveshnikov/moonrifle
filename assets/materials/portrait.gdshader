shader_type spatial;
// A painting of the family gallery. life 0 = a dull picture under old varnish, 1 = it lives: the figure breathes and stands
// apart from the scene behind it, the mist drifts, the colours glow. Two layers from blender/scripts/build_portraits.py.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D figure : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D scene : source_color, filter_linear_mipmap, repeat_disable;
uniform float life : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	float t = TIME + seed * 7.0;
	vec3 v = normalize(VIEW);
	vec2 par = vec2(dot(v, TANGENT), -dot(v, BINORMAL)) * 0.055 * life;      // the scene lies deeper than the figure
	vec2 ub = (UV - 0.5) * (1.0 - 0.10 * life) + 0.5 - par;
	ub.x += (noise(UV * 5.0 + vec2(t * 0.15, 0.0)) - 0.5) * 0.012 * life;
	vec3 back = texture(scene, clamp(ub, 0.0, 1.0)).rgb;
	float mist = noise(vec2(UV.x * 3.0 - t * 0.10, UV.y * 5.0 + t * 0.02)) * noise(vec2(UV.x * 7.0 + t * 0.07, UV.y * 9.0));
	back += vec3(0.20, 0.24, 0.34) * mist * smoothstep(0.35, 1.0, UV.y) * life;
	vec2 uf = UV;
	float up = 1.0 - UV.y;
	uf.y += sin(t * 1.35) * 0.0045 * up * life;                              // breath
	uf.x += sin(t * 0.55) * 0.010 * up * up * life;                          // weight from foot to foot
	uf.x += (noise(UV * 9.0 + vec2(0.0, t * 0.5)) - 0.5) * 0.006 * life;     // hair and cloth
	vec4 f = texture(figure, uf);
	vec3 c = mix(back, f.rgb, f.a);
	float lum = dot(c, vec3(0.3, 0.6, 0.1));
	vec3 dull = lum * vec3(0.62, 0.52, 0.38) + 0.008;
	float crack = smoothstep(0.035, 0.0, abs(noise(UV * vec2(22.0, 30.0) + noise(UV * 60.0)) - 0.5)) * 0.35;
	ALBEDO = mix(dull * (1.0 - crack), c, life);
	EMISSION = c * life * (0.55 + 0.10 * sin(t * 3.1) * noise(vec2(t * 2.0, seed)));
	ROUGHNESS = mix(0.42, 0.55, life);
	SPECULAR = 0.4;
}
