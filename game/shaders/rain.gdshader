// Chuva lá fora: riscos num cilindro em volta da torre (bem mais leve que partículas).
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled;

uniform float flash = 0.0;

float h(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

void fragment() {
	float col = floor(UV.x * 260.0);
	float r = fract(UV.y * 16.0 - TIME * (2.6 + h(col) * 1.4) + h(col + 7.0));
	float thin = step(0.35, fract(UV.x * 260.0)) * step(fract(UV.x * 260.0), 0.5);
	ALBEDO = vec3(0.45, 0.56, 0.75) + vec3(0.6) * flash;
	ALPHA = smoothstep(0.78, 1.0, r) * step(0.55, h(col + 3.0)) * thin * (0.22 + flash * 0.3);
}
