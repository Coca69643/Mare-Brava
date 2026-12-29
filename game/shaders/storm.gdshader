// Céu de tempestade visto pelas janelas (hash estável em GPU de celular).
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform float flash = 0.0;

float h(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

void fragment() {
	vec3 sky = mix(vec3(0.09, 0.15, 0.22), vec3(0.015, 0.03, 0.06), 1.0 - UV.y);
	float col = floor(UV.x * 34.0);
	float r = fract(UV.y * 2.0 - TIME * (2.0 + h(col)) + h(col + 7.0));
	sky += vec3(0.13, 0.17, 0.23) * smoothstep(0.82, 1.0, r) * step(0.45, h(col + 3.0));
	sky += vec3(0.55, 0.62, 0.8) * flash;
	ALBEDO = sky;
}
