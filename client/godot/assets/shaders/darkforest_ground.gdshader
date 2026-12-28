// Dark Forest floor: dim deep-green dense-forest litter.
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
	float g = dot(texture(tex_moss, uv).rgb, vec3(0.3, 0.59, 0.11));
	float d = dot(texture(tex_mud, uv * 1.15).rgb, vec3(0.3, 0.59, 0.11));
	float s = dot(texture(tex_stone, uv * 0.85).rgb, vec3(0.3, 0.59, 0.11));
	float patch = noise(p * 0.11) * 0.7 + noise(p * 0.29) * 0.3;
	// Canopy shadow: large slow blotches darken the floor like light under dense trees.
	float canopy = noise(p * 0.05 + vec2(13.0, 7.0));
	// Deep, desaturated forest green (no blue/teal cast), dark leaf-litter and loam.
	vec3 moss = vec3(0.22, 0.39, 0.21) * (0.37 + g * 1.95);
	vec3 litter = vec3(0.34, 0.31, 0.19) * (0.45 + d * 1.55);
	vec3 loam = vec3(0.15, 0.22, 0.14) * (0.54 + d * 1.25);
	vec3 col = mix(moss, litter, smoothstep(0.34, 0.60, patch));
	col = mix(col, loam, smoothstep(0.60, 0.78, patch));
	float seam = (1.0 - smoothstep(0.016, 0.05, abs(patch - 0.47))) * 0.18;
	col = mix(col, vec3(0.20, 0.22, 0.16) * (0.7 + s), seam);
	col *= mix(0.62, 1.0, smoothstep(0.25, 0.70, canopy));
	ALBEDO = col;
	ROUGHNESS = 0.92;
	SPECULAR = 0.18;
}
