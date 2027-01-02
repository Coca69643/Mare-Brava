shader_type spatial;
render_mode unshaded, cull_back;
// Luz calculada por vértice (sem sombra em tempo real): barato até em celular de entrada.
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
uniform vec4 tint = vec4(0.0);   // a = quanto substitui a cor do vértice
uniform float grain = 0.2;
uniform float gain = 1.0;
const vec3 SUN = vec3(0.47, 0.70, 0.54);
varying vec3 v_light;
varying vec3 v_wp;
varying float v_fog;
void vertex(){
	vec3 n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 amb = mix(vec3(0.46, 0.36, 0.30), vec3(0.54, 0.62, 0.76), n.y * 0.5 + 0.5);
	v_light = amb + vec3(0.72, 0.62, 0.46) * max(dot(n, SUN), 0.0);
	v_fog = clamp((distance(CAMERA_POSITION_WORLD, v_wp) - 50.0) / 480.0, 0.0, 0.75);
}
void fragment(){
	vec3 c = mix(COLOR.rgb, tint.rgb, tint.a);
	float g = texture(grime, v_wp.xz * 0.13 + vec2(v_wp.y * 0.17)).r;
	float f = texture(grime, v_wp.xz * 1.1 + vec2(v_wp.y * 0.9, v_wp.y * 0.7)).r;
	c *= 1.0 + (g - 0.5) * grain * 1.6 + (f - 0.5) * grain;
	ALBEDO = mix(c * v_light * gain, vec3(0.80, 0.74, 0.62), v_fog);
}
