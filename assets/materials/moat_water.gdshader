shader_type spatial;
// Dark moat (Mobile and Compatibility): near-black water with slow ripples that mirrors the moon and the lit
// windows of the castle. The mirror is faked: the reflected ray is tested against the moon direction and against
// the facade plane (z = facade_z), where a hashed grid stands for the windows. No screen or depth texture needed.
// Vertex colour R = depth (0 at the banks, 1 in the middle), painted by blender/scripts/terrain.py.
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform vec4 shallow : source_color = vec4(0.09, 0.14, 0.15, 0.80);
uniform vec4 deep : source_color = vec4(0.012, 0.024, 0.055, 0.98);
uniform vec4 sky : source_color = vec4(0.13, 0.17, 0.38, 1.0);
uniform vec4 wall : source_color = vec4(0.05, 0.05, 0.075, 1.0);
uniform vec4 moon_color : source_color = vec4(0.70, 0.80, 1.0, 1.0);
uniform vec4 castle_glow : source_color = vec4(1.0, 0.50, 0.15, 1.0);
uniform vec3 moon_dir = vec3(-0.25, 0.42, -0.87);   // direction TO the moon, world space (behind the castle)
uniform float moon_strength = 1.6;                  // 0 at dawn
uniform float glow_strength = 2.2;                  // lit windows
uniform float facade_z = -3.0;
uniform float ripple = 0.055;
uniform float speed = 0.7;

varying vec3 wpos;
varying float vdepth;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

// slope of one travelling sine wave
vec2 wave(vec2 p, vec2 dir, float len, float t) {
	float k = 6.2832 / len;
	return dir * cos(dot(p, dir) * k + t * sqrt(k) * 1.6);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vdepth = COLOR.r;
	VERTEX.y += 0.02 * sin(TIME * 0.9 + wpos.x * 0.6 + wpos.z * 0.5);
}

void fragment() {
	float t = TIME * speed;
	vec2 p = wpos.xz;
	p += 0.35 * vec2(sin(p.y * 0.61 + t * 0.3), sin(p.x * 0.53 - t * 0.25));      // bend the wave fronts
	float dist = length(CAMERA_POSITION_WORLD - wpos);
	float fine = 1.0 / (1.0 + dist * 0.05);
	vec2 g = wave(p, vec2(0.80, 0.60), 3.7, t) * 0.8 + wave(p, vec2(-0.45, 0.89), 2.3, t) * 0.8
		+ (wave(p, vec2(0.97, -0.24), 1.15, t) + wave(p, vec2(0.10, 0.99), 0.83, t)) * 0.7 * fine
		+ (wave(p, vec2(-0.75, -0.66), 0.47, t) + wave(p, vec2(0.55, -0.83), 0.31, t)) * 0.5 * fine * fine;
	vec3 n = normalize(vec3(-g.x * ripple, 1.0, -g.y * ripple));
	vec3 v = normalize(CAMERA_POSITION_WORLD - wpos);
	vec3 r = reflect(-v, n);
	r.y = abs(r.y) + 1e-3;
	float fres = 0.05 + 0.95 * pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 4.0);

	// the windows are mirrored in calmer water: full ripples broke them into hard orange specks
	vec3 rc = reflect(-v, normalize(vec3(-g.x * ripple * 0.30, 1.0, -g.y * ripple * 0.75)));
	rc.y = abs(rc.y) + 1e-3;
	vec3 refl = mix(sky.rgb * 1.3, sky.rgb * 0.55, smoothstep(0.0, 0.6, r.y));
	// the facade: about 90 m wide, 10 m wall, towers behind
	float behind = step(rc.z, -0.02) * step(facade_z, wpos.z);
	vec3 hit = wpos + rc * ((facade_z - wpos.z) / min(rc.z, -0.02));
	float castle = behind * smoothstep(46.0, 40.0, abs(hit.x)) * smoothstep(34.0, 14.0, hit.y);
	refl = mix(refl, wall.rgb, castle * 0.85);
	vec2 cell = vec2(hit.x / 3.4, hit.y / 4.6);
	vec2 c = abs(fract(cell) - 0.5);
	float win = step(0.62, hash(floor(cell) + 7.0)) * smoothstep(0.30, 0.06, c.x) * smoothstep(0.48, 0.12, c.y);
	win *= castle * smoothstep(3.0, 6.0, hit.y) * smoothstep(60.0, 20.0, wpos.z - facade_z);
	float gate = behind * smoothstep(3.4, 1.8, abs(hit.x)) * smoothstep(7.5, 4.0, hit.y);
	float moon = smoothstep(0.985, 0.996, dot(normalize(r), normalize(moon_dir))) * (1.0 - castle);

	float depth = clamp(vdepth, 0.0, 1.0);
	ALBEDO = mix(shallow.rgb, deep.rgb, smoothstep(0.0, 0.6, depth));
	EMISSION = (refl + castle_glow.rgb * (win + gate * 0.7) * glow_strength + moon_color.rgb * moon * moon_strength) * fres;
	ALPHA = clamp(mix(mix(shallow.a, deep.a, smoothstep(0.0, 0.5, depth)), 1.0, fres) * (0.55 + 0.45 * smoothstep(0.0, 0.10, depth)), 0.0, 1.0);
	ROUGHNESS = 0.15;
	SPECULAR = 0.4;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
