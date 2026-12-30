extends Control

const MU := preload("res://scripts/ui/mu_theme.gd")
const Style := preload("res://scripts/ui/hud_panel_style.gd")
const DESIGN := Vector2(720, 346)
const EDGE := Color("97713e")
var panel := Control.new()

func _ready() -> void:
	name = "WeeklyActUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	panel.size = DESIGN
	panel.draw.connect(_draw_panel)
	add_child(panel)
	resized.connect(_fit)
	GameApp.daily_changed.connect(refresh)
	_fit()
	refresh()

func _fit() -> void:
	panel.scale = Vector2.ONE * minf(1.5, minf((size.x - 20) / DESIGN.x, (size.y - 20) / DESIGN.y))
	panel.position = (size - DESIGN * panel.scale) / 2

func _draw_panel() -> void:
	panel.draw_rect(Rect2(Vector2.ZERO, DESIGN), Color("120f0d"))
	panel.draw_rect(Rect2(Vector2.ZERO, DESIGN), EDGE, false, 3)
	panel.draw_rect(Rect2(Vector2.ZERO, DESIGN).grow(-6), Color("5a4024"), false)
	panel.draw_line(Vector2(24, 60), Vector2(696, 60), EDGE)
	var state: Dictionary = GameApp.daily_state.get("weeklyact", {})
	if state.is_empty(): return
	var ratio := clampf(float(state.points) / state.milestones.back().points, 0, 1)
	panel.draw_rect(Rect2(224, 85, 446, 8), Color("48341f"))
	panel.draw_rect(Rect2(224, 85, 446 * ratio, 8), MU.GOLD_DIM)
	for i in range(3):
		var tier: Dictionary = state.milestones[i]
		var active: bool = state.points >= tier.points and not tier.claimed
		var rect := Rect2(24 + 226 * i, 116, 220, 174)
		panel.draw_rect(rect, Color("382514") if active else Color("211c17"))
		panel.draw_rect(rect, MU.TEXT_GOLD if active else EDGE, false)
		# Chalice with a dark rim and a flared foot.
		var c := rect.position + Vector2(110, 16)
		var ink := MU.GOLD_HI if active else MU.GOLD_DIM
		panel.draw_colored_polygon(PackedVector2Array([c + Vector2(-16, 0), c + Vector2(16, 0), c + Vector2(10, 16), c + Vector2(0, 21), c + Vector2(-10, 16)]), ink)
		panel.draw_line(c + Vector2(-12, 4), c + Vector2(12, 4), Color("733020"), 3)
		panel.draw_line(c + Vector2(0, 20), c + Vector2(0, 29), ink, 3)
		panel.draw_line(c + Vector2(-10, 30), c + Vector2(10, 30), ink, 3)

func _label(text: String, rect: Rect2, px: int, ink: Color) -> void:
	var label := Label.new()
	label.position = rect.position
	label.size = rect.size
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text = text
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", ink)
	panel.add_child(label)

func refresh() -> void:
	for child in panel.get_children():
		panel.remove_child(child)
		child.queue_free()
	panel.queue_redraw()
	_label("周 常 宴 席", Rect2(100, 10, 520, 46), 25, MU.GOLD_HI)
	var close := Button.new()
	close.name = "Close"
	close.text = "✕"
	MU.apply_close_button(close)
	close.position = Vector2(659, 11)
	close.size = Vector2(44, 44)
	close.pressed.connect(queue_free)
	panel.add_child(close)
	var state: Dictionary = GameApp.daily_state.get("weeklyact", {})
	if state.is_empty():
		_label("暂无宴席信息", Rect2(0, 145, 720, 44), 18, MU.TEXT_SUB)
		return
	_label("本周活跃   %d / %d" % [state.points, state.milestones.back().points], Rect2(18, 66, 202, 44), 18, MU.TEXT_GOLD)
	for i in range(3):
		var tier: Dictionary = state.milestones[i]
		var x := 24 + 226 * i
		_label("%d 活跃" % tier.points, Rect2(x, 168, 220, 26), 17, MU.TEXT_MAIN)
		_label("金币  ×  %d" % tier.gold, Rect2(x, 194, 220, 30), 19, MU.TEXT_SUB)
		var button := Button.new()
		button.name = "Tier%d" % i
		button.disabled = tier.claimed or state.points < tier.points
		button.text = "已寄送" if tier.claimed else ("未达成" if button.disabled else "领取奖励")
		Style.chip(button, not button.disabled)
		if tier.claimed: button.add_theme_color_override("font_disabled_color", MU.TEXT_OK)
		button.position = Vector2(x + 26, 232)
		button.size = Vector2(168, 46)
		button.pressed.connect(GameApp.claim_daily.bind("weeklyact", int(tier.points)))
		panel.add_child(button)
	_label("领取日常任务累积活跃   ·   奖励寄至邮箱   ·   每周一 00:00（北京）重置", Rect2(10, 296, 700, 36), 15, MU.TEXT_MUTED)
