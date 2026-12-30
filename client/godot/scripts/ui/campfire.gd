extends Control

signal closed
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")
var panel := Control.new()
var status := Label.new()
var rate := Label.new()
var total := Label.new()
var hint := Label.new()
var fraction := 0.0

func _ready() -> void:
	name = "Campfire"
	z_index = 30
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = Theme.new()
	MU.apply_widget_theme(theme)
	var shade := ColorRect.new()
	shade.color = MU.PANEL_SHADE
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	panel.name = "FirePanel"
	add_child(panel)
	panel.set_anchors_preset(PRESET_CENTER)
	panel.size = Vector2(444, 300)
	panel.position = (size - panel.size) / 2
	panel.draw.connect(_draw_panel)
	var title := Label.new()
	title.text = "组队篝火"
	_line(title, 9, 21, MU.TEXT_GOLD)
	var close := Button.new()
	close.name = "Close"
	close.text = "✕"
	close.position = Vector2(390, 8)
	PanelSkin.chip(close)
	close.pressed.connect(func() -> void:
		closed.emit()
		queue_free())
	panel.add_child(close)
	_line(status, 134, 19, MU.TEXT_GOLD)
	_line(rate, 167, 16, MU.TEXT_MAIN)
	_line(total, 214, 16, MU.TEXT_GOLD)
	_line(hint, 252, 14, MU.TEXT_MUTED)
	GameApp.party_changed.connect(_refresh)
	_refresh()

func _line(label: Label, y: int, font_size: int, tint: Color) -> void:
	label.position = Vector2(8, y)
	label.size = Vector2(428, 40)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	panel.add_child(label)

func _refresh() -> void:
	var s: Dictionary = GameApp.campfire
	var cap := int(s.get("cap", 0))
	var earned := int(s.get("earned", 0))
	var nearby := int(s.get("nearby", 0))
	fraction = clampf(float(earned) / maxi(cap, 1), 0, 1)
	panel.queue_redraw()
	if GameApp.party_members.is_empty() or cap <= 0:
		status.text = "等待队友" if GameApp.party_members.is_empty() else "等待篝火信息"
		rate.text = "组队后，与队友靠近并停下休息"
		total.text = "今日经验   —"
		hint.text = "同图至少两人 · 自动获得经验"
		return
	status.text = "今日已满" if earned >= cap else ("围炉休息中  ·  %d 人" % (nearby + 1) if nearby else "等待队友一同休息")
	rate.text = "同图 %d 格内静止   ·   每 %d 秒 +%d 经验" % [s.range, s.seconds, s.exp]
	total.text = "今日经验    %d / %d" % [earned, cap]
	hint.text = "移动、战斗或阵亡会中断休息   ·   每日零点重置"

func _draw_panel() -> void:
	PanelSkin.draw_window(panel, Rect2(Vector2.ZERO, panel.size))
	var center := Vector2(222, 103)
	for i in 12:
		panel.draw_circle(center, 42 - i * 2, Color(1, 0.46, 0.05, 0.025))
	for sign_x in [-1, 1]:
		panel.draw_line(center + Vector2(-21, 20 + sign_x * 5), center + Vector2(21, 20 - sign_x * 5), Color("ca8741"), 5, true)
		panel.draw_line(center + Vector2(sign_x * 44, 0), center + Vector2(sign_x * 122, 0), Color("78552b"))
	panel.draw_colored_polygon(PackedVector2Array([Vector2(206,112),Vector2(203,91),Vector2(214,98),Vector2(224,69),Vector2(232,94),Vector2(241,87),Vector2(238,110),Vector2(222,119)]), Color("f58329"))
	panel.draw_colored_polygon(PackedVector2Array([Vector2(213,110),Vector2(223,89),Vector2(231,110),Vector2(222,118)]), Color("ffe48b"))
	panel.draw_rect(Rect2(54, 209, 336, 6), Color("50391f"))
	panel.draw_rect(Rect2(54, 209, 336 * fraction, 6), MU.TEXT_GOLD)
