shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque;

uniform sampler2D nm : hint_normal, repeat_enable, filter_linear_mipmap;
uniform float wave = 0.02;
uniform float opacity = 0.8;
// raio da torre: por dentro a água é calma e faz espuma na parede (0 = só mar)
uniform float tower_r = 0.0;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float amp = wave;
	if (tower_r > 0.0) {
		amp = mix(wave * 0.12, wave, smoothstep(tower_r - 0.2, tower_r + 6.0, length(wpos.xz)));
	}
	VERTEX.y += (sin(wpos.x * 1.7 + TIME * 1.9) + sin(wpos.z * 2.3 + TIME * 1.4)) * amp
			+ sin((wpos.x + wpos.z) * 0.45 + TIME * 1.1) * amp * 1.6;
}

void fragment() {
	vec2 uv = wpos.xz * 0.2;
	vec3 a = texture(nm, uv + vec2(TIME * 0.03, TIME * 0.017)).rgb;
	vec3 b = texture(nm, uv * 1.7 - vec2(TIME * 0.022, TIME * 0.031)).rgb;
	NORMAL_MAP = mix(a, b, 0.5);
	NORMAL_MAP_DEPTH = 1.3;
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = mix(vec3(0.015, 0.06, 0.065), vec3(0.12, 0.22, 0.25), f);
	if (tower_r > 0.0) {
		float r = length(wpos.xz);
		float foam = smoothstep(0.55, 0.0, abs(r - tower_r)) + smoothstep(0.9, 0.0, abs(r - tower_r - 0.6));
		foam *= 0.55 + 0.45 * sin(TIME * 2.1 + atan(wpos.z, wpos.x) * 19.0 + a.r * 9.0);
		ALBEDO = mix(ALBEDO, vec3(0.34, 0.42, 0.46), clamp(foam, 0.0, 1.0) * 0.6);
	}
	ROUGHNESS = 0.07;
	METALLIC = 0.2;
	ALPHA = mix(opacity, 0.96, f);
}
