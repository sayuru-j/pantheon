shader_type sky;

#include "res://shaders/painterly_noise.gdshaderinc"

global uniform float twilight_amount;

float cloud_lobe(vec2 p, vec2 center, vec2 radius, float seed) {
	vec2 q = (p - center) / radius;
	float angle = atan(q.y + 0.00001, q.x);
	float facets = cos(floor(0.5 + angle * 1.75) / 1.75 - angle);
	float contour = length(q) * mix(0.79, 1.0, facets);
	contour += (paint_noise(p * 26.0 + seed) - 0.5) * 0.085;
	return 1.0 - smoothstep(0.94, 1.01, contour);
}

float cloud_bank(vec2 p) {
	float bank = cloud_lobe(p, vec2(-0.48, 0.083), vec2(0.40, 0.092), 3.0);
	bank = max(bank, cloud_lobe(p, vec2(-0.70, 0.124), vec2(0.27, 0.083), 1.0));
	bank = max(bank, cloud_lobe(p, vec2(-0.49, 0.162), vec2(0.225, 0.113), 2.0));
	bank = max(bank, cloud_lobe(p, vec2(-0.33, 0.218), vec2(0.168, 0.123), 4.0));
	bank = max(bank, cloud_lobe(p, vec2(-0.21, 0.124), vec2(0.21, 0.092), 6.0));
	return max(bank, cloud_lobe(p, vec2(-0.97, 0.080), vec2(0.19, 0.047), 7.0));
}

vec3 paint_clouds(vec3 sky_color, vec2 p, float dusk) {
	float back = cloud_lobe(p, vec2(1.02, 0.058), vec2(0.35, 0.039), 12.0);
	back = max(back, cloud_lobe(p, vec2(1.23, 0.103), vec2(0.21, 0.079), 13.0));
	back = max(back, cloud_lobe(p, vec2(1.39, 0.178), vec2(0.18, 0.102), 14.0));
	back = max(back, cloud_lobe(p, vec2(0.11, 0.038), vec2(0.42, 0.026), 18.0));
	sky_color = mix(sky_color, mix(vec3(0.52, 0.70, 0.94), vec3(0.090, 0.093, 0.201), dusk), back * 0.82);

	vec2 cloud_position = p + vec2(0.08, 0.084);
	float silhouette = cloud_bank(cloud_position);
	float inner = cloud_bank(cloud_position + vec2(0.038, 0.030));
	float edge_light = clamp(silhouette - inner, 0.0, 1.0) * smoothstep(0.086, 0.25, p.y);
	float wash = smoothstep(0.08, 0.23, cloud_position.y
		+ (paint_noise(p * vec2(12.0, 21.0)) - 0.5) * 0.085);
	vec3 day_cloud = mix(vec3(0.44, 0.66, 0.88), vec3(0.98, 0.96, 1.02), wash);
	vec3 night_cloud = mix(vec3(0.060, 0.076, 0.160), vec3(0.18, 0.19, 0.34), wash);
	vec3 clouds = mix(day_cloud, night_cloud, dusk) + edge_light * mix(0.18, 0.045, dusk);
	return mix(sky_color, clouds, silhouette * mix(0.95, 0.82, dusk));
}

vec3 light_shafts(vec2 p) {
	float sweep = p.x - p.y * 1.14;
	float main_shaft = 1.0 - smoothstep(0.022, 0.135, abs(sweep - 0.71));
	float secondary = 1.0 - smoothstep(0.011, 0.089, abs(sweep - 0.93));
	float fringe = 1.0 - smoothstep(0.009, 0.062, abs(sweep - 0.48));
	vec3 spectrum = mix(vec3(0.25, 0.90, 0.77), vec3(0.98, 0.38, 0.78), smoothstep(0.67, 0.76, sweep));
	return (spectrum * main_shaft * 0.51 + vec3(0.47, 0.77, 1.04) * secondary * 0.34
		+ vec3(0.95, 0.62, 0.81) * fringe * 0.20) * smoothstep(-0.008, 0.16, p.y);
}

void sky() {
	float elevation = smoothstep(-0.04, 0.34, EYEDIR.y);
	vec3 day = mix(vec3(0.115, 0.41, 0.77), vec3(0.026, 0.23, 0.62), elevation);
	vec3 night = mix(vec3(0.129, 0.132, 0.278), vec3(0.024, 0.037, 0.13), elevation);
	COLOR = mix(day, night, twilight_amount);

	if (!AT_CUBEMAP_PASS && EYEDIR.z < -0.05) {
		// A world-facing sky layer stays fixed as the camera pans or zooms.
		vec2 p = EYEDIR.xy / max(-EYEDIR.z, 0.35);
		COLOR = paint_clouds(COLOR, p, twilight_amount);
		COLOR += light_shafts(p) * (1.0 - twilight_amount);
	}
}
