shader_type spatial;
render_mode unshaded;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
varying vec3 v_wp;
varying float v_fog;
void vertex(){
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_fog = clamp((distance(CAMERA_POSITION_WORLD, v_wp) - 60.0) / 500.0, 0.0, 0.8);
}
void fragment(){
	float a = texture(grime, v_wp.xz * 0.011).r;
	float b = texture(grime, v_wp.xz * 0.09).r;
	float c = texture(grime, v_wp.xz * 0.8).r;
	// barro seco rachado do lago salgado
	float crack = 1.0 - smoothstep(0.012, 0.03, abs(texture(grime, v_wp.xz * 0.05).r - 0.5));
	vec3 col = mix(vec3(0.60, 0.44, 0.28), vec3(0.78, 0.63, 0.43), a);
	col *= 0.86 + b * 0.2 + c * 0.12;
	col *= 1.0 - crack * 0.16;
	ALBEDO = mix(col, vec3(0.80, 0.74, 0.62), v_fog);
}
