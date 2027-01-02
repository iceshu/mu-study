shader_type spatial;

uniform sampler2D paving : source_color, repeat_enable;
varying vec3 pos;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = pos.xz;
	float stone = texture(paving, p * 0.19).r;
	ROUGHNESS = 0.74;
	if (pos.y < -1.9) {
		vec2 flow = p * 0.08 + 0.08 * sin(p.yx * 0.77 + TIME * 0.3);
		float crust = texture(paving, flow + vec2(0.0, TIME * 0.009)).r;
		float veins = sin(flow.x * 11.0 + 2.0 * sin(flow.y * 7.0 + TIME * 0.18)) + sin(flow.y * 15.0);
		float heat = smoothstep(0.02, 0.52, abs(veins + 3.0 * (crust - 0.38)));
		ALBEDO = vec3(0.11, 0.023, 0.034);
		EMISSION = mix(vec3(1.45, 0.39, 0.028), vec3(0.18, 0.018, 0.009), heat);
	} else if (pos.y < -0.01) {
		ALBEDO = vec3(0.12, 0.095, 0.15) * (0.5 + stone);
		if (pos.y > -0.22) { EMISSION = vec3(0.85, 0.28, 0.025); }
	} else {
		vec2 d = abs(p - vec2(32.0, 40.5));
		float lane = d.y > 21.0 ? d.x : abs(d.x - 18.0);
		if (d.y > 9.0 && d.y < 21.0) { lane = abs(d.y - 15.5); }
		float radius = length(p - vec2(32.0, 9.0));
		if (p.y < 16.5) { lane = abs(radius - 3.6); }
		float trim = 1.0 - smoothstep(0.045, 0.11, abs(lane - 1.9));
		vec3 slate = mix(vec3(0.055, 0.17, 0.24), vec3(0.15, 0.18, 0.21), step(1.9, lane));
		vec2 joint = abs(fract((p + 0.5) / 2.0) - 0.5);
		float grout = smoothstep(0.476, 0.498, max(joint.x, joint.y));
		ALBEDO = mix(slate * (0.45 + stone * 1.45 - 0.26 * grout), vec3(0.85, 0.43, 0.12), trim);
		EMISSION = vec3(0.015, 0.56, 0.66) * trim * step(0.55, fract((p.x + p.y) * 0.5));
	}
}
