// Ash-darkened basalt with broken ember fissures.
shader_type spatial;
render_mode diffuse_lambert, cull_back;
#include "res://assets/shaders/weathered_stone.gdshaderinc"
uniform sampler2D tex_stone : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_dirt : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_cobble : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 world_pos;
void vertex() { world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = world_pos.xz;
	vec3 luma = vec3(0.3, 0.59, 0.11);
	float st = dot(texture(tex_stone, p * 0.22).rgb, luma);
	float d = dot(texture(tex_dirt, p * 0.32).rgb, luma);
	float c = dot(texture(tex_cobble, p * 0.48).rgb, luma);
	float wear = stone_wear(p, st, d, c);
	float ash = smoothstep(0.25, 0.78, stone_noise(p * 0.13) + (wear - 1.0) * 0.6);
	vec3 rock = mix(vec3(0.15, 0.29, 0.27), vec3(0.169, 0.31, 0.32), ash);
	float crack = abs(stone_noise(p * 0.83 + c * 0.18) - 0.5);
	float heat = smoothstep(0.68, 0.90, stone_noise(p * 0.41 + 17.0));
	float ember = heat * (1.0 - smoothstep(0.005, 0.028, crack));
	ALBEDO = rock * wear;
	EMISSION = vec3(0.82, 0.23, 0.035) * ember;
	ROUGHNESS = 0.86;
	SPECULAR = 0.22;
}
