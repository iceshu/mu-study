// Blue slate with a luminous radial inlay around the landing.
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
	float st = dot(texture(tex_stone, p * 0.25).rgb, luma);
	float d = dot(texture(tex_dirt, p * 0.30).rgb, luma);
	float c = dot(texture(tex_cobble, p * 0.42).rgb, luma);
	float wear = stone_wear(p, st, d, c);
	float patina = smoothstep(0.35, 0.85, stone_noise(p * 0.14) + (wear - 1.0) * 0.4);
	vec3 col = mix(vec3(0.345, 0.19, 0.202), vec3(0.305, 0.21, 0.21), patina);
	vec2 q = p - vec2(40.0, 12.0);
	float r = length(q);
	float spoke = abs(sin(atan(q.y, q.x) * 6.0));
	float band = 1.0 - smoothstep(0.25, 0.31, abs(r - 3.65));
	float rings = 1.0 - smoothstep(0.025, 0.07, abs(abs(r - 3.65) - 0.19));
	float trace = max(rings * smoothstep(0.23, 0.30, spoke), band * (1.0 - smoothstep(0.08, 0.17, spoke)));
	ALBEDO = col * wear * (1.0 - band * 0.46);
	EMISSION = vec3(0.12, 0.72, 0.68) * trace;
	ROUGHNESS = 0.73;
	SPECULAR = 0.24;
}
