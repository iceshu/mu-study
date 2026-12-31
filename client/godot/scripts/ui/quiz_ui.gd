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
	if left <= 0: return
	var value := maxi(0, int(state.left) - floori((Time.get_ticks_msec() - received) / 1000.0))
	if value != left:
		left = value
		panel.queue_redraw()

func _text(x: int, y: int, text: String, px: int, ink: Color, width := -1) -> void:
	panel.draw_string(MU.body_font(), Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, width, px, ink)

func _paint() -> void:
	var rect := Rect2(Vector2.ZERO, DESIGN)
	PanelSkin.draw_window(panel, rect)
	MU.draw_gold_corners(panel, rect.grow(-4), 20)
	panel.draw_string(MU.title_font(), Vector2(27, 39), "每日答题", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, MU.GOLD_HI)
	_text(167, 36, "世界见闻   /   北京时间 00:00 刷新", 15, MU.TEXT_SUB)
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
	_text(29, 86, "第 %d / 5 题" % mini(index, 5), 18, MU.GOLD_HI)
	_text(167, 86, "积分  %d" % state.get("score", 0), 17, MU.TEXT_MAIN)
	_text(286, 86, "连对  %d" % state.get("streak", 0), 17, MU.TEXT_MAIN)
	if state.has("text"):
		_text(413, 86, "速答 +%d" % left, 17, MU.GOLD_HI)
		panel.draw_rect(Rect2(28, 100, 496, 3), Color("523b23"))
		panel.draw_rect(Rect2(28, 100, 496.0 * left / state.seconds, 3), MU.GOLD_HI)
		_text(29, 137, state.text, 20, MU.TEXT_MAIN)
	elif index > 5:
		_text(121, 151, "今日完成   ·   答对 %d 题   /   %d 分" % [state.correct, state.score], 21, MU.GOLD_HI)
	else:
		_text(54, 132, "答对得 100 分，每次连对再多得 10 分。", 18, MU.TEXT_MAIN)
		_text(54, 166, "每题前 %d 秒，剩余每秒加 1 分，超时仍可作答。" % state.get("seconds", 15), 16, MU.TEXT_SUB)
	_text(29, 297, state.get("msg", "") if state.get("msg", "") else "完成五题后领取，积分越高奖励越多。", 16, MU.GOLD_HI)
	panel.draw_line(Vector2(28, 309), Vector2(524, 309), Color("73552d"))
	_text(29, 337, "今日奖励       金币 +%d        经验 +%d" % [state.get("gold", 0), state.get("exp", 0)], 17, MU.TEXT_MAIN)
