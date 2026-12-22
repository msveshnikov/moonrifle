// Skin of the forest beasts and of Felix. `curse` 0 = a living animal, 1 = fully cursed: darker, grey, crimson rim, burning
// eyes. Drive it through CreatureVisuals (scripts/creature_visuals.gd), which gives every creature its own material.
// fx_mask: R = eyes, G = soft glow around the weak spot.
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rm_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D fx_mask : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform float roughness = 0.9;
uniform float metallic = 0.0;

uniform float curse : hint_range(0.0, 1.0) = 0.0;
uniform float darken : hint_range(0.0, 1.0) = 0.80;
uniform float desaturate : hint_range(0.0, 1.0) = 0.72;
uniform vec3 rim_color : source_color = vec3(1.0, 0.05, 0.09);
uniform float rim_energy = 0.42;
uniform float rim_power = 3.8;
uniform float rim_far = 2.6; // far away the outline burns brighter: a black wolf in a black forest must be seen in time
uniform vec3 eye_color : source_color = vec3(1.0, 0.05, 0.02);
uniform float eye_energy = 6.0;
uniform float eye_always : hint_range(0.0, 1.0) = 0.0; // Felix: the eyes glow without any curse
uniform vec3 weak_color : source_color = vec3(1.0, 0.03, 0.05);
uniform float weak_glow = 1.0;
uniform float flash : hint_range(0.0, 1.0) = 0.0; // short white flash of a hit
uniform vec3 weak_mask = vec3(0.0); // bosses: which of the three spots in the vertex colours burn now
uniform float petrify : hint_range(0.0, 1.0) = 0.0; // the stone knight at dawn: grey stone without any fire
#ifdef SMOKE
uniform float fade : hint_range(0.0, 1.0) = 0.0; // 0 = whole, 1 = gone
uniform float smoke_height = 0.8; // below this the body is torn into smoke
uniform float smoke_scale = 5.0;
varying vec3 at;

float hash3(vec3 p) {
	p = fract(p * 0.3183 + vec3(0.1, 0.23, 0.37));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	at = VERTEX;
}
#endif

void fragment() {
#ifdef SMOKE
	vec3 q = at * smoke_scale - vec3(0.0, TIME * 1.1, 0.0);
	float n = noise3(q) * 0.65 + noise3(q * 2.3) * 0.35;
	float lost = max(fade * 1.15, (1.0 - smoothstep(0.0, smoke_height, at.y)) * 0.80);
	if (n < lost) {
		discard;
	}
	float torn = smoothstep(0.12, 0.0, n - lost) * step(0.02, lost);
#endif
	vec3 base = texture(albedo_tex, UV).rgb;
	vec4 fx = texture(fx_mask, UV);
	vec4 rm = texture(rm_tex, UV);
	float eye = smoothstep(0.15, 0.7, fx.r) * max(curse, eye_always);
	float lum = dot(base, vec3(0.299, 0.587, 0.114));
	vec3 dead = mix(base, lum * vec3(0.92, 0.84, 1.0), desaturate) * (1.0 - darken);
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	float dark = 1.0 - (1.0 - curse) * (1.0 - curse); // the fur darkens early: at 0.85 a wolf is already black
	ALBEDO = mix(mix(base, dead, dark), vec3(0.02, 0.0, 0.0), eye * curse);
	ROUGHNESS = roughness * rm.g;
	METALLIC = metallic * rm.b;
	SPECULAR = mix(0.35, 0.5, curse);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	rim *= mix(0.15, 1.0, smoothstep(-0.8, 0.1, up)); // no glowing bellies: they would look like weak spots
	rim *= 1.0 + rim_far * smoothstep(5.0, 22.0, -VERTEX.z);
	float pulse = 0.72 + 0.28 * sin(TIME * 3.1);
	vec3 natural = mix(vec3(1.0), base * 1.4, eye_always); // Felix keeps the slit of the pupil
	EMISSION = rim_color * rim * rim_energy * curse
		+ eye_color * eye * eye_energy * natural
		+ weak_color * fx.g * fx.g * weak_glow * (1.0 - min(1.0, weak_mask.x + weak_mask.y + weak_mask.z)) * curse * pulse * 1.6
		+ weak_color * dot(COLOR.rgb * COLOR.rgb, weak_mask) * weak_glow * curse * pulse * 1.3
		+ vec3(1.0, 0.85, 0.8) * flash;
#ifdef SMOKE
	EMISSION += rim_color * torn * (0.12 + 0.30 * fade);
#endif
	if (petrify > 0.0) {
		ALBEDO = mix(ALBEDO, lum * vec3(0.95, 0.97, 1.0) * 0.55 + 0.015, petrify);
		EMISSION *= 1.0 - petrify;
		ROUGHNESS = mix(ROUGHNESS, 0.95, petrify);
		METALLIC *= 1.0 - petrify;
	}
}
