extends Control

const BoardSkin = preload("res://scripts/ui/hud_panel_style.gd")
const DESIGN := Vector2(780, 358)
const GOLD := Color("ffda91")
const SAND := Color("d7bd95")
const JADE := Color("76edc4")
var panel := Control.new()
var state := {}
var reset_at := 0
var clock: Label
var preview: Label
var selected := -1

func _process(_delta: float) -> void:
	if reset_at <= 0: return
	var seconds := ceili((reset_at - Time.get_ticks_msec()) / 1000.0)
	if seconds <= 0:
		refresh({"msg":"新的一天，正在刷新祝福…"})
		GameApp.blessing_action()
		return
	clock.text = "北京 0 点重置  ·  %02d:%02d:%02d" % [floori(seconds / 3600.0), floori(seconds / 60.0) % 60, seconds % 60]

func _inspect(index: int) -> void:
	selected = index
	var stage: Dictionary = state.stages[index]
	var gap := int(stage.water - state.total)
	var note := "当前生效" if index + 1 == state.level else "已被高阶替代"
	if gap > 0:
		note = "再浇 %d 次" % gap
		if gap == 1 and state.used < state.limit: note = "本次可激活"
	preview.text = "%d 阶 · %s   |   每 100 经验 → %d" % [index + 1, note, 100 + stage.exp]
	panel.queue_redraw()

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
	panel.draw_rect(Rect2(12, 55, 756, 290), Color("251b16"))
	panel.draw_rect(Rect2(12, 55, 756, 290), Color("a77744"), false)
	if not state.has("stages"): return
	panel.draw_line(Vector2(309, 72), Vector2(309, 285), Color("715737"))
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
	var step: float = 432.0 / state.stages.size()
	for i in state.stages.size():
		var card := Rect2(320 + i * step, 144, step - 4, 58)
		var active: bool = i + 1 == state.level
		panel.draw_rect(card, Color("133d32") if active else Color("281d12" if selected == i else "18130f"))
		panel.draw_rect(card, GOLD if selected == i else (JADE if active else Color("715737")), false, 2 if i == selected else 1)
		if selected == i:
			var p := Vector2(card.get_center().x, card.end.y)
			panel.draw_colored_polygon([p + Vector2(-6,0), p + Vector2(6,0), p + Vector2(0,6)], GOLD)

func _label(text: String, x: int, y: int, width: int, px: int, ink := SAND) -> Label:
	var l := Label.new()
	l.position = Vector2(x, y)
	l.size.x = width
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.text = text
	l.add_theme_color_override("font_color", ink)
	l.add_theme_font_size_override("font_size", px)
	panel.add_child(l)
	return l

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
	reset_at = 0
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
	clock = _label("每日北京 0 点重置", 160, 17, 440, 17)
	if s.get("resetIn", 0) > 0:
		reset_at = Time.get_ticks_msec() + int(s.resetIn) * 1000
	_label("今日 · 第 %d 阶" % s.level if s.level else "等待萌芽", 24, 282, 286, 20, GOLD)
	_label("重置后：0 阶 · 加成清零 · 可浇 %d 次" % s.limit, 17, 311, 300, 15)
	_label("全服击杀经验  +%d%%" % s.bonus, 310, 61, 250, 23, JADE)
	_label("累计浇灌  %d / %d" % [s.total, s.stages.back().water], 550, 68, 206, 17, GOLD)
	_label("全服自动享受最高阶，不叠加  ·  点选各阶预览", 310, 96, 448, 16)
	var step: float = 432.0 / s.stages.size()
	for i in s.stages.size():
		var stage: Dictionary = s.stages[i]
		var b := Button.new()
		b.name = "Stage%d" % (i + 1)
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.text = "%s\n+%d%%" % ["生效中" if i + 1 == s.level else "%d 次" % stage.water, stage.exp]
		b.add_theme_font_size_override("font_size", 17)
		b.add_theme_color_override("font_color", JADE if i + 1 == s.level else GOLD)
		b.position = Vector2(320 + i * step, 144)
		b.size = Vector2(step - 4, 58)
		b.pressed.connect(_inspect.bind(i))
		panel.add_child(b)
	preview = _label("", 310, 209, 448, 17, GOLD)
	_inspect(mini(int(s.level), s.stages.size() - 1))
	var full: bool = s.level >= s.stages.size()
	var left := int(s.limit - s.used)
	_label("今日已浇 %d 次" % s.used if full else "剩余次数  %d / %d" % [left, s.limit], 310, 248, 202, 18)
	var action := "已满阶" if full else ("免费浇灌  +1" if left else "次数已用完")
	_button("Water", action, 520, 239, 228, GameApp.blessing_action.bind(s.day, int(s.used)), not full and left > 0)
	_label(s.msg if s.msg else "满阶祝福持续至重置" if full else "其他玩家也可推进树阶，点刷新查看进度", 310, 298, 448, 16, GOLD)
