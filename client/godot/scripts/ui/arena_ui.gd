extends Control

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")
var banner := false
var panel: Control
var state: Dictionary = {}
var buttons: Array[Button] = []
var portraits: Array[Texture2D] = []
var targets := [0, 0, 0]
var leave: Button

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE if banner else MOUSE_FILTER_STOP
	z_index = 13 if banner else 22
	if not banner:
		var shade := ColorRect.new()
		shade.color = MU.PANEL_SHADE
		add_child(shade)
		shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	panel = Control.new()
	add_child(panel)
	panel.size = Vector2(352, 54) if banner else Vector2(720, 354)
	panel.draw.connect(_paint)
	if banner:
		leave = _button("认输", 266, 5, 74, false)
		leave.pressed.connect(func() -> void: GameApp.arena_action("leave"))
	else:
		var close := _button("✕", 662, 7, 44, false)
		MU.apply_close_button(close)
		close.pressed.connect(queue_free)
		_button("换一批", 552, 7, 96, false).pressed.connect(func() -> void: GameApp.arena_action("refresh"))
		for i in 3:
			var b := _button("挑战", 41 + 230*i, 250, 178, true)
			b.pressed.connect(_challenge.bind(i))
			buttons.append(b)
	resized.connect(_fit)
	_fit()
	GameApp.arena_changed.connect(_update)
	_update(GameApp.arena_state)
	if not banner:
		GameApp.arena_action("info")

func _challenge(i: int) -> void:
	GameApp.arena_action("challenge", targets[i])

func _button(text: String, x: int, y: int, width: int, active: bool) -> Button:
	var b := Button.new()
	panel.add_child(b)
	PanelSkin.chip(b, active)
	b.add_theme_font_override("font", MU.body_font())
	b.add_theme_font_size_override("font_size", 18)
	b.text = text
	b.position = Vector2(x, y)
	b.size = Vector2(width, 44)
	return b

func _fit() -> void:
	panel.position = ((size - panel.size) * 0.5).round()
	if banner:
		panel.position.y = 8

func _update(data: Dictionary) -> void:
	state = data
	var active := bool(data.get("active", false))
	if banner:
		visible = active
		leave.visible = str(data.get("result", "")).is_empty()
	elif active:
		queue_free()
	else:
		var choices: Array = data.get("choices", [])
		var fee := int(data.get("fee", 0))
		portraits.clear()
		for i in 3:
			var card: Dictionary = choices[i] if i < choices.size() else {}
			targets[i] = int(card.get("id", 0))
			buttons[i].visible = targets[i] > 0
			buttons[i].text = "免费挑战" if fee == 0 else "挑战 · %d 金币" % fee
			var path := ClassVisuals.portrait(int(card.get("class", 1)))
			portraits.append(load(path) if ResourceLoader.exists(path) else null)
	panel.queue_redraw()

func _text(x: int, y: int, s: String, px: int, ink: Color, width := 0) -> void:
	panel.draw_string(MU.title_font() if px >= 20 else MU.body_font(), Vector2(x,y), s, HORIZONTAL_ALIGNMENT_CENTER if width else HORIZONTAL_ALIGNMENT_LEFT, width if width else -1, px, ink)

func _paint() -> void:
	var rect := Rect2(Vector2.ZERO, panel.size)
	var msg := str(state.get("msg", ""))
	if banner:
		panel.draw_style_box(PanelSkin.frame(), rect)
		var result := str(state.get("result", ""))
		if result.is_empty():
			_text(18, 35, "竞技场   /   " + msg.left(9), 18, MU.GOLD_HI)
		else:
			_text(0, 36, result + "    ·    " + (msg if msg else "积分  %+d" % int(state.delta)), 24, MU.GOLD_HI if result == "胜利" else Color("ff9881"), 352)
		return
	PanelSkin.draw_window(panel, rect)
	MU.draw_gold_corners(panel, rect.grow(-4), 20)
	_text(26, 39, "竞技场", 26, MU.GOLD_HI)
	_text(142, 36, "我的排名   %d     /     积分   %d" % [int(state.get("rank", 0)), int(state.get("points", 0))], 18, MU.TEXT_MAIN)
	var choices: Array = state.get("choices", [])
	for i in 3:
		var x := 22 + 230*i
		var card := Rect2(x, 60, 216, 248)
		panel.draw_style_box(PanelSkin.face(false), card)
		if i >= choices.size():
			_text(x, 190, "暂无对手", 18, MU.TEXT_SUB, 216)
			continue
		var p: Dictionary = choices[i]
		var accent := Color("edbf70") if i == 0 else MU.GOLD_DIM
		panel.draw_line(Vector2(x+12, 61), Vector2(x+204, 61), accent, 2)
		_text(x+14, 88, "#%d" % int(p.rank), 20, MU.GOLD_HI)
		_text(x+115, 87, "%d 积分" % int(p.get("points", 0)), 16, MU.TEXT_SUB, 96)
		var face := Rect2(x+71, 96, 74, 74)
		if portraits[i]:
			panel.draw_texture_rect(portraits[i], face, false)
		panel.draw_rect(face, accent, false, 1.5)
		MU.draw_gold_corners(panel, face.grow(3), 9)
		_text(x+4, 196, str(p.name), 20, MU.GOLD_HI, 208)
		_text(x, 217, "%s  ·  Lv.%d" % [ServerRules.class_name_of(int(p["class"])), int(p.level)], 15, MU.TEXT_SUB, 216)
		_text(x, 239, "战力  %d" % int(p.get("power", 0)), 17, MU.TEXT_MAIN, 216)
	_text(26, 336, "今日免费剩余   %d 次" % int(state.get("free", 0)), 16, MU.GOLD_HI)
	_text(225, 336, msg if msg else "挑战对手的防守镜像   ·   每日按排名发放邮件奖励", 16, MU.TEXT_SUB, 475)
