extends Control

const BoardSkin = preload("res://scripts/ui/hud_panel_style.gd")
const DESIGN := Vector2(780, 358)
const GOLD := Color("ffda91")
const SAND := Color("d7bd95")
const JADE := Color("76edc4")
var panel := Control.new()
var state := {}

func _ready() -> void:
	name = "BlessingUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	panel.size = DESIGN
	panel.draw.connect(_paint)
	add_child(panel)
	resized.connect(_fit)
	_fit()
	GameApp.blessing_changed.connect(refresh)
	refresh({"msg":"正在查询祝福之树…"})
	GameApp.blessing_action()

func _fit() -> void:
	var factor := minf(1.55, minf((size.x - 20) / DESIGN.x, (size.y - 20) / DESIGN.y))
	panel.scale = Vector2.ONE * factor
	panel.position = (size - DESIGN * factor) / 2

func _branch(base: Vector2, angle: float, length: float, depth: int) -> void:
	var dir := Vector2.UP.rotated(angle)
	var tip := base + dir * length
	if depth > 0:
		panel.draw_line(base, tip, Color("b27b39"), depth * 2, true)
		panel.draw_line(base, tip, GOLD, 1, true)
		for side in [-1, 1]:
			_branch(tip, angle * 0.83 + side * 0.61, length * 0.76, depth - 1)
	else:
		var ink := JADE if state.level > 0 else SAND
		var wing := dir.orthogonal() * 6
		panel.draw_colored_polygon([base, tip + wing, tip + dir * 12, tip - wing], ink.darkened(0.46))
		panel.draw_colored_polygon([base, tip + wing, tip + dir * 12], ink)
		if state.level >= 2:
			panel.draw_circle(base, 3, GOLD)

func _paint() -> void:
	BoardSkin.draw_window(panel, Rect2(Vector2.ZERO, DESIGN))
	if not state.has("stages"): return
	var center := Vector2(167, 172)
	for r in [110, 102, 78]:
		panel.draw_arc(center, r, 0, TAU, 96, Color(GOLD, 0.32), 1, true)
	for i in 32:
		panel.draw_circle(center + Vector2.UP.rotated(i * TAU / 32) * 106, 2 if i % 4 == 0 else 1, GOLD)
	for side in [-1, 1]:
		for n in 3:
			panel.draw_line(Vector2(167, 222), Vector2(167 + side * (16 + n * 15), 262 - 5 * n), GOLD, 3, true)
		_branch(Vector2(167, 210), side * 1.07, 38, 3)
	_branch(Vector2(167, 250), 0, 52, 4)
	panel.draw_rect(Rect2(320, 126, 428, 8), Color("503824"))
	panel.draw_rect(Rect2(320, 126, 428 * minf(1, float(state.total) / state.stages.back().water), 8), JADE)
	for i in state.stages.size():
		var card := Rect2(320 + i * 108, 150, 104, 70)
		panel.draw_rect(card, Color("13332b") if i < state.level else Color("18130f"))
		panel.draw_rect(card, JADE if i < state.level else Color("715737"), false)

func _label(text: String, x: int, y: int, width: int, px: int, ink := SAND) -> void:
	var l := Label.new()
	l.position = Vector2(x, y)
	l.size.x = width
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.text = text
	l.add_theme_color_override("font_color", ink)
	l.add_theme_font_size_override("font_size", px)
	panel.add_child(l)

func _button(key: String, text: String, x: int, y: int, width: int, callback: Callable, enabled := true) -> void:
	var b := Button.new()
	b.name = key
	b.text = text
	BoardSkin.chip(b, enabled and y > 60)
	b.add_theme_font_size_override("font_size", 17)
	b.position = Vector2(x, y)
	b.size = Vector2(width, 44)
	b.disabled = not enabled
	b.pressed.connect(callback)
	panel.add_child(b)

func refresh(s: Dictionary) -> void:
	state = s
	for c in panel.get_children():
		panel.remove_child(c)
		c.queue_free()
	panel.queue_redraw()
	_label("祝福之树", 20, 10, 134, 25, GOLD)
	_button("Refresh", "刷新", 618, 8, 80, GameApp.blessing_action)
	_button("Close", "×", 712, 8, 44, queue_free)
	if not s.has("stages"):
		_label(s.msg, 0, 160, 780, 19)
		return
	_label("每日北京 0 点重置树阶、加成与次数", 153, 17, 342, 16)
	_label("第 %d 阶" % s.level if s.level else "等待萌芽", 27, 289, 280, 21, GOLD)
	_label("全服击杀经验  +%d%%" % s.bonus, 310, 73, 250, 23, JADE)
	_label("浇灌  %d / %d" % [s.total, s.stages.back().water], 562, 80, 190, 17, GOLD)
	for i in s.stages.size():
		var stage: Dictionary = s.stages[i]
		_label("%d 次" % stage.water, 320+i*108, 155, 104, 16)
		_label("+%d%%" % stage.exp, 320+i*108, 180, 104, 20, JADE if i < s.level else GOLD)
	var full: bool = s.level >= s.stages.size()
	var left := int(s.limit - s.used)
	_label("今日剩余  %d / %d" % [left, s.limit], 310, 248, 202, 18)
	var action := "已满阶" if full else ("免费浇灌" if left else "次数已用完")
	_button("Water", action, 520, 239, 228, GameApp.blessing_action.bind(s.day, int(s.used)), not full and left > 0)
	_label(s.msg if s.msg else "全服共同浇灌，达到次数后自动生效", 310, 298, 448, 16, GOLD)
