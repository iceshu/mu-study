extends Control

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")
const Affix = preload("res://scripts/ui/weekly_affix.gd")
var banner := false
var panel: Control
var primary: Button
var secondary: Button
var state: Dictionary = {}

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 13 if banner else 22
	mouse_filter = MOUSE_FILTER_IGNORE if banner else MOUSE_FILTER_STOP
	if not banner:
		var shade := ColorRect.new()
		shade.color = MU.PANEL_SHADE
		shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		add_child(shade)
		shade.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed:
				queue_free())
	panel = Control.new()
	add_child(panel)
	panel.size = Vector2(352, 54) if banner else Vector2(510, 350)
	panel.draw.connect(_paint)
	if not banner:
		var close := _button(Vector2(452, 6), 44, false, false)
		close.text = "✕"
		MU.apply_close_button(close)
		close.pressed.connect(queue_free)
		var trial := _button(Vector2(167, 7), 132, true, false)
		trial.name = "TrialEntry"
		trial.text = "无尽试炼"
		trial.pressed.connect(func() -> void:
			var ui := preload("res://scripts/ui/trial_ui.gd").new()
			ui.name = "TrialUI"
			get_parent().add_child(ui)
			queue_free())
		var secret := _button(Vector2(313, 7), 125, true, false)
		secret.name = "SecretEntry"
		secret.text = "秘境钥匙"
		secret.pressed.connect(func() -> void:
			get_parent().add_child(preload("res://scripts/ui/secret_ui.gd").new())
			queue_free())
		GameApp.tower_action("info")
	primary = _button(Vector2(200, 5) if banner else Vector2(262, 282), 80 if banner else 222, true, false)
	secondary = _button(Vector2(286, 5) if banner else Vector2(26, 282), 58 if banner else 222, false, banner)
	primary.pressed.connect(func() -> void: GameApp.tower_action("next" if _inside() else "enter"))
	secondary.pressed.connect(func() -> void: GameApp.tower_action("leave" if _inside() else "sweep"))
	resized.connect(_fit)
	_fit()
	GameApp.tower_changed.connect(_update)
	_update(GameApp.tower_state)

func _fit() -> void:
	panel.position = ((size - panel.size) * 0.5).round()
	if banner:
		panel.position.y = 8

func _button(pos: Vector2, width: float, active: bool, danger: bool) -> Button:
	var b := Button.new()
	panel.add_child(b)
	PanelSkin.chip(b, active, danger)
	b.add_theme_font_override("font", MU.body_font())
	b.add_theme_font_size_override("font_size", 16 if banner else 18)
	b.position = pos
	b.size = Vector2(width, 44)
	return b

func _inside() -> bool:
	return int(state.get("floor", 0)) > 0

func _update(data: Dictionary) -> void:
	state = data
	visible = not banner or _inside()
	if _inside():
		var done := int(state.remaining) == 0
		primary.disabled = not done or int(state.floor) == 100
		primary.text = ("已登顶" if int(state.floor) == 100 else "下一层") if done else "战斗中"
		secondary.text = "退出"
		secondary.disabled = false
	else:
		var fee := int(data.get("fee", 0))
		primary.text = "免费挑战" if fee == 0 else "挑战 · %d 金币" % fee
		primary.disabled = int(data.get("sweepPercent", 0)) == 0
		secondary.text = "今日已扫荡" if data.get("swept", false) else "扫荡至 %d 层" % int(data.get("best", 0))
		secondary.disabled = data.get("swept", false) or int(data.get("best", 0)) == 0
	panel.queue_redraw()

func _text(x: int, y: int, s: String, px: int, ink: Color, title := false) -> void:
	panel.draw_string(MU.title_font() if title else MU.body_font(), Vector2(x,y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink)

func _paint() -> void:
	var rect := Rect2(Vector2.ZERO, panel.size)
	var current := int(state.get("floor", 0))
	var best := int(state.get("best", 0))
	if banner:
		panel.draw_style_box(PanelSkin.frame(), rect)
		var left := int(state.get("remaining", 0))
		var progress := ("首领" if current % 5 == 0 else "剩余 %d" % left) if left else "通关"
		_text(14, 23, "万魔塔 %d 层 · %s" % [current, progress], 16, MU.GOLD_HI, true)
		_text(14, 44, Affix.caption(state, true), 14, MU.TEXT_MAIN)
		return
	PanelSkin.draw_window(panel, rect)
	MU.draw_gold_corners(panel, rect.grow(-4), 20)
	_text(26, 39, "万魔塔", 26, MU.GOLD_HI, true)
	# Tiered crest and ten notches, one per milestone.
	var mid := Vector2(79, 121)
	panel.draw_circle(mid, 50, Color("321c17"))
	panel.draw_arc(mid, 50, 0, TAU, 64, MU.GOLD_DIM, 1.5, true)
	panel.draw_line(mid - Vector2(0, 41), mid + Vector2(0, 32), MU.GOLD_HI, 2)
	for i in 4:
		var w := 14 + i * 5
		var p := mid + Vector2(0, -34 + 16 * i)
		panel.draw_rect(Rect2(p + Vector2(-w/2, 9), Vector2(w, 10)), MU.GOLD_DIM)
		panel.draw_colored_polygon(PackedVector2Array([p, p + Vector2(w, 10), p + Vector2(-w, 10)]), MU.GOLD_HI)
		panel.draw_rect(Rect2(p + Vector2(-2, 11), Vector2(4, 6)), Color("24150c"))
	_text(155, 94, "最高纪录", 16, MU.TEXT_SUB)
	_text(155, 133, "%d 层" % best, 31, MU.GOLD_HI, true)
	_text(308, 97, "当前层数    %s" % (str(current) if current else "未入塔"), 17, MU.TEXT_MAIN)
	_text(308, 131, "免费次数    %d 次" % int(state.get("free", 0)), 17, MU.TEXT_MAIN)
	for i in 10:
		panel.draw_rect(Rect2(156 + 33*i, 153, 29, 6), MU.GOLD if best >= 10*(i+1) else Color("51402a"))
	Affix.draw_strip(panel, state, 240)
	_text(26, 199, "每 5 层迎战首领，每 10 层有首通奖励及宝石机会。", 16, MU.TEXT_MAIN)
	_text(26, 226, "死亡或退出即结束。每日扫荡一次，获 %d%% 金币与经验。" % int(state.get("sweepPercent", 0)), 16, MU.TEXT_SUB)
