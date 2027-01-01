shader_type spatial;
render_mode cull_back, diffuse_lambert;

uniform sampler2D frost : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D paving : source_color, filter_linear_mipmap, repeat_enable;

varying vec2 ground_xz;
void vertex() {
	ground_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 p = ground_xz;
	vec3 weights = vec3(0.30, 0.59, 0.11);
	float powder = dot(texture(frost, p * 0.33).rgb, weights);
	float slab = dot(texture(paving, p * 0.27).rgb, weights);
	// Windblown banks break up the edges of the exposed frozen causeway.
	float drift = sin(p.y * 0.68 + sin(p.x)) * 0.48 + sin(p.x * 0.45 + p.y * 0.32);
	float road = 1.0 - smoothstep(1.7, 4.2, abs(p.x - 40.0) + drift + powder);
	// Broad banks of blue shadow; the shared flat turf swatch has little luma variation.
	float bank = smoothstep(-1.1, 1.1, drift + (powder - 0.56) * 2.0);
	vec3 snow = mix(vec3(0.46, 0.64, 0.83), vec3(0.96, 0.96, 0.99), bank);
	snow *= 0.94 + 0.06 * sin(p.x * 0.9 - p.y * 0.45);
	vec3 ice = vec3(0.39, 0.63, 0.78) * (0.56 + slab * 1.35);
	vec3 surface = mix(snow, ice, road * 0.86);
	// Compatibility lights in sRGB; keep headroom for the blue fill on snow.
	ALBEDO = OUTPUT_IS_SRGB ? surface * vec3(0.60, 0.50, 0.44) : surface * surface;
	ROUGHNESS = mix(0.84, 0.47, road);
	SPECULAR = 0.31;
}
