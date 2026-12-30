extends Control

const MU := preload("res://scripts/ui/mu_theme.gd")
const Style := preload("res://scripts/ui/hud_panel_style.gd")
const DESIGN := Vector2(740, 346)
const EDGE := Color("97713e")
var panel := Control.new()

func _ready() -> void:
	name = "MonthSigninUI"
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
	var frame := Rect2(Vector2.ZERO, DESIGN)
	panel.draw_rect(frame, Color("120f0d"))
	panel.draw_rect(frame, EDGE, false, 3)
	panel.draw_rect(frame.grow(-6), Color("5a4024"), false)
	panel.draw_line(Vector2(24, 60), Vector2(716, 60), EDGE)
	var state: Dictionary = GameApp.daily_state.get("monthsignin", {})
	if state.is_empty(): return
	var ratio := minf(1.0, float(state.days) / state.milestones.back().days)
	panel.draw_rect(Rect2(208, 85, 498, 8), Color("48341f"))
	panel.draw_rect(Rect2(208, 85, 498 * ratio, 8), MU.GOLD_DIM)
	for i in state.milestones.size():
		var tier: Dictionary = state.milestones[i]
		var active: bool = state.days >= tier.days and not tier.claimed
		var rect := Rect2(24 + 175 * i, 116, 167, 174)
		var ink := MU.GOLD_HI if active else EDGE
		panel.draw_rect(rect, Color("382514") if active else Color("211c17"))
		panel.draw_rect(rect, ink, false)
		var c := rect.position + Vector2(58, 18)
		panel.draw_rect(Rect2(c, Vector2(51, 45)), ink, false, 2)
		panel.draw_rect(Rect2(c, Vector2(51, 10)), ink)
		for x in [10, 41]:
			panel.draw_line(c + Vector2(x, -5), c + Vector2(x, 5), MU.GOLD_HI, 3)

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
	_label("月 度 签 到", Rect2(100, 10, 540, 46), 25, MU.GOLD_HI)
	var close := Button.new()
	close.name = "Close"
	close.text = "✕"
	MU.apply_close_button(close)
	close.position = Vector2(679, 11)
	close.size = Vector2(44, 44)
	close.pressed.connect(queue_free)
	panel.add_child(close)
	var state: Dictionary = GameApp.daily_state.get("monthsignin", {})
	if state.is_empty():
		_label("暂无签到信息", Rect2(0, 145, 740, 44), 18, MU.TEXT_SUB)
		return
	_label(state.month, Rect2(24, 12, 114, 44), 18, MU.TEXT_SUB)
	_label("本月累计签到 %d 天" % state.days, Rect2(16, 66, 182, 44), 18, MU.TEXT_GOLD)
	for i in state.milestones.size():
		var tier: Dictionary = state.milestones[i]
		var x: int = 24 + 175 * i
		_label("%d" % tier.days, Rect2(x, 144, 167, 34), 21, MU.TEXT_MAIN)
		_label("金币  ×  %d" % tier.gold, Rect2(x, 188, 167, 32), 18, MU.TEXT_GOLD)
		var button := Button.new()
		button.name = "Tier%d" % i
		button.disabled = tier.claimed or state.days < tier.days
		button.text = "已领取" if tier.claimed else ("还差 %d 天" % (tier.days - state.days) if button.disabled else "领取奖励")
		Style.chip(button, not button.disabled)
		if tier.claimed: button.add_theme_color_override("font_disabled_color", MU.TEXT_OK)
		button.position = Vector2(x + 14, 230)
		button.size = Vector2(139, 46)
		button.pressed.connect(GameApp.claim_daily.bind("monthsignin", int(tier.days)))
		panel.add_child(button)
	_label("七日签到同步累计   ·   断签不清零   ·   每月 1 日 00:00（北京）重置", Rect2(10, 296, 720, 36), 15, MU.TEXT_MUTED)
