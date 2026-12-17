shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;

global uniform float twilight_amount;
uniform bool rainy = false;

varying vec4 particle;
varying float view_depth;

void vertex() {
	particle = INSTANCE_CUSTOM;
	vec4 center = VIEW_MATRIX * MODEL_MATRIX[3];
	view_depth = -center.z;
	float size = mix(0.065, 0.145, particle.x);
	vec2 offset = VERTEX.xy * size;
	if (particle.z > 0.5) {
		offset = VERTEX.xy * vec2(0.045, mix(0.33, 0.86, particle.x));
		offset.x += offset.y * 0.22;
	} else if (rainy) {
		offset *= vec2(3.4, 1.75);
	}
	POSITION = PROJECTION_MATRIX * (center + vec4(offset, 0.0, 0.0));
}

void fragment() {
	vec2 brush = abs(UV - 0.5) * 2.0;
	float near_fade = smoothstep(1.0, 7.0, view_depth);
	float far_fade = 1.0 - smoothstep(44.0, 88.0, view_depth);
	float mood = rainy ? twilight_amount : 1.0 - twilight_amount;
	float opacity;
	if (particle.z > 0.5) {
		opacity = (1.0 - smoothstep(0.12, 1.0, brush.x))
			* (1.0 - smoothstep(0.15, 1.0, brush.y)) * mix(0.30, 0.69, particle.x);
		ALBEDO = vec3(0.52, 0.65, 1.02);
	} else {
		opacity = (1.0 - smoothstep(0.02, 1.0, dot(brush, brush))) * (rainy ? 0.32 : 0.84);
		ALBEDO = rainy ? vec3(0.32, 0.35, 0.81) : vec3(1.9, 1.30, 0.56);
	}
	ALPHA = opacity * particle.w * mood * near_fade * far_fade;
}
