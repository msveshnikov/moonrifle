shader_type canvas_item;
// What the eye sees at the telescope: the round picture, softly bent and coloured at its edge, sharp or not, in a tube of brass.

uniform sampler2D view : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D brass : filter_linear_mipmap, repeat_enable, source_color;
uniform float aspect = 1.777;
uniform float radius = 0.90;         // of half the height
uniform float blur = 0.0;            // 0 sharp .. 1
uniform float open = 0.0;            // the eye comes to the lens: 0 .. 1
uniform float turn = 0.0;            // the ring with the scale turns with the tube, radians
uniform float flash = 0.0;

vec3 look(vec2 uv, float b, float fringe) {
	vec2 off = (uv - 0.5) * fringe;
	vec3 c = vec3(0.0);
	float sum = 0.0;
	for (int i = 0; i < 13; i++) {
		float k = float(i);
		vec2 o = vec2(cos(k * 2.4), sin(k * 2.4)) * sqrt(k / 13.0) * b;
		c += vec3(textureLod(view, uv + o + off, 0.0).r, textureLod(view, uv + o, 0.0).g, textureLod(view, uv + o - off, 0.0).b);
		sum += 1.0;
	}
	return c / sum;
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(aspect, 1.0) * 2.0;
	float r = length(p) / radius;
	float a = atan(p.y, p.x);
	vec3 c = vec3(0.0);
	if (r < 1.0) {
		vec2 q = p / radius;
		q *= 1.0 - 0.07 * (1.0 - r * r);               // the middle bulges a little
		c = look(q * 0.5 + 0.5, blur * 0.045, 0.004 + 0.010 * r * r);
		c *= mix(1.0, 0.10, smoothstep(0.72, 1.0, r));
		c += vec3(0.10, 0.14, 0.24) * pow(max(0.0, 1.0 - length(q - vec2(-0.55, -0.60)) * 1.9), 2.0) * 0.5;      // a glint on the glass
		c += vec3(0.75, 0.90, 1.0) * flash * (1.0 - 0.6 * r);
		float iris = mix(0.0, 1.35, open);
		c *= smoothstep(iris, iris - 0.30, r);
		float hair = max(step(abs(p.x), fwidth(p.x) * 0.75), step(abs(p.y), fwidth(p.y) * 0.75)) * smoothstep(0.80, 0.84, r);       // four short lines at the rim
		c = mix(c, vec3(0.85, 0.70, 0.42), hair * 0.55 * open);
	}
	float px = fwidth(r);
	float rim = smoothstep(1.0 - px, 1.0, r) * smoothstep(1.115, 1.115 - px, r);
	float t = (r - 1.0) / 0.115;                       // 0 inside .. 1 outside
	vec3 m = texture(brass, vec2(a * 2.0, t * 0.35)).rgb;
	float round_ = sin(clamp(t, 0.0, 1.0) * PI);
	float light = 0.22 + 0.55 * round_ * (0.55 - 0.45 * sin(a + 0.6)) + 0.5 * pow(max(0.0, cos(a + 2.2)), 18.0) * round_;
	float b = fract((a + turn) / TAU * 72.0);
	float b5 = fract((a + turn) / TAU * 12.0);
	float tick = smoothstep(0.06, 0.03, abs(b - 0.5)) * step(0.30, t) * step(t, 0.55) + smoothstep(0.018, 0.010, abs(b5 - 0.5)) * step(0.30, t) * step(t, 0.80);
	vec3 ring = m * light * vec3(1.15, 0.95, 0.62);
	ring *= 1.0 - 0.85 * clamp(tick, 0.0, 1.0);
	ring *= smoothstep(0.0, 0.10, t) * smoothstep(1.0, 0.93, t);
	c = mix(c, ring, rim);
	if (r >= 1.115) {                                  // the inside of the hood
		c = vec3(0.020, 0.015, 0.022) * smoothstep(2.4, 1.1, r) * (0.75 + 0.25 * sin(r * 60.0));
	}
	COLOR = vec4(c, 1.0);
}
