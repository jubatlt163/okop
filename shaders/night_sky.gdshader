shader_type sky;
// Ночное небо со звёздами и луной (без TIME — не нужно перерисовывать каждый кадр)
uniform vec3 horizon_color : source_color = vec3(0.05, 0.035, 0.03);
uniform vec3 zenith_color : source_color = vec3(0.004, 0.007, 0.018);
uniform vec3 moon_dir = vec3(-0.45, 0.55, -0.7);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = clamp(d.y, 0.0, 1.0);
	vec3 col = mix(horizon_color, zenith_color, pow(h, 0.45));
	vec2 uv = vec2(atan(d.x, d.z) * 0.15915 + 0.5, acos(clamp(d.y, -1.0, 1.0)) * 0.3183) * vec2(900.0, 450.0);
	vec2 id = floor(uv);
	vec2 f = fract(uv) - 0.5;
	float r = hash21(id);
	float star = step(0.992, r) * smoothstep(0.35, 0.0, length(f));
	col += vec3(0.8, 0.85, 1.0) * star * (0.5 + r) * smoothstep(0.0, 0.2, d.y);
	float m = dot(d, normalize(moon_dir));
	col += vec3(0.75, 0.8, 0.9) * smoothstep(0.9985, 0.9992, m) * 0.9;
	col += vec3(0.1, 0.12, 0.18) * smoothstep(0.985, 0.9992, m) * 0.25;
	COLOR = col;
}
