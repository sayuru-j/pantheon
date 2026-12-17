shader_type spatial;
render_mode diffuse_burley, specular_disabled;

#include "res://shaders/painterly_noise.gdshaderinc"

global uniform float twilight_amount;
uniform vec4 teal : source_color = vec4(0.231, 0.490, 0.549, 1.0);
uniform vec4 deep_water : source_color = vec4(0.125, 0.302, 0.381, 1.0);
uniform vec4 shallows : source_color = vec4(0.409, 0.674, 0.641, 1.0);
uniform vec4 foam : source_color = vec4(0.709, 0.854, 0.780, 1.0);

void fragment() {
	float along = UV.x;
	float across = UV.y;
	float edge = abs(across);
	float flow = along - TIME * 0.63;
	float drift = paint_noise(vec2(flow * 0.44, across * 4.2));
	vec3 water = mix(deep_water.rgb, teal.rgb, 0.45 + drift * 0.55);
	water = mix(water, shallows.rgb, smoothstep(0.45, 1.0, edge) * 0.57);

	float wave = sin(across * 28.0 + sin(along * 0.66 - TIME * 1.1) * 1.19);
	float strokes = smoothstep(0.59, 0.95, wave) * smoothstep(0.48, 0.84, drift);
	float eddy = abs(edge - 0.83 + 0.057 * sin(along * 1.08 - TIME * 1.43));
	float bank_foam = (1.0 - smoothstep(0.016, 0.057, eddy)) * smoothstep(0.37, 0.64, drift);
	float glints = strokes * 0.16 + bank_foam * 0.43;
	vec3 twilight_water = mix(vec3(0.087, 0.106, 0.174), vec3(0.19, 0.20, 0.27), drift);
	water = mix(water, twilight_water, twilight_amount * 0.68);
	ALBEDO = mix(water, foam.rgb, glints);
	ROUGHNESS = 0.68;
	EMISSION = mix(ALBEDO * 0.18, vec3(0.022, 0.024, 0.048) * (0.75 + drift + glints), twilight_amount);
}
