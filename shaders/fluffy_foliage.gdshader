shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;

global uniform float twilight_amount;
uniform sampler2D leaf_brush : filter_linear_mipmap, repeat_disable;
uniform vec4 sunlit : source_color = vec4(0.51, 0.62, 0.33, 1.0);
uniform vec4 underside : source_color = vec4(0.21, 0.36, 0.25, 1.0);
uniform vec4 autumn : source_color = vec4(0.73, 0.54, 0.26, 1.0);
uniform float autumn_amount : hint_range(0.0, 1.0) = 1.0;

varying vec3 cluster_normal;
varying vec3 brush_tint;
varying float seed;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	seed = INSTANCE_CUSTOM.x;
	float phase = TIME * 0.95 + dot(origin.xz, vec2(0.25, 0.19)) + VERTEX.y * 0.6;
	float sway = sin(phase) + 0.32 * sin(phase * 2.1 + INSTANCE_CUSTOM.y * 6.28);
	float crown_weight = smoothstep(0.5, 3.2, VERTEX.y);
	VERTEX.xz += vec2(0.065, 0.039) * sway * crown_weight;
	cluster_normal = MODELVIEW_NORMAL_MATRIX * NORMAL;
	vec3 base_tint = mix(sunlit.rgb, autumn.rgb, smoothstep(0.63, 0.94, seed) * autumn_amount);
	brush_tint = mix(underside.rgb, base_tint, smoothstep(0.56, 2.97, VERTEX.y));
}

void fragment() {
	vec4 leaf = texture(leaf_brush, UV);
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	NORMAL = normalize(cluster_normal);
	vec3 golden = brush_tint * mix(0.76, 1.28, leaf.r) * mix(0.85, 1.16, seed);
	ALBEDO = mix(golden, golden * vec3(0.77, 0.72, 1.19) + vec3(0.022, 0.012, 0.029), twilight_amount);
	BACKLIGHT = mix(vec3(0.45, 0.35, 0.12), vec3(0.24, 0.20, 0.45), twilight_amount);
	BACKLIGHT *= mix(0.28, 0.79, leaf.g);
	EMISSION = ALBEDO * mix(vec3(0.039, 0.055, 0.041), vec3(0.10, 0.14, 0.25), twilight_amount);
	ROUGHNESS = 0.94;
}
