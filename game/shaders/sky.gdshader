shader_type sky;
uniform sampler2D grime : repeat_enable, filter_linear_mipmap;
void sky(){
	vec3 d = EYEDIR;
	float y = max(d.y, 0.0);
	vec3 col = mix(vec3(0.80, 0.77, 0.66), vec3(0.11, 0.34, 0.56), pow(y, 0.5));
	if (d.y > 0.0) {
		vec2 uv = d.xz / (d.y + 0.14);
		float n = texture(grime, uv * 0.11).r * 0.65 + texture(grime, uv * 0.37).r * 0.35;
		col = mix(col, vec3(0.96, 0.92, 0.82), smoothstep(0.54, 0.78, n) * smoothstep(0.0, 0.12, d.y));
	} else {
		col = vec3(0.80, 0.74, 0.62);
	}
	COLOR = col;
}
