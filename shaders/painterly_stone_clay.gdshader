shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "res://shaders/painterly_noise.gdshaderinc"

global uniform float twilight_amount;
uniform vec4 slate : source_color = vec4(0.369, 0.424, 0.431, 1.0);
uniform vec4 grass_cap : source_color = vec4(0.325, 0.459, 0.259, 1.0);
uniform float moss_coverage : hint_range(0.0, 1.0) = 1.0;

varying vec3 stone_position;
varying float variation;

void vertex() {
	stone_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	variation = mix(0.77, 1.18, INSTANCE_CUSTOM.x);
}

void fragment() {
	vec2 grain_position = stone_position.xz + stone_position.y * vec2(0.63, 0.86);
	float wash = paint_noise(grain_position * 1.4);
	float fleck = paint_noise(grain_position * 8.1);
	float up = (mat3(INV_VIEW_MATRIX) * NORMAL).y;
	float moss = smoothstep(0.6, 0.89, up + (fleck - 0.5) * 0.19);
	moss *= smoothstep(0.24, 0.82, UV.y) * moss_coverage;
	float band = sin(stone_position.y * 13.0 + stone_position.x * 0.49 + wash * 1.4);
	vec3 temperature = mix(vec3(0.87, 0.99, 1.15), vec3(1.14, 1.025, 0.86), wash);
	vec3 strata = slate.rgb * temperature * (0.89 + 0.13 * fleck + 0.10 * band);
	vec3 stone = mix(strata, grass_cap.rgb * (0.84 + fleck * 0.36), moss);
	ALBEDO = stone * UV.x * variation;
	ROUGHNESS = 0.9;
	SPECULAR = 0.15;
	EMISSION = ALBEDO * mix(vec3(0.043, 0.065, 0.08), vec3(0.145, 0.10, 0.16), twilight_amount);

	// Surface-gradient bump mapping also works on the irregular cliff faces.
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 tangent_x = cross(dy, NORMAL);
	vec3 tangent_y = cross(NORMAL, dx);
	float determinant = dot(dx, tangent_x);
	vec3 bump = dFdx(fleck) * tangent_x + dFdy(fleck) * tangent_y;
	NORMAL = normalize(max(abs(determinant), 0.00001) * NORMAL - sign(determinant) * bump * 0.012);
}
