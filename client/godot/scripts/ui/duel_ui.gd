extends Control

const MU = preload("res://scripts/ui/mu_theme.gd")
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const TITLES := {"setup":"发起切磋", "incoming":"切磋邀请", "waiting":"等待应战", "win":"切磋胜利", "loss":"切磋落败", "watch":"观战回放"}
const BLUE := Color("83cfed")
const RED := Color("f69877")
var panel := Control.new()
var state := {}
var phase := ""
var elapsed := 0.0
var step := 0
var title: Label
var note: Label
var action: Button
var rematch: Button
var cooldown := 0.0
var bars: Array[Label] = []

func _ready() -> void:
	name = "DuelUI"
	z_index = 33
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = Theme.new()
	MU.apply_widget_theme(theme)
	var shade := ColorRect.new()
	shade.color = Color(0.015, 0.012, 0.01, 0.63)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	add_child(panel)
	panel.size = Vector2(600, 324)
	panel.draw.connect(_paint)
	resized.connect(_fit)
	_fit()
	GameApp.duel_changed.connect(_show_state)
	hide()
	set_process(false)

func _fit() -> void:
	panel.position = ((size - panel.size) / 2).round()

func _paint() -> void:
	PanelSkin.draw_window(panel, Rect2(Vector2.ZERO, panel.size))
	for i in 2:
		var x := 24 if i == 0 else 346
		var color := BLUE if i == 0 else RED
		panel.draw_rect(Rect2(x, 76, 230, 94), Color(color, 0.065))
		panel.draw_rect(Rect2(x, 76, 230, 94), Color(color, 0.34), false, 1)
		var ratio := 1.0
		if state.has("rounds"):
			ratio = float(state.rounds[step][i]) / maxf(1, state.rounds[0][i])
		panel.draw_rect(Rect2(x+16, 149, 198, 6), Color("100e0c"))
		panel.draw_rect(Rect2(x+16, 149, 198*ratio, 6), color)
	for s in [-1, 1]:
		var origin := Vector2(300, 108)
		var axis := Vector2(s, -1)
		var cross := Vector2(1, s)
		panel.draw_line(origin-axis*19, origin+axis*16, MU.GOLD_DIM, 4, true)
		panel.draw_line(origin-axis*8, origin+axis*16, MU.GOLD_HI, 3, true)
		panel.draw_line(origin-axis*10-cross*6, origin-axis*10+cross*6, MU.GOLD, 3, true)

func _label(x: int, y: int, w: int, text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.position = Vector2(x, y)
	label.size = Vector2(w, 32)
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", font_size)
	label.text = text
	panel.add_child(label)
	return label

func _button(x: int, width: int, text: String, cmd: String, gold: int, primary := false) -> Button:
	var b := Button.new()
	b.position = Vector2(x, 254)
	b.size = Vector2(width, 48)
	b.text = text
	PanelSkin.chip(b, primary)
	b.pressed.connect(func() -> void:
		if cmd == "close":
			_show_state({})
		elif cmd == "replay":
			elapsed = 0
			set_process(true)
			_process(0)
		elif cmd == "rematch":
			if cooldown <= 0 and not b.disabled:
				b.disabled = true
				GameApp.duel_action("invite", int(state.target))
		else:
			GameApp.duel_action(cmd, int(state.target), int(state.get("token", 0)), gold)
	)
	panel.add_child(b)
	return b

func _show_state(data: Dictionary) -> void:
	for child in panel.get_children():
		panel.remove_child(child)
		child.queue_free()
	bars.clear()
	state = data
	phase = str(data.get("phase", ""))
	visible = TITLES.has(phase)
	set_process(visible and phase != "setup")
	if not visible:
		return
	elapsed = 0
	step = 0
	var gold := int(data.gold)
	rematch = null
	cooldown = float(data.get("cooldown", 0))
	title = _label(16, 13, 200, TITLES[phase], 24, MU.GOLD_HI)
	_label(334, 13, 248, "附近切磋  /  回放" if phase == "watch" else "切磋战绩    %d 胜  /  %d 负" % [data.wins, data.losses], 17, MU.TEXT_SUB)
	_label(20, 48, 560, "独立满血自动交锋 · 不改变真实血量、经验或 PK 值", 14, MU.TEXT_MUTED)
	_label(264, 130, 72, "VS", 18, MU.GOLD)
	for i in 2:
		var x := 32 if i == 0 else 354
		_label(x, 82, 214, str(data.get("fighter", GameApp.my_name)) if i == 0 else str(data.name), 21, BLUE if i == 0 else RED)
		bars.append(_label(x, 113, 214, "我方" if i == 0 else "对手", 16, MU.TEXT_MAIN))
	note = _label(20, 177, 560, "免费切磋  ·  不扣金币" if gold == 0 else "双方各押 %d 金币  ·  胜者净得 %d 金币" % [gold, gold], 19, MU.GOLD)
	_label(20, 209, 560, "自动对战  ·  最多 12 回合  ·  不伤真身，无死亡惩罚", 16, MU.TEXT_MUTED)
	match phase:
		"setup":
			_button(24, 108, "返回", "close", 0)
			action = _button(144, 190, "免费邀请", "invite", 0, true)
			if int(data.wager) > 0:
				_button(346, 230, "押 %d 金币邀请" % data.wager, "invite", int(data.wager))
				note.text = "选择切磋方式  ·  对方接受后开战 · 胜者获得押金"
		"incoming":
			_button(24, 206, "拒绝", "cancel", gold)
			action = _button(242, 334, "免费应战" if not gold else "押 %d 金币应战" % gold, "accept", gold, true)
		"waiting":
			action = _button(168, 264, "撤回邀请", "cancel", gold)
		_:
			action = _button(24, 158, "结束观战", "close", 0)
			_button(194, 382 if phase == "watch" else 158, "重新观战", "replay", 0)
			if phase != "watch":
				rematch = _button(364, 212, "免费再战", "rematch", 0, true)
	_process(0)
	panel.queue_redraw()

func _process(delta: float) -> void:
	elapsed += delta
	if phase in ["waiting", "incoming"]:
		var left := maxi(0, int(state.seconds) - int(elapsed))
		title.text = "%s  %ds" % [TITLES[phase], left]
		action.disabled = left == 0
	elif state.has("rounds"):
		if rematch and cooldown > 0:
			cooldown = maxf(0, cooldown - delta)
			rematch.disabled = cooldown > 0
			rematch.text = "免费再战 · %ds" % ceili(cooldown) if cooldown > 0 else "免费再战"
		step = mini(int(elapsed / 0.36), state.rounds.size() - 1)
		note.text = "观战回放" if phase == "watch" else "切磋回放"
		action.text = "结束观战"
		for i in 2:
			bars[i].text = "%d / %d" % [state.rounds[step][i], state.rounds[0][i]]
		title.text = "第 %d 回合" % (step + 1)
		if step == state.rounds.size() - 1:
			title.text = TITLES[phase]
			note.text = "%d 回合  ·  %s" % [step, "免费切磋" if not state.gold else "金币 %+d" % (state.gold if phase == "win" else -state.gold)]
			if phase == "watch":
				note.text = "%d 回合  ·  %s 获胜" % [step, state.winner]
			action.text = "确认"
			set_process(cooldown > 0)
		panel.queue_redraw()
