extends Node3D

# Presentation only. The server snapshots both centres and resolves the hit.
const DISC := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled;
uniform float elapsed;
uniform vec3 tint : source_color;
void fragment() {
 vec2 p = UV * 2.0 - 1.0;
 float r = length(p);
 if (r > 1.0) discard;
 float a = atan(p.y,p.x);
 float marks = step(0.91,cos(24.0*a))*step(0.84,r);
 float rim = step(0.96,r) + marks;
 float pulse = 1.0-smoothstep(0.0,0.024,abs(r-elapsed));
 ALBEDO = mix(tint,vec3(1.0,0.84,0.48),pulse);
 ALPHA = min(0.95,0.17 + 0.16*r + rim + pulse*0.6);
}
"""
var shader := Shader.new()
var active := {}

func _ready() -> void:
	name = "BossWarnings"
	shader.code = DISC
	GameApp.boss_cast.connect(_cast)
	GameApp.entity_die.connect(func(id, _killer): _remove(id))
	GameApp.aoi_despawn.connect(func(ids):
		for id in ids:
			_remove(int(id)))

func _remove(id: int) -> void:
	if active.has(id):
		active[id].queue_free()
		active.erase(id)

func _cast(p: Dictionary) -> void:
	var id := int(p.entityId)
	_remove(id)
	if not p.get("zones"):
		return
	var group := Node3D.new()
	add_child(group)
	active[id] = group
	var rage := int(p.phase) == 3
	var color := Color("ff1545") if rage else Color("ff630b")
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.render_priority = 90
	mat.set_shader_parameter("tint", color)
	for z in p.zones:
		var disc := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE * float(z.radius) * 2.0 * GameConfig.TILE
		disc.mesh = plane
		disc.material_override = mat
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		disc.position = Vector3(z.x, get_parent().height_at(z.x,z.y) + 0.08, z.y)
		group.add_child(disc)
	if p.transition:
		var layer := CanvasLayer.new()
		layer.layer = 4
		group.add_child(layer)
		var title := Label.new()
		title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title.text = ("Ⅲ  狂暴  ·  双重爆裂" if rage else "Ⅱ  召唤侍从  ·  震荡爆裂") + "   |   离开光圈"
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.add_theme_color_override("font_color", Color("ffe4ae"))
		title.add_theme_font_size_override("font_size", 17)
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color("210f18ee")
		bg.border_color = color
		bg.set_border_width_all(1)
		bg.set_corner_radius_all(5)
		bg.set_content_margin_all(6)
		title.add_theme_stylebox_override("normal", bg)
		layer.add_child(title)
		title.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		title.position.y = 64
	var tween := group.create_tween()
	tween.tween_method(func(f: float): mat.set_shader_parameter("elapsed", f), 0.0, 1.0, float(p.windupMs)/1000.0)
	tween.tween_callback(_remove.bind(id))
