shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

// MU「卓越装备」流光层。
//
// 旧版本这个着色器是直接顶替角色本体的主材质：metallic 0.55 / roughness 0.32，
// 再给每个像素加一层 stream_color（金橙）+ 宽 fresnel 边缘光，结果是整个角色
// 被涂成一片金色，贴图、法线和体积感全部丢失。
//
// 现在它只作为 next_pass 叠加在本体材质之上（加法混合），并且只贡献两样东西：
//   1. 极细的轮廓光（fresnel），把角色从漆黑的地面/背景里勾出来 —— MU 的"气罡"既视感；
//   2. 贴图最亮处（金属高光）上一道缓慢流动的彩光 —— 即"卓越装备"该发亮的地方。
// 身体其它部分一点光都不加，所以贴图颜色始终清晰可读。

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool has_albedo_tex = false;

uniform vec4 trim_color : source_color = vec4(0.95, 0.55, 0.12, 1.0);  // 职业色：剑士金红 / 法师幽蓝 / 射手翠绿
uniform float rim_energy : hint_range(0.0, 2.0) = 0.30;          // 轮廓光强度
uniform float stream_energy : hint_range(0.0, 2.0) = 0.22;        // 亮部流光强度
uniform float rim_power : hint_range(0.5, 12.0) = 5.0;            // 越大轮廓越细
uniform float highlight_threshold : hint_range(0.0, 1.0) = 0.45;  // 多亮才算"卓越装备"
uniform int enhance_level : hint_range(0, 15) = 13;

void fragment() {
	// 1. 极细的轮廓光（角色边缘）
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), rim_power);

	// 2. 贴图亮部（金属高光 / 装饰件）上的流动彩光
	float mask = 0.0;
	if (has_albedo_tex) {
		vec3 base = texture(albedo_tex, UV).rgb;
		float lum = max(base.r, max(base.g, base.b));
		mask = smoothstep(highlight_threshold, highlight_threshold + 0.25, lum);
	} else {
		mask = 0.0;
	}
	float flow = 0.5 + 0.5 * sin((UV.y * 9.0 + UV.x * 3.0 - TIME * 0.45) * 3.14159);
	float band = pow(flow, 4.0);
	float pulse = 0.78 + 0.22 * sin(TIME * 1.6);
	float level = clamp(float(enhance_level) / 13.0, 0.0, 1.0);

	ALBEDO = trim_color.rgb;
	ALPHA = clamp((rim * rim_energy + mask * band * stream_energy) * level * pulse, 0.0, 1.0);
}
