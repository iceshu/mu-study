shader_type spatial;
render_mode diffuse_lambert, cull_back;

#include "res://assets/shaders/weathered_stone.gdshaderinc"
uniform vec3 arena_tint = vec3(0.0);

uniform sampler2D tex_grass : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_dirt : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_stone : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_tiles : source_color, filter_linear_mipmap, repeat_enable;
// Lossless tile IDs from mapgen's ground layer; nearest sampling, no colour conversion.
uniform sampler2D layout : filter_nearest, repeat_disable;
uniform vec2 map_size;
uniform vec2 town_center;
uniform bool forest = false;
varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Match existing visual height_at; no collision or movement changes.
	float dist = length(world_pos.xz - town_center);
	float town = clamp(1.0 - (dist - 10.0) / 14.0, 0.0, 1.0);
	float h = sin(world_pos.x * 0.11) * cos(world_pos.z * 0.09) * 0.65
		+ sin(world_pos.x * 0.05 + world_pos.z * 0.07) * 0.35
		+ cos(world_pos.x * 0.19 - world_pos.z * 0.13) * 0.18;
	VERTEX.y += h * (1.0 - town);
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = world_pos.xz * 0.25;
	vec3 grass = texture(tex_grass, uv).rgb;
	vec3 dirt = texture(tex_dirt, uv * 1.2).rgb;
	vec3 stone = texture(tex_stone, uv * 1.6).rgb;
	vec3 tiles = texture(tex_tiles, uv * 1.15).rgb;
	vec2 tile = floor(world_pos.xz);
	bool outside = any(lessThan(tile, vec2(0.0))) || any(greaterThanEqual(tile, map_size));
	int id = int(round(texture(layout, (tile + 0.5) / map_size).r * 255.0));
	// Outside skirt continues forest/rock, never repeats a village or arena.
	if (outside) { id = forest ? 11 : 15; }
	vec3 col = stone * vec3(0.42, 0.44, 0.47);
	if (id == 11) { col = grass * vec3(0.65, 0.88, 0.60); }
	if (id == 12) { col = mix(grass, dirt, 0.28) * vec3(0.70, 0.86, 0.58); }
	if (id == 4) { col = mix(stone, grass, 0.25) * vec3(0.28, 0.50, 0.58); }
	if (id == 9) { col = mix(tiles, stone, 0.28) * vec3(0.48, 0.49, 0.52); }
	if (id == 13) { col = tiles * vec3(0.58, 0.52, 0.49); }
	if (id == 14) { col = mix(tiles, stone, 0.35) * vec3(0.48, 0.44, 0.48); }
	if (id == 5) { col = tiles * vec3(0.60, 0.53, 0.44); }
	if (id == 16) { col = mix(dirt, stone, 0.3) * vec3(1.1, 0.28, 0.07); }
	ALBEDO = col;
	if (arena_tint.r > 0.0) {
		vec3 luma = vec3(0.3, 0.59, 0.11);
		float wear = stone_wear(world_pos.xz, dot(tiles, luma), dot(dirt, luma), dot(stone, luma));
		// Preserve the bridge, perimeter and lava channels without hard tile seams.
		float level = id == 15 ? 0.72 : (id == 5 ? 1.22 : 1.0);
		ALBEDO = arena_tint * wear * level;
		if (id == 16) { ALBEDO = mix(ALBEDO, col, 0.45); }
	}
	if (forest) {
		// Keep the canopy green without doubling the grass texture's saturation.
		float value = dot(col, vec3(0.3, 0.59, 0.11));
		if (id == 11 || id == 12) {
			// Broad patches across tile boundaries, independent of the repeating grass.
			vec2 p = world_pos.xz;
			float patch = 0.5 + 0.25 * (sin(dot(p, vec2(0.51, 0.32))) + cos(dot(p, vec2(-0.23, 0.81))));
			vec3 tint = mix(vec3(0.51, 0.50, 0.85), vec3(0.74, 0.69, 0.94), patch);
			ALBEDO = mix(col, vec3(value), 0.48) * tint;
		} else {
			ALBEDO = mix(col, vec3(value), 0.22) * vec3(0.86, 0.77, 0.92);
		}
	}
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
}
