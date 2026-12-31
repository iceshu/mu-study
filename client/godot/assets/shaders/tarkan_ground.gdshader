shader_type spatial;
uniform sampler2D sand : source_color, repeat_enable;
uniform sampler2D paving : source_color, repeat_enable;
varying vec2 tile;
void vertex() {
	tile = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}
void fragment() {
	float grit = texture(sand, tile / 5.0).r;
	float drift = texture(sand, tile / 17.0).r;
	float ripples = sin(tile.x * 7.0 + tile.y * 3.0 + sin(tile.y) + drift * 9.0);
	vec3 dune = vec3(0.315, 0.30, 0.205) * (0.32 + grit * 0.72 + drift * 0.36 + ripples * 0.032);
	vec2 d = abs(tile - vec2(39.5, 32.5));
	float road = min(max(d.y, abs(tile.x - 36.0) - 26.5), max(d.x, d.y - 17.0));
	float exposed = 1.0 - smoothstep(2.4, 4.1, road + drift * 3.0 + grit);
	vec3 slab = texture(paving, tile / 5.0).rgb * vec3(0.38, 0.395, 0.35);
	ALBEDO = mix(dune, slab, exposed * 0.85);
	ROUGHNESS = 0.96;
	SPECULAR = 0.08;
}
