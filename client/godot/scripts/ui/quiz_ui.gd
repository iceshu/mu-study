extends Control

const MU = preload("res://scripts/ui/mu_theme.gd")
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const DESIGN := Vector2(800, 368)
var panel := Control.new()
var choices: Array[Button] = []
var action: Button
var state := {}
var busy := false
var received := 0
var left := 0
var reset_in := -1

func _ready() -> void:
	name = "QuizUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(panel)
	panel.size = DESIGN
	panel.draw.connect(_paint)
	resized.connect(_fit)
	_fit()
	var close := _button("✕", Vector2(743, 6), 44)
	MU.apply_close_button(close)
	close.pressed.connect(queue_free)
	var season := _button("赛季榜", Vector2(440, 6), 105)
	season.name = "QuizSeason"
	season.pressed.connect(_open_season)
	for i in 4:
		var b := _button("", Vector2(28 + i % 2 * 254, 159 + floori(i / 2.0) * 60), 242)
		b.pressed.connect(_ask.bind("answer", i + 1))
		choices.append(b)
	action = _button("开始答题", Vector2(156, 198), 240)
	action.pressed.connect(func(): _ask("claim" if state.get("index", 1) > 5 else "start"))
	GameApp.quiz_changed.connect(_reply)
	_reply({})
	_ask("info")

func _open_season() -> void:
	if not panel.visible: return
	const Board = preload("res://scripts/ui/countseason_ui.gd")
	var board := Board.new()
	board.kind = Board.Kind.QUIZ
	panel.hide()
	board.tree_exited.connect(panel.show)
	add_child(board)

func _fit() -> void:
	var f := minf(1.5, minf((size.x - 16) / DESIGN.x, (size.y - 16) / DESIGN.y))
	panel.scale = Vector2.ONE * f
	panel.position = (size - DESIGN * f) * 0.5

func _button(title: String, at: Vector2, width: int) -> Button:
	var b := Button.new()
	panel.add_child(b)
	PanelSkin.chip(b, true)
	b.add_theme_font_override("font", MU.body_font())
	b.add_theme_font_size_override("font_size", 17)
	b.text = title
	b.position = at
	b.size = Vector2(width, 48)
	return b

func _ask(kind: String, choice := 0) -> void:
	if busy: return
	busy = true
	for b in choices: b.disabled = true
	action.disabled = true
	GameApp.quiz_action(kind, state.get("day", ""), int(state.get("index", 0)), choice)

func _reply(data: Dictionary) -> void:
	state = data
	busy = false
	received = Time.get_ticks_msec()
	left = int(data.get("left", 0))
	reset_in = int(data.get("resetIn", -1))
	var options: Array = data.get("options", [])
	for i in 4:
		choices[i].visible = i < options.size()
		choices[i].disabled = false
		if i < options.size(): choices[i].text = "ABCD"[i] + "   " + options[i]
	action.visible = options.is_empty()
	action.disabled = data.get("claimed", false) or data.get("seconds", 0) == 0
	action.text = "已领取" if data.get("claimed", false) else ("领取奖励" if data.get("index", 1) > 5 else "开始答题")
	panel.queue_redraw()

func _process(_delta: float) -> void:
	if reset_in == 0 and not busy:
		_ask("info")
		return
	if left <= 0 and reset_in <= 0: return
	var elapsed := floori((Time.get_ticks_msec() - received) / 1000.0)
	var speed := maxi(0, int(state.get("left", 0)) - elapsed)
	var reset := maxi(0, int(state.resetIn) - elapsed) if state.has("resetIn") else -1
	if speed != left or reset != reset_in:
		left = speed
		reset_in = reset
		panel.queue_redraw()

func _text(x: int, y: int, text: String, px: int, ink: Color, width := -1) -> void:
	panel.draw_string(MU.body_font(), Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, width, px, ink)

func _bonus() -> int:
	return int(state.get("streakBonus", int(state.get("streak", 0)) * 10))

func _gain_preview() -> int:
	return 100 + _bonus() + left if state.has("text") else 0

func _reset_hint() -> String:
	if state.get("claimed", false): return "奖励已到账 · 北京时间明日 0 点可再答"
	if state.get("index", 1) > 5: return "请在北京时间 0 点前领取，逾期失效"
	if reset_in >= 0 and reset_in < 600: return "即将刷新！请在 0 点前答完并领奖，进度不保留"
	return "北京时间 0 点重置进度，未领的奖励失效"

func _draw_ladder(streak: int) -> void:
	for i in 5:
		var active := i == streak
		var ink := Color("95e4ba") if active else MU.TEXT_SUB
		var box := Rect2(28 + i * 100, 95, 96, 26)
		panel.draw_rect(box, Color("204237") if active else Color("302419"))
		if active: panel.draw_rect(box, ink, false)
		var label := "%d 连" % (i + 1)
		panel.draw_string(MU.body_font(), box.position + Vector2(0, 19), "%s +%d" % [label, _bonus() if active else i * 10], HORIZONTAL_ALIGNMENT_CENTER, 96, 15, ink)

func _paint() -> void:
	var rect := Rect2(Vector2.ZERO, DESIGN)
	PanelSkin.draw_window(panel, rect)
	MU.draw_gold_corners(panel, rect.grow(-4), 20)
	panel.draw_string(MU.title_font(), Vector2(27, 39), "每日答题", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, MU.GOLD_HI)
	_text(164, 36, "北京时间 0 点重置", 15, MU.TEXT_SUB)
	if reset_in >= 0:
		_text(287, 36, "剩 %02d:%02d:%02d" % [reset_in / 3600, reset_in / 60 % 60, reset_in % 60], 16, Color("ff987b") if reset_in < 600 else MU.GOLD_HI)
	_text(574, 37, "本周积分   %d" % state.get("weekly", 0), 17, MU.GOLD_HI)
	panel.draw_rect(Rect2(552, 60, 230, 288), Color("17130f"))
	panel.draw_rect(Rect2(552, 60, 230, 288), Color("73552d"), false)
	_text(572, 91, "本周榜单", 19, MU.GOLD_HI)
	_text(700, 90, "前五名", 14, MU.GOLD_DIM)
	var board: Array = state.get("board", [])
	for i in 5:
		var y := 123 + i * 39
		var ink := MU.GOLD_HI if i < 3 else MU.TEXT_SUB
		panel.draw_rect(Rect2(561, y - 20, 212, 34), Color("302419") if i < 3 else Color("221c16"))
		var row: Dictionary = board[i] if i < board.size() else {}
		_text(572, y + 3, str(row.get("rank", i + 1)), 17, ink)
		_text(600, y + 3, row.get("name", "虚位以待"), 15, MU.TEXT_MAIN if row else MU.TEXT_MUTED, 113)
		_text(719, y + 3, str(row.get("best", "—")), 16, ink)
	_text(574, 327, "周一重置 · 每 5 分钟更新", 14, MU.TEXT_SUB)
	var index := int(state.get("index", 1))
	var streak := int(state.get("streak", 0))
	_text(29, 86, "今日完成" if index > 5 else "第 %d / 5 题" % index, 18, MU.GOLD_HI)
	_text(143, 86, "积分  %d" % state.get("score", 0), 17, MU.TEXT_MAIN)
	if index <= 5: _draw_ladder(streak)
	if state.has("text"):
		_text(245, 86, "已连对 %d · 本题 +%d" % [streak, _bonus()], 16, Color("95e4ba") if streak else MU.TEXT_SUB)
		_text(419, 86, "速答 +%d" % left if left else "仍可作答", 17, MU.GOLD_HI)
		panel.draw_rect(Rect2(28, 153, 496, 3), Color("523b23"))
		panel.draw_rect(Rect2(28, 153, 496.0 * left / state.seconds, 3), MU.GOLD_HI)
		_text(29, 146, state.text, 19, MU.TEXT_MAIN)
	elif index > 5:
		_text(242, 86, "最终连对  %d" % streak, 17, MU.TEXT_MAIN)
		_text(125, 135, "答对 %d / 5 题   ·   金币与经验各 +%d" % [state.correct, state.score], 20, MU.GOLD_HI)
		_text(125, 171, "本周积分已累计，领奖不影响排名", 17, MU.TEXT_SUB)
	else:
		_text(245, 86, "每天一轮  ·  答完五题即可领奖", 16, MU.TEXT_SUB)
		_text(36, 150, "答对得 100 分，每多连对一题再加 10 分。答错断连，不扣分。", 16, MU.TEXT_MAIN)
		_text(36, 179, "速答 %d 秒，剩几秒加几分。超时仍可答，关闭不停表。" % state.get("seconds", 15), 16, MU.TEXT_SUB)
	var msg := str(state.get("msg", ""))
	var ink := MU.GOLD_HI
	if msg.begins_with("答对了"): ink = Color("95e4ba")
	elif msg.begins_with("答错了"): ink = Color("ffab8a")
	if msg.is_empty():
		if state.has("text"):
			msg = "每分增加 1 金币和 1 经验  ·  答错不扣分，只断连对"
		elif index > 5:
			msg = "今日答题已完成"
		else:
			msg = "每得 1 分，金币和经验各加 1。答完五题后领取。"
	panel.draw_rect(Rect2(28, 271, 496, 36), Color(ink, 0.08))
	_text(39, 295, msg, 16, ink, 476)
	panel.draw_line(Vector2(28, 309), Vector2(524, 309), Color("73552d"))
	var status := "当前奖励" if state.has("text") else "基础奖励"
	if index > 5: status = "已领取" if state.get("claimed", false) else "可领取"
	_text(29, 329, "%s   金币 +%d   经验 +%d" % [status, state.get("gold", 0), state.get("exp", 0)], 16, MU.GOLD_HI)
	if state.has("text"):
		_text(353, 329, "现在答对各约 +%d" % _gain_preview(), 16, Color("95e4ba"))
	var urgent: bool = reset_in >= 0 and reset_in < 600 and not state.get("claimed", false)
	_text(29, 350, _reset_hint(), 15, Color("ff987b") if urgent else MU.TEXT_SUB)
