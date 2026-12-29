extends Label

var notices: Array[String] = []

func _ready() -> void:
	name = "AchievementBanner"
	mouse_filter = MOUSE_FILTER_IGNORE
	z_index = 30
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_theme_font_override("font", MuTheme.body_font())
	add_theme_font_size_override("font_size", 17)
	add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	add_theme_stylebox_override("normal", preload("res://scripts/ui/hud_panel_style.gd").frame())
	set_anchors_and_offsets_preset(PRESET_CENTER_TOP)
	grow_horizontal = GROW_DIRECTION_BOTH
	custom_minimum_size = Vector2(400,64)
	position.y = 56
	hide()
	GameApp.achievements_changed.connect(_changed)

func _changed(data: Dictionary) -> void:
	if not data.get("unlocks") is Array: return
	for row in data.rows:
		if not data.unlocks.has(row.id): continue
		var reward := "转生专属" if row.get("metric") == "rebirth" else "金币 +%d" % int(row.gold)
		if row.gems: reward += "   祝福宝石 ×%d" % int(row.gems)
		if row.title: reward += "   称号「%s」" % row.title
		if row.gems and data.get("pending", 0): reward += " · 待发"
		notices.append("★  成就解锁 · %s  ★\n%s" % [row.name, reward])
	if not visible: _next()

func _next() -> void:
	if notices.is_empty():
		hide()
		return
	text = notices.pop_front()
	show()
	modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 1.0, 0.16)
	tween.tween_interval(2.5)
	tween.tween_property(self, "modulate:a", 0.0, 0.3)
	tween.tween_callback(_next)
