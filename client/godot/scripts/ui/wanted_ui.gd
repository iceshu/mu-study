extends Control

const BoardSkin = preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")
const DESIGN := Vector2(800, 364)
const GOLD := Color("ffcf79")
const SOFT := Color("cbb89a")
const RED := Color("ff9075")
const MINT := Color("8fe3c4")
var panel := Control.new()
var state := {}
var priority := -1

func _ready() -> void:
	name = "WantedUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	panel.size = DESIGN
	panel.draw.connect(_draw_poster)
	add_child(panel)
	resized.connect(_fit)
	_fit()
	GameApp.wanted_changed.connect(refresh)
	refresh({"msg":"正在查询通缉令…"})
	GameApp.wanted_action(0)

func _fit() -> void:
	var factor := minf(1.45, minf((size.x - 16) / DESIGN.x, (size.y - 16) / DESIGN.y))
	panel.scale = Vector2.ONE * factor
	panel.position = (size - DESIGN * factor) / 2

func _draw_poster() -> void:
	BoardSkin.draw_window(panel, Rect2(Vector2.ZERO, DESIGN))
	for i in range(state.get("rows", []).size()):
		var y := 68 + i * 78
		var center := Vector2(59, y + 35)
		panel.draw_style_box(MU._flat_box(Color("272019"), Color("634729"), 1, 4), Rect2(18, y, 764, 70))
		var accent := GOLD if i == priority else Color("b66043")
		panel.draw_rect(Rect2(19, y + 3, 3, 64), accent)
		panel.draw_circle(center, 24, Color("65431c") if i == priority else Color("56231d"))
		for radius in [20, 24]:
			panel.draw_arc(center, radius, 0, TAU, 48, accent, 1, true)
		for x in [305, 425]:
			panel.draw_line(Vector2(x, y + 13), Vector2(x, y + 57), Color("665032"))
		var cap := int(state.get("cap", 0))
		if cap > 0 and state.rows[i].has("pool"):
			var ratio := clampf(float(state.rows[i].pool) / cap, 0.0, 1.0)
			panel.draw_rect(Rect2(443, y + 56, 150, 4), Color("59462d"))
			panel.draw_rect(Rect2(443, y + 56, 150 * ratio, 4), GOLD)

func _label(value: String, x: int, y: int, px: int, color: Color, width := 0) -> void:
	var l := Label.new()
	l.text = value
	l.position = Vector2(x, y)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	if width > 0:
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.size.x = width
	panel.add_child(l)

func _button(key: String, title: String, x: int, y: int, width: int, action: Callable, enabled := true) -> void:
	var b := Button.new()
	b.name = key
	b.text = title
	BoardSkin.chip(b, enabled and key.begins_with("Fund"))
	b.add_theme_font_size_override("font_size", 16)
	b.position = Vector2(x, y)
	b.size = Vector2(width, 44)
	b.disabled = not enabled
	b.pressed.connect(action)
	panel.add_child(b)

func refresh(s: Dictionary) -> void:
	state = s
	for child in panel.get_children():
		panel.remove_child(child)
		child.queue_free()
	panel.queue_redraw()
	var page := int(s.get("page", 0))
	var pages := int(s.get("pages", 1))
	var cap := int(s.get("cap", 0))
	var step := int(s.get("step", 0))
	var msg := str(s.get("msg", ""))
	var rows: Array = s.get("rows", [])
	# The server already sorts this map by pool, then PK. Keep its page order.
	priority = -1
	for i in rows.size():
		if not rows[i].get("mine", true) and int(rows[i].get("pool", 0)) > 0:
			priority = i
			break
	_label("通 缉 令", 28, 11, 25, GOLD)
	_label("同地图红名  ·  %s 人" % s.get("total", "—"), 167, 16, 16, RED)
	_label("持有金币   %s" % s.get("gold", "—"), 364, 15, 17, GOLD, 248)
	_label("赏金高者优先  ·  同额看 PK 值  ·  距离未知，请在本图寻找", 28, 41, 14, MINT, 590)
	_button("Refresh", "刷新", 632, 9, 86, GameApp.wanted_action.bind(page))
	_button("Close", "×", 736, 9, 44, queue_free)
	if rows.is_empty():
		_label(msg if msg else "本图暂无红名", 104, 96, 22, GOLD, 600)
		_label("01   同地图有存活的红名玩家时，刷新即可看到名单。", 104, 151, 17, MU.TEXT_MAIN, 600)
		_label("02   玩家为其他红名加赏后，目标才有赏金。加赏不退还。", 104, 193, 17, MU.TEXT_MAIN, 600)
		_label("03   在野外有效击杀目标，击杀者自动获得全部赏金。", 104, 235, 17, MINT, 600)
		return
	for i in rows.size():
		var r: Dictionary = rows[i]
		var pool := int(r.get("pool", -1))
		var y := 68 + i * 78
		_label("首" if i == priority else "缉", 48, y + 18, 22, GOLD if i == priority else RED)
		_label(r.get("name", "未知"), 102, y + 7, 20, MU.TEXT_MAIN, 192)
		_label("等级  %s  ·  PK %s" % [r.get("level", "—"), r.get("pk", "—")], 103, y + 38, 15, SOFT, 192)
		_label("同地图", 343, y + 9, 14, SOFT)
		var status := "本页首选" if i == priority else "可追猎"
		if r.get("mine", false):
			status = "本人"
		elif pool <= 0 or not r.has("mine"):
			status = "暂无赏金" if pool == 0 else "待确认"
		_label(status, 365 - status.length() * 9, y + 29, 18, GOLD if i == priority else RED)
		_label("赏池  ·  金币", 442, y + 5, 14, SOFT)
		var amount := str(pool) if pool >= 0 else "—"
		if cap > 0:
			amount += " / %d" % cap
		_label(amount, 442, y + 25, 14 if amount.length() > 16 else 17, GOLD, 164)
		var blocked := ""
		if r.get("mine", false):
			blocked = "本人"
		elif step <= 0 or cap <= 0 or pool < 0 or not s.has("gold") or not r.has_all(["id", "rev", "mine"]):
			blocked = "请刷新"
		elif pool + step > cap:
			blocked = "赏池已满"
		elif s.gold < step:
			blocked = "金币不足"
		_button("Fund%d" % i, blocked if blocked else "加赏  %d" % step, 612, y + 13, 152, GameApp.wanted_action.bind(page, r, step), not blocked)
	_label("1  本图找人    2  野外有效击杀    3  击杀者自动获得全部赏金", 26, 304, 15, MINT, 520)
	_label(msg if msg else "加赏不退还  ·  追猎前刷新，确认目标仍在榜上", 26, 328, 14, GOLD, 520)
	_button("Prev", "上页", 562, 305, 66, GameApp.wanted_action.bind(page - 1), page > 0)
	_label("%d / %d" % [page + 1, pages], 648, 316, 15, SOFT)
	_button("Next", "下页", 714, 305, 66, GameApp.wanted_action.bind(page + 1), page + 1 < pages)
