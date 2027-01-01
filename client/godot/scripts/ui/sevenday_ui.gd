extends Control

const PanelSkin =  preload("res://scripts/ui/hud_panel_style.gd")
const GEM = preload("res://assets/ui/icons/item_201.png")
const GOLD := Color("ffcf73")
const DIM := Color("b7a78f")
const PAPER := Color("f6ebd5")
const GREEN := Color("99ddba")
var panel: Control
var tabs: Array[Button] = []
var claims: Array[Button] = []
var selected := 0
var rows: Array = []
var today := 0

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 22
	var shade := ColorRect.new()
	shade.color = MuTheme.PANEL_SHADE
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	shade.gui_input.connect(func(event: InputEvent) -> void:
		if PanelSkin.outside_press(panel, event): queue_free())
	panel = Control.new()
	add_child(panel)
	panel.size = Vector2(792, 370)
	panel.draw.connect(_paint)
	var close := _button(Vector2(734, 6), 44)
	MuTheme.apply_close_button(close)
	close.text = "✕"
	close.pressed.connect(queue_free)
	for i in 7:
		var tab := _button(Vector2(18 + i * 109, 65), 102)
		tab.pressed.connect(_select.bind(i + 1))
		tabs.append(tab)
	for i in 6:
		var pos := Vector2(430, 125 + i * 59) if i < 4 else Vector2(622, 179 if i == 4 else 302)
		var b := _button(pos, 94 if i < 4 else 134)
		b.pressed.connect(_claim.bind(i))
		claims.append(b)
	resized.connect(_fit)
	_fit()
	GameApp.sevenday_changed.connect(_update)
	_update()
	GameApp.sevenday_action()

func _fit() -> void:
	var fit := minf(1.0, minf((size.x - 16) / panel.size.x, (size.y - 12) / panel.size.y))
	panel.scale = Vector2.ONE * fit
	panel.position = ((size - panel.size * fit) * 0.5).floor()

func _button(pos: Vector2, width: int) -> Button:
	var b := Button.new()
	panel.add_child(b)
	PanelSkin.chip(b)
	b.position = pos
	b.size = Vector2(width, 44)
	b.add_theme_font_override("font", MuTheme.body_font())
	b.add_theme_font_size_override("font_size", 16)
	return b

func _update() -> void:
	rows = GameApp.sevenday.get("rows", [])
	today = int(GameApp.sevenday.get("day", 0))
	if not selected and today:
		selected = today
		for r in rows:
			if r.ready: selected = mini(selected, int(r.day))
	_select(selected)

func _row(i: int) -> Dictionary:
	if i < 4: return rows[4 * (selected - 1) + i]
	return rows[27 + selected] if i == 4 else rows[35]

func _claim(i: int) -> void:
	if rows.size() == 36 and _row(i).ready:
		GameApp.sevenday_action(int(_row(i).id))

func _select(day: int) -> void:
	selected = day
	for i in tabs.size():
		var tab := tabs[i]
		PanelSkin.chip(tab, selected == i + 1)
		tab.text = "第 %d 天" % (i + 1) if i < today else "%d 日开放" % (i + 1)
		var hot: bool = rows.any(func(r): return r.ready and int(r.day) == i + 1)
		var dot := tab.get_node_or_null("RedDot")
		if not dot:
			dot = ColorRect.new()
			dot.name = "RedDot"
			dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			dot.position = Vector2(89, 5)
			dot.size = Vector2(8, 8)
			dot.color = Color("ed4236")
			tab.add_child(dot)
		dot.visible = hot
	for i in claims.size():
		var b := claims[i]
		b.visible = rows.size() == 36 and selected > 0
		if not b.visible: continue
		var r := _row(i)
		PanelSkin.chip(b, r.ready)
		b.disabled = not r.ready
		b.text = "已领取" if r.claimed else ("领取" if r.ready else ("未开放" if int(r.day) > today else "进行中"))
		b.add_theme_color_override("font_disabled_color", GREEN if r.claimed else DIM)
	panel.queue_redraw()

func _text(x: int, y: int, text: String, color := PAPER, px := 16) -> void:
	panel.draw_string(MuTheme.body_font(), Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)

func _card(rect: Rect2, active: bool) -> void:
	panel.draw_rect(rect, Color("35291a") if active else Color("211e1a"))
	panel.draw_rect(rect, Color("a67a39") if active else Color("51412d"), false, 1)

func _next_goal() -> String:
	if selected > today: return "预览 · 北京时间零点开放，往日可补领"
	if _row(5).claimed: return "七日大奖已领取 · 首周目标全部完成"
	if _row(5).ready: return "已领齐七份当日奖励，领取七日大奖"
	if _row(4).ready: return "四项目标已领齐，领取右侧当日奖励"
	if _row(4).claimed:
		for day in today:
			if not rows[28 + day].claimed: return "当日奖已领 · 可回第 %d 天补进度" % (day + 1)
		return "当日奖已领 · 北京时间零点开放新目标"
	for i in 4:
		if _row(i).ready: return "先领目标 %02d · 领齐四项解锁当日奖" % (i + 1)
	return "领齐四项换当日奖 · 集齐七份换大奖"

func _paint() -> void:
	PanelSkin.draw_window(panel, Rect2(Vector2.ZERO, panel.size))
	MuTheme.draw_gold_corners(panel, Rect2(Vector2(5, 5), panel.size - Vector2(10, 10)))
	_text(23, 37, "七日目标", GOLD, 23)
	if rows.size() != 36 or not selected:
		_text(315, 221, GameApp.sevenday.get("msg", "等待服务器同步"), DIM)
		return
	_text(151, 35, "旅程第 %d 天" % today, PAPER)
	_text(263, 35, _next_goal(), GREEN, 15)
	_text(586, 35, "当日奖  %d / 7 份" % int(_row(5).count), GOLD)
	for i in 4:
		var r := _row(i)
		var y := 120 + 59 * i
		_card(Rect2(18, y, 516, 54), r.ready)
		var ink := GREEN if r.claimed else GOLD
		_text(32, y + 34, "0%d" % (i + 1), ink, 19)
		_text(72, y + 23, r.name, PAPER, 17)
		panel.draw_rect(Rect2(73, y + 36, 147, 5), Color("514432"))
		panel.draw_rect(Rect2(73, y + 36, 147 * float(r.count) / r.goal, 5), ink)
		_text(230, y + 43, "%d / %d" % [r.count, r.goal], DIM, 13)
		_text(329, y + 33, "+%d 金币" % r.gold, GOLD, 15)
	for i in 2:
		var r := _row(4 + i)
		var y := 120 + 118 * i
		_card(Rect2(544, y, 230, 110 + 3 * i), i == 1 or r.ready)
		_text(560, y + 24, "当日奖励" if not i else "七日大奖", GOLD, 18)
		_text(708, y + 24, "%d / %d" % [r.count, r.goal], PAPER)
		_text(560, y + 47, "金币 +%d    祝福宝石 ×%d" % [r.gold, r.gems], PAPER, 14)
		panel.draw_texture_rect(GEM, Rect2(557, y + 56, 49, 49), false)
		if i: _text(621, y + 61, "称号 · " + r.title, GOLD, 13)
