shader_type spatial;
render_mode diffuse_burley, specular_disabled;

#include "res://shaders/painterly_noise.gdshaderinc"

global uniform float twilight_amount;
uniform vec4 meadow : source_color = vec4(0.403, 0.549, 0.326, 1.0);
uniform vec4 moss : source_color = vec4(0.271, 0.400, 0.227, 1.0);
uniform vec4 fern : source_color = vec4(0.184, 0.302, 0.212, 1.0);
uniform vec4 sandstone : source_color = vec4(0.788, 0.698, 0.541, 1.0);
uniform vec4 sunlit_soil : source_color = vec4(0.57, 0.46, 0.30, 1.0);
uniform vec2 left_base;
uniform vec2 right_base;

varying vec2 ground_position;

void vertex() {
	ground_position = VERTEX.xz;
}

void fragment() {
	vec2 p = ground_position;
	float patches = paint_fbm(p * 0.43);
	float brush = paint_noise(vec2(p.x + p.y * 0.4, p.y) * vec2(3.2, 7.3));
	vec3 greens = mix(fern.rgb, moss.rgb, smoothstep(0.16, 0.52, patches));
	greens = mix(greens, meadow.rgb, smoothstep(0.35, 0.74, patches));
	greens *= mix(0.88, 1.14, brush);

	// UV carries signed distances from the path and the riverbank.
	float lane_edge = UV.x + (brush - 0.5) * 0.37 + (patches - 0.5) * 0.32;
	float verge = 1.0 - smoothstep(0.08, 1.9, max(lane_edge, 0.0));
	greens = mix(greens, fern.rgb * 0.79, verge * 0.58);
	greens = mix(greens, sunlit_soil.rgb, verge * smoothstep(0.47, 0.72, patches) * 0.31);
	float rut_distance = (abs(p.y + 0.23 * sin(p.x * 0.25)) - 0.77) * 1.65;
	float track = exp(-rut_distance * rut_distance);
	float grit = paint_noise(p * 18.0);
	vec3 dirt = sandstone.rgb * (0.70 + patches * 0.32 + brush * 0.12 + grit * 0.10);
	dirt *= 1.0 - track * (0.09 + patches * 0.12);
	float path = 1.0 - smoothstep(-0.20, 0.37, lane_edge);
	vec3 paint = mix(greens, dirt, path);

	float shore = 1.0 - smoothstep(0.12, 1.07, UV.y + (brush - 0.5) * 0.24);
	vec3 bank = mix(fern.rgb * 0.61, sandstone.rgb * 0.61, patches * 0.66 + brush * 0.17);
	float base_distance = min(length(p - left_base), length(p - right_base));
	float base_contact = 1.0 - smoothstep(1.3, 4.2, base_distance);
	ALBEDO = mix(paint, bank, shore) * (1.0 - base_contact * 0.24);
	ROUGHNESS = 0.95;
	SPECULAR = 0.0;
	vec3 dusk = mix(vec3(0.043, 0.069, 0.135), vec3(0.16, 0.128, 0.18), path);
	EMISSION = mix(ALBEDO * vec3(0.027, 0.048, 0.045), ALBEDO * dusk, twilight_amount);
}
