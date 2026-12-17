shader_type particles;
render_mode disable_force, disable_velocity;

uniform bool rainy = false;

float particle_random(uint value) {
	value = (value ^ (value >> 16u)) * 0x7feb352du;
	value = (value ^ (value >> 15u)) * 0x846ca68bu;
	return float((value ^ (value >> 16u)) & 65535u) / 65535.0;
}

void start() {
	uint seed = NUMBER * 31u + RANDOM_SEED;
	vec3 random = vec3(particle_random(seed + 3u), particle_random(seed + 5u), particle_random(seed + 11u));
	float shape = particle_random(seed + 17u);
	bool streak = rainy && INDEX % 7u != 0u;
	float height = streak ? mix(7.0, 13.5, random.y) : mix(0.65, 4.1, random.y);
	TRANSFORM = mat4(1.0);
	TRANSFORM[3].xyz = vec3(mix(-35.0, 35.0, random.x), height, mix(-38.0, 15.0, random.z));
	VELOCITY = streak ? vec3(-1.65, -mix(7.6, 10.5, shape), 0.35)
		: vec3(mix(-0.28, 0.28, shape), rainy ? 0.19 : 0.085, mix(-0.14, 0.18, random.z));
	CUSTOM = vec4(shape, 0.0, streak ? 1.0 : 0.0, 1.0);
}

void process() {
	CUSTOM.y += DELTA / LIFETIME;
	vec3 position = TRANSFORM[3].xyz + VELOCITY * DELTA;
	if (CUSTOM.z < 0.5) {
		float phase = CUSTOM.x * TAU + CUSTOM.y * 7.0;
		position += vec3(sin(phase), cos(phase * 0.7) * 0.24, cos(phase)) * DELTA * 0.18;
	}
	TRANSFORM[3].xyz = position;
	CUSTOM.w = smoothstep(0.0, 0.16, CUSTOM.y) * (1.0 - smoothstep(0.63, 1.0, CUSTOM.y));
	if (CUSTOM.z > 0.5) {
		CUSTOM.w *= smoothstep(0.13, 0.93, position.y);
	}
}
