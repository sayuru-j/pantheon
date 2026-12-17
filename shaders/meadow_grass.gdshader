shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

global uniform float twilight_amount;
uniform vec4 fern : source_color = vec4(0.184, 0.302, 0.212, 1.0);
uniform vec4 meadow : source_color = vec4(0.373, 0.510, 0.275, 1.0);
uniform vec4 sunlit_tips : source_color = vec4(0.545, 0.631, 0.306, 1.0);

varying float tint;

void vertex() {
	tint = INSTANCE_CUSTOM.x;
	vec3 origin = MODEL_MATRIX[3].xyz;
	float wind = sin(TIME * 1.7 + origin.x * 0.37 + origin.z * 0.52);
	float flutter = sin(TIME * 3.1 + INSTANCE_CUSTOM.y * 6.28);
	vec3 sway = vec3(0.09, 0.0, 0.04) * (wind + flutter * 0.24);
	VERTEX += sway * MODEL_NORMAL_MATRIX * UV.y * UV.y;
}

void fragment() {
	vec3 tips = mix(meadow.rgb, sunlit_tips.rgb, tint * 0.73);
	float height = clamp(UV.y, 0.0, 1.0);
	ALBEDO = mix(fern.rgb * mix(0.73, 1.19, tint), tips, pow(height, 0.72));
	EMISSION = ALBEDO * mix(vec3(0.21, 0.23, 0.18), vec3(0.075, 0.12, 0.285), twilight_amount);
	SPECULAR = 0.0;
	ROUGHNESS = 1.0;
}
