// Elbeland: sunlit moss and golden leaf litter over cool roots.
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
	vec2 uv = p * 0.30;
	vec3 grass = texture(tex_moss, uv).rgb;
	vec3 dirt = texture(tex_mud, uv * 1.15).rgb;
	vec3 stone = texture(tex_stone, uv * 0.85).rgb;
	float g = dot(grass, vec3(0.3, 0.59, 0.11));
	float d = dot(dirt, vec3(0.3, 0.59, 0.11));
	float s = dot(stone, vec3(0.3, 0.59, 0.11));
	float patch = noise(p * 0.11) * 0.7 + noise(p * 0.29) * 0.3;
	vec3 moss = vec3(0.41, 0.57, 0.25) * (0.38 + g * 1.9);
	vec3 shade = vec3(0.21, 0.39, 0.28) * (0.49 + d * 1.45);
	vec3 mist = vec3(0.58, 0.55, 0.29) * (0.46 + d * 1.5);
	vec3 col = mix(moss, shade, smoothstep(0.30, 0.58, patch));
	col = mix(col, mist, smoothstep(0.58, 0.76, patch));
	float seam = (1.0 - smoothstep(0.016, 0.05, abs(patch - 0.46))) * 0.22;
	col = mix(col, vec3(0.35, 0.48, 0.42) * (0.7 + s), seam);
	ALBEDO = OUTPUT_IS_SRGB ? col * vec3(0.53, 0.49, 0.63) : col * col;
	ROUGHNESS = 0.91;
	SPECULAR = 0.18;
}
