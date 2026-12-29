// Céu de tempestade da abertura: nuvens por ruído de valor, sem seno (estável em celular).
shader_type spatial;
render_mode unshaded, cull_front, fog_disabled;

uniform float flash = 0.0;
varying vec3 dir;

float h(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1.0, 0.0)), f.x), mix(h(i + vec2(0.0, 1.0)), h(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	dir = VERTEX;
}

void fragment() {
	vec3 d = normalize(dir);
	vec2 p = d.xz / (abs(d.y) + 0.22) * 2.2 + vec2(TIME * 0.035, 0.0);
	float c = noise(p) * 0.55 + noise(p * 2.3) * 0.3 + noise(p * 5.1) * 0.15;
	vec3 base = mix(vec3(0.11, 0.17, 0.25), vec3(0.012, 0.022, 0.045), smoothstep(0.0, 0.5, d.y));
	base += vec3(0.075, 0.095, 0.13) * smoothstep(0.45, 0.8, c);
	base += vec3(0.3, 0.36, 0.5) * flash * smoothstep(0.35, 0.8, c);
	ALBEDO = base;
}
