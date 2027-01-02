shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform vec4 tint : source_color;
uniform bool floor_seal = false;

void vertex() {
	if (!floor_seal) {
		// Face the camera around Y only: the foot stays planted even at steep pitch.
		vec3 right = INV_VIEW_MATRIX[0].xyz;
		vec3 up = vec3(0.0, 1.0, 0.0);
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right, 0.0), vec4(up, 0.0),
			vec4(cross(right, up), 0.0), MODEL_MATRIX[3]);
	}
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float pulse = 0.94 + 0.06 * sin(TIME * 3.2);
	float light;
	float white = 0.0;
	if (floor_seal) {
		float r = length(p);
		float ring = 1.0 - smoothstep(0.012, 0.09, abs(r - 0.67));
		light = 0.58 * ring + 0.48 * (1.0 - smoothstep(0.0, 1.0, r));
	} else {
		float h = 1.0 - UV.y;
		float x = abs(p.x);
		float core = 1.0 - smoothstep(0.015, 0.115, x);
		float veil = 1.0 - smoothstep(0.0, 0.85 - 0.5 * h, x);
		float gem = 1.0 - smoothstep(0.82, 1.0, x * 3.0 + abs(h - 0.16) * 10.0);
		// Preserve a readable core up to the tier height; let the halo fade sooner.
		light = 0.72 * core * (1.0 - smoothstep(0.62, 1.0, h));
		light += 0.52 * veil * veil * (1.0 - smoothstep(0.08, 1.0, h));
		light += gem * 0.65;
		white = 0.24 * core + 0.34 * gem;
	}
	ALBEDO = mix(tint.rgb, vec3(1.0), white);
	ALPHA = min(light * pulse * tint.a, 0.92);
}
