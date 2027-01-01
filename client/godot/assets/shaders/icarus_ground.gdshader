shader_type spatial;

uniform sampler2D paving : source_color, repeat_enable;
varying vec3 pos;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = pos.xz;
	vec2 d = abs(mod(p, 24.0) - 12.0);
	if (p.y > 73.5) { d = abs(p - vec2(36.0, 80.0)); }
	float tile = texture(paving, p * 0.18).r;
	float axis = min(d.x, d.y);
	float ring = abs(length(d) - 4.4);
	vec3 marble = mix(vec3(0.09, 0.21, 0.36), vec3(0.42, 0.54, 0.68), smoothstep(1.94, 2.05, axis));
	float line = min(abs(axis - 2.18), ring);
	marble = mix(vec3(0.9, 0.46, 0.09), marble, smoothstep(0.06, 0.12, line));
	ALBEDO = marble * (0.65 + tile * 0.55);
	if (pos.y < -0.01) {
		ALBEDO = pos.y > -0.32 ? vec3(0.95, 0.61, 0.18) : vec3(0.18, 0.29, 0.5);
	}
	ROUGHNESS = 0.82;
}
