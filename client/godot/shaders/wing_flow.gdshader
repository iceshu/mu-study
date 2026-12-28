shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;
uniform vec3 wing_color : source_color = vec3(0.2, 0.65, 1.0);
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float feather = sin(atan(p.y, abs(p.x)) * 18.0 + TIME * 4.0) * 0.5 + 0.5;
	float mask = (1.0 - smoothstep(0.15, 1.0, length(p))) * smoothstep(0.0, 0.3, UV.x);
	float flow = sin(UV.x * 10.0 - TIME * 3.5) * 0.5 + 0.5;
	ALBEDO = wing_color * (1.2 + flow * 1.5 + feather * 0.8);
	ALPHA = clamp(mask * (0.45 + 0.35 * feather), 0.0, 0.85);
}
