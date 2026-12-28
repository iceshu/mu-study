// Lorencia-style world-XZ texture splatting on a subdivided PlaneMesh.
// Flat height deliberately matches the source TMJ; pools are visual mud/water,
// not invented collision, geometry or a new traversal rule.
shader_type spatial;
render_mode cull_back, diffuse_lambert;
uniform sampler2D tex_moss : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_mud : source_color, filter_linear_mipmap, repeat_enable;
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
	vec2 uv = p * 0.32;
	vec3 grass = texture(tex_moss, uv).rgb;
	vec3 dirt = texture(tex_mud, uv * 1.2).rgb;
	vec3 stone = texture(tex_stone, uv * 0.8).rgb;
	float g = dot(grass, vec3(0.3, 0.59, 0.11));
	float d = dot(dirt, vec3(0.3, 0.59, 0.11));
	float s = dot(stone, vec3(0.3, 0.59, 0.11));
	float patch = noise(p * 0.12) * 0.75 + noise(p * 0.31) * 0.25;
	vec3 moss = vec3(0.32, 0.43, 0.30) * (0.55 + g * 1.25);
	vec3 mud = vec3(0.15, 0.32, 0.36) * (0.55 + d * 1.3);
	vec3 pool = vec3(0.07, 0.30, 0.38) * (0.8 + d * 0.55);
	vec3 col = mix(moss, mud, smoothstep(0.32, 0.62, patch));
	float water = smoothstep(0.62, 0.78, patch);
	col = mix(col, pool, water);
	// Sparse muted-gold mineral/moss seams, no invented paved road or entry.
	float gold = (1.0 - smoothstep(0.018, 0.055, abs(patch - 0.48))) * 0.3;
	col = mix(col, vec3(0.58, 0.49, 0.23) * (0.65 + s), gold);
	ALBEDO = col;
	ROUGHNESS = mix(0.91, 0.36, water);
	SPECULAR = mix(0.18, 0.48, water);
}
