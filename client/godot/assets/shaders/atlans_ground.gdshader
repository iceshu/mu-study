shader_type spatial;
uniform sampler2D sand : source_color, repeat_enable;
uniform sampler2D paving : source_color, repeat_enable;
varying vec2 tile;
void vertex() {
	tile = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}
void fragment() {
	vec3 grit = texture(sand, tile / 6.0).rgb;
	vec3 stone = texture(paving, tile / 5.0).rgb;
	vec2 arms = abs(tile - vec2(32.0, 38.0));
	float path = min(max(arms.x, abs(tile.y - 31.5) - 22.5), max(arms.y, arms.x - 23.0));
	float road = 1.0 - smoothstep(2.6, 3.7, path + grit.r);
	vec2 p = tile * 1.75;
	p += 0.58 * sin(p.yx * 1.45 + TIME * 0.38);
	float wave = sin(p.x + TIME * 0.31) + cos(p.y) + sin(dot(p, vec2(0.7, 0.9)) - TIME * 0.43);
	float caustic = exp(-5.0 * abs(wave));
	float depth = smoothstep(7.0, 60.0, tile.y);
	vec3 bed = vec3(0.10, 0.23, 0.34) * (0.36 + grit.r);
	vec3 ruins = vec3(0.32, 0.37, 0.43) * (0.38 + stone.r);
	ALBEDO = mix(bed, ruins, road) * (1.0 - depth * 0.32);
	EMISSION = vec3(0.05, 0.16, 0.17) * caustic * (1.0 - depth * 0.55);
	SPECULAR = 0.1;
	ROUGHNESS = 0.86;
}
