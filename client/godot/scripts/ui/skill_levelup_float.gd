# res://scripts/ui/skill_levelup_float.gd
extends Control

## G6: 技能升级飘字（1041）。屏幕中央偏上，金字 "<技能名> Lv<level>"，
## 上升 + 淡出约 1.5 秒；多次升级叠放不互相覆盖；不是 toast。
const MuTheme = preload("res://scripts/ui/mu_theme.gd")

var _active: Array = []

func _ready() -> void:
	name = "SkillLevelUpFloat"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	z_index = 12
	GameApp.skill_level_up.connect(_on_skill_level_up)

func _exit_tree() -> void:
	if GameApp.skill_level_up.is_connected(_on_skill_level_up):
		GameApp.skill_level_up.disconnect(_on_skill_level_up)

func _on_skill_level_up(skill_id: int, level: int) -> void:
	show_levelup(skill_id, level)

## 飘字文本：技能名取服务端技能表（未知 id 回退 "技能 <id>"）。
func levelup_text(skill_id: int, level: int) -> String:
	return "%s Lv%d" % [ServerRules.skill_name(skill_id), level]

func show_levelup(skill_id: int, level: int) -> void:
	var safe := Rect2(Vector2.ZERO, get_viewport_rect().size)
	var hud := get_parent()
	if hud != null and hud.has_method("_safe_rect"):
		safe = hud._safe_rect()
	var label := Label.new()
	label.text = levelup_text(skill_id, level)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", MuTheme.FS_BODY + 2)
	label.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	label.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.03))
	label.add_theme_constant_override("outline_size", 4)
	var w := minf(420.0, safe.size.x * 0.7)
	var y := safe.position.y + 72.0 + float(_active.size()) * 30.0
	label.position = Vector2(safe.position.x + (safe.size.x - w) * 0.5, y)
	label.size = Vector2(w, 28)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	_active.append(label)
	var tw := create_tween()
	tw.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.set_parallel(true)
	tw.tween_property(label, "position:y", y - 36.0, 1.5)
	tw.tween_property(label, "modulate:a", 0.0, 1.5)
	tw.chain().tween_callback(_free_label.bind(label))

func _free_label(label: Label) -> void:
	_active.erase(label)
	if is_instance_valid(label):
		label.queue_free()
