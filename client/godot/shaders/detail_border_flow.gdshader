shader_type canvas_item;

// Bright gold comet orbiting the detail popup border.
// Designed so two still frames ~0.5s apart show an obviously different hotspot.

uniform float border_uv : hint_range(0.01, 0.25) = 0.085;
uniform float glow_uv : hint_range(0.0, 0.35) = 0.04;
uniform float speed : hint_range(0.05, 3.0) = 1.35;
uniform float band_width : hint_range(0.02, 0.45) = 0.11;
uniform vec4 gold_color : source_color = vec4(1.0, 0.94, 0.55, 1.0);
uniform vec4 purple_color : source_color = vec4(0.72, 0.38, 1.0, 0.55);
uniform float intensity : hint_range(0.0, 5.0) = 2.0;
uniform float purple_mix : hint_range(0.0, 1.0) = 0.08;

void fragment() {
	vec2 uv = UV;
	float u = uv.x;
	float v = uv.y;
	float d_edge = min(min(u, 1.0 - u), min(v, 1.0 - v));

	float bu = border_uv + glow_uv;
	float edge_l = 1.0 - smoothstep(0.0, bu, u);
	float edge_r = 1.0 - smoothstep(0.0, bu, 1.0 - u);
	float edge_t = 1.0 - smoothstep(0.0, bu, v);
	float edge_b = 1.0 - smoothstep(0.0, bu, 1.0 - v);
	float edge = max(max(edge_l, edge_r), max(edge_t, edge_b));

	float ring = 1.0 - smoothstep(0.0, border_uv, d_edge);
	float outer_glow = exp(-pow(d_edge / max(glow_uv, 0.001), 1.6));
	// Keep glow on the gold frame — do not bloom into body text.
	float mask = max(ring, outer_glow * 0.18) * edge;

	float peri;
	if (edge_t >= edge_r && edge_t >= edge_b && edge_t >= edge_l) {
		peri = u * 0.25;
	} else if (edge_r >= edge_b && edge_r >= edge_l) {
		peri = 0.25 + v * 0.25;
	} else if (edge_b >= edge_l) {
		peri = 0.50 + (1.0 - u) * 0.25;
	} else {
		peri = 0.75 + (1.0 - v) * 0.25;
	}

	float t = TIME * speed;
	// Signed distance along the loop to the comet head (shortest arc).
	float head = fract(t);
	float delta = fract(peri - head + 0.5) - 0.5; // -0.5 .. 0.5
	float ad = abs(delta);

	// Bright head, elongated trailing wake behind the head (negative delta).
	float head_core = exp(-pow(ad / max(band_width * 0.22, 0.012), 1.35));
	float wake = 0.0;
	if (delta < 0.0) {
		wake = exp(-pow((-delta) / max(band_width * 1.8, 0.05), 1.05));
	}
	float secondary = exp(-pow(abs(fract(peri - head - 0.5) - 0.5) / (band_width * 1.1), 1.6)) * 0.35;

	float flow = head_core * 1.6 + wake * 1.15 + secondary;

	// Very weak base so the ring isn't empty, but hotspot still dominates stills.
	float base = 0.12 * ring;

	float pp = fract(peri - t * 0.8 - 0.5);
	float pband = exp(-pow(min(pp, 1.0 - pp) / (band_width * 1.4), 2.0));

	vec3 col = gold_color.rgb * (flow + base) * gold_color.a;
	col += gold_color.rgb * head_core * 0.35;
	col += gold_color.rgb * wake * 0.30;
	col += purple_color.rgb * pband * purple_mix * purple_color.a;

	float alpha = mask * (flow * 1.2 + base * 0.5 + pband * purple_mix * 0.25) * intensity;
	alpha = clamp(alpha, 0.0, 1.0);
	COLOR = vec4(col, alpha);
}
