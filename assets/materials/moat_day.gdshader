shader_type spatial;
// The moat in the morning (Mobile and Compatibility). The night shader (moat_water.gdshader) mirrors one flat sky colour, which is right for a black
// mirror and turned into pink clay by day. Here the water has a colour of its own, green-blue and clear at the banks, and mirrors a sky with a
// gradient, the line of the trees, the castle and a broken path of light under the sun. The ground fog of the level would bury it: it has its own.
// Vertex colour R = depth (0 at the banks, 1 in the middle), painted by blender/scripts/terrain.py.
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform vec4 shallow : source_color = vec4(0.36, 0.60, 0.54, 1.0);
uniform vec4 deep : source_color = vec4(0.08, 0.36, 0.44, 1.0);
uniform vec4 sky_top : source_color = vec4(0.34, 0.56, 0.88, 1.0);
uniform vec4 sky_mid : source_color = vec4(0.62, 0.70, 0.92, 1.0);
uniform vec4 sky_low : source_color = vec4(0.94, 0.80, 0.80, 1.0);
uniform vec4 trees : source_color = vec4(0.13, 0.27, 0.30, 1.0);
uniform vec4 wall : source_color = vec4(0.42, 0.44, 0.46, 1.0);
uniform vec4 sun_color : source_color = vec4(1.0, 0.86, 0.62, 1.0);
uniform vec4 haze : source_color = vec4(0.72, 0.74, 0.84, 1.0);
uniform vec3 moon_dir = vec3(0.55, 0.16, 0.82);     // direction TO the sun, the name is shared with the night
uniform float facade_z = -3.0;
uniform float speed = 0.7;

varying vec3 wpos;
varying float vdepth;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float vn(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// slope of one travelling sine wave
vec2 wave(vec2 p, vec2 dir, float len, float t) {
	float k = 6.2832 / len;
	return dir * cos(dot(p, dir) * k + t * sqrt(k) * 1.6);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vdepth = COLOR.r;
	VERTEX.y += 0.015 * sin(TIME * 0.9 + wpos.x * 0.6 + wpos.z * 0.5);
}

void fragment() {
	float t = TIME * speed;
	vec2 p = wpos.xz + 0.35 * vec2(sin(wpos.z * 0.61 + t * 0.3), sin(wpos.x * 0.53 - t * 0.25));      // bend the wave fronts
	float dist = length(CAMERA_POSITION_WORLD - wpos);
	float fine = 1.0 / (1.0 + dist * 0.07);                                    // small waves fade out before they get smaller than a pixel
	vec2 g = wave(p, vec2(0.80, 0.60), 2.6, t) * 0.35 + wave(p, vec2(-0.45, 0.89), 1.7, t) * 0.40
		+ (wave(p, vec2(0.97, -0.24), 0.93, t) + wave(p, vec2(0.10, 0.99), 0.61, t)) * 0.65 * fine
		+ (wave(p, vec2(-0.75, -0.66), 0.37, t) + wave(p, vec2(0.55, -0.83), 0.23, t)) * 0.75 * fine * fine;
	float calm = smoothstep(0.25, 0.75, vn(wpos.xz * 0.16 + vec2(t * 0.05, 0.0)));                    // smooth and ruffled patches
	g *= mix(0.25, 1.0, calm);
	vec3 n = normalize(vec3(-g.x * 0.075, 1.0, -g.y * 0.075));
	vec3 v = normalize(CAMERA_POSITION_WORLD - wpos);
	vec3 r = reflect(-v, n);
	r.y = abs(r.y) + 1e-3;

	vec3 refl = mix(mix(sky_low.rgb, sky_mid.rgb, smoothstep(0.02, 0.28, r.y)), sky_top.rgb, smoothstep(0.22, 0.75, r.y));
	float az = atan(r.x, r.z) * 9.0;
	float top = 0.12 + 0.13 * vn(vec2(az * 0.6, 1.0)) + 0.08 * vn(vec2(az * 2.3, 5.0)) + 0.04 * vn(vec2(az * 7.0, 9.0));      // the line of the tree tops
	refl = mix(refl, trees.rgb, smoothstep(top + 0.03, top - 0.03, r.y) * 0.72);
	// the castle: about 90 m wide, 10 m of wall and towers behind it, windows as darker spots
	float behind = step(r.z, -0.02) * step(facade_z, wpos.z);
	vec3 hit = wpos + r * ((facade_z - wpos.z) / min(r.z, -0.02));
	float tower = 6.0 + 6.0 * step(0.55, vn(vec2(floor(hit.x / 5.5) * 3.7, 2.0)));
	float castle = behind * smoothstep(46.0, 43.0, abs(hit.x)) * smoothstep(tower + 0.7, tower - 0.7, hit.y);
	refl = mix(refl, wall.rgb * (0.85 + 0.3 * vn(hit.xy * vec2(0.5, 0.8))), castle * 0.62);
	vec2 c = abs(fract(vec2(hit.x / 3.4, hit.y / 4.6)) - 0.5);
	refl *= 1.0 - 0.45 * castle * smoothstep(0.24, 0.12, c.x) * smoothstep(0.40, 0.22, c.y) * smoothstep(3.0, 5.0, hit.y);

	// a broken path of light under the sun, and sparks in it
	vec3 m = normalize(moon_dir);
	float side = dot(normalize(r.xz), normalize(m.xz));
	float lane = smoothstep(0.93, 0.998, side) * smoothstep(0.62, 0.05, r.y) * (1.0 - castle);
	float glint = smoothstep(0.35, 1.1, g.x * 0.7 + g.y * 0.9);
	float sun = lane * (0.16 + 0.95 * glint);

	float fres = 0.10 + 0.66 * pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 3.2);
	float depth = clamp(vdepth, 0.0, 1.0);
	vec3 body = mix(shallow.rgb, deep.rgb, smoothstep(0.05, 0.55, depth));
	float lap = smoothstep(0.17, 0.08, depth + 0.025 * sin(p.x * 2.3 + p.y * 1.9 + t * 1.3) + 0.03 * vn(p * 2.5));      // the pale edge, where it laps at the bank
	ALBEDO = body * 0.75 * (1.0 - fres);
	EMISSION = body * 0.24 + refl * fres * 0.92 + sun_color.rgb * sun * 0.85 + haze.rgb * lap * 0.22;
	ALPHA = mix(0.55, 0.985, smoothstep(0.04, 0.42, depth)) * smoothstep(0.0, 0.06, depth);
	ALPHA = max(ALPHA, fres * smoothstep(0.0, 0.06, depth));
	ROUGHNESS = 0.2;
	SPECULAR = 0.3;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	FOG = vec4(haze.rgb, 0.35 * (1.0 - exp(-dist * 0.010)));
}
