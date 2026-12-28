// Crywolf floor: ruined-fortress flagstones with cracks and soot.
shader_type spatial;
render_mode cull_back, diffuse_lambert;
uniform sampler2D tex_rubble : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_dirt : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_stone : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 world_pos;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}
void vertex() { world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = world_pos.xz;
	float flag = dot(texture(tex_rubble, p * 0.25).rgb, vec3(0.3, 0.59, 0.11));
	float d = dot(texture(tex_dirt, p * 0.34).rgb, vec3(0.3, 0.59, 0.11));
	float s = dot(texture(tex_stone, p * 0.42).rgb, vec3(0.3, 0.59, 0.11));
	float patch = noise(p * 0.12) * 0.7 + noise(p * 0.31) * 0.3;
	// Broken 2m slab grid: dark mortar lines, faded where slabs have crumbled away.
	vec2 cell = abs(fract(p * 0.5) - 0.5);
	float mortar = (1.0 - smoothstep(0.43, 0.49, max(cell.x, cell.y))) ;
	float intact = smoothstep(0.30, 0.55, noise(p * 0.09 + vec2(5.0, 11.0)));
	vec3 slab = vec3(0.21, 0.20, 0.19) * (0.55 + flag * 0.9);
	vec3 rubble = vec3(0.15, 0.13, 0.11) * (0.6 + s * 1.0);
	vec3 ash = vec3(0.09, 0.08, 0.08) * (0.7 + d * 0.6);
	vec3 col = mix(rubble, slab, intact);
	col = mix(col, slab * 0.45, (1.0 - mortar) * intact);
	col = mix(col, ash, smoothstep(0.62, 0.80, patch));
	// Faint rust/blood-dark stains typical of the wolf fortress.
	float stain = smoothstep(0.72, 0.88, noise(p * 0.07 + vec2(31.0, 3.0)));
	col = mix(col, vec3(0.18, 0.08, 0.06) * (0.7 + d * 0.5), stain * 0.55);
	ALBEDO = col * vec3(1.62, 1.96, 2.25);
	ROUGHNESS = 0.85;
	SPECULAR = 0.23;
}
