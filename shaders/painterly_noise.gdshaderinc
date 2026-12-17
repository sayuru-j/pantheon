float paint_hash(vec2 cell) {
	vec3 p = fract(vec3(cell.xyx) * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float paint_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	vec2 weight = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(paint_hash(cell), paint_hash(cell + vec2(1.0, 0.0)), weight.x),
		mix(paint_hash(cell + vec2(0.0, 1.0)), paint_hash(cell + vec2(1.0)), weight.x),
		weight.y
	);
}

float paint_fbm(vec2 p) {
	mat2 turn = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	float broad = paint_noise(p);
	p = turn * p * 2.07 + 13.4;
	float medium = paint_noise(p);
	return broad * 0.57 + medium * 0.29 + paint_noise(turn * p * 2.07 + 8.2) * 0.14;
}
