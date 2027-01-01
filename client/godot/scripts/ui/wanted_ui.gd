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
		panel.draw_rect(Rect2(19, y + 3, 3, 64), Color("a44531"))
		panel.draw_circle(center, 24, Color("56231d"))
		for radius in [20, 24]:
			panel.draw_arc(center, radius, 0, TAU, 48, Color("c96e48"), 1, true)
		for x in [305, 425]:
			panel.draw_line(Vector2(x, y + 13), Vector2(x, y + 57), Color("665032"))
		panel.draw_rect(Rect2(451, y + 54, 134, 3), Color("59462d"))
		var cap := maxi(1, int(state.get("cap", 1)))
		panel.draw_rect(Rect2(451, y + 54, 134 * minf(1.0, float(state.rows[i].pool) / cap), 3), GOLD)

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
	_label("通 缉 令", 28, 11, 25, GOLD)
	_label("同地图红名  ·  %d 人" % s.get("total", 0), 167, 19, 16, RED)
	_label("持有金币   %d" % s.get("gold", 0), 364, 18, 17, GOLD, 248)
	_label("锁定线索：按赏金优先追猎", 28, 39, 13, MINT, 280)
	_button("Refresh", "刷新", 632, 9, 86, GameApp.wanted_action.bind(page))
	_button("Close", "×", 736, 9, 44, queue_free)
	if s.get("rows", []).is_empty():
		_label(s.msg if s.msg else "本图暂无红名", 273, 160, 20, SOFT)
		return
	for i in range(s.rows.size()):
		var r: Dictionary = s.rows[i]
		var y := 68 + i * 78
		_label("缉", 48, y + 19, 22, RED)
		_label(r.name, 102, y + 7, 20, MU.TEXT_MAIN, 192)
		_label("等级  %d  ·  PK %d" % [r.level, r.pk], 103, y + 38, 15, SOFT)
		_label("追猎目标", 344, y + 9, 14, SOFT)
		_label("红名", 346, y + 28, 21, RED)
		_label("击杀奖励  ·  金币", 450, y + 5, 14, SOFT)
		_label("+%d" % r.pool, 450, y + 22, 21, GOLD)
		var blocked := ""
		if r.mine:
			blocked = "本人"
		elif r.pool + s.step > s.cap:
			blocked = "赏池已满"
		elif s.gold < s.step:
			blocked = "金币不足"
		_button("Fund%d" % i, blocked if blocked else "加赏  %d" % s.step, 612, y + 13, 152, GameApp.wanted_action.bind(page, r, int(s.step)), not blocked)
	_label(s.msg if s.msg else "追踪提示：进入目标所在地图后击杀 · 赏金自动到账 · 加赏不退还", 26, 315, 15, GOLD, 520)
	_button("Prev", "上页", 562, 305, 66, GameApp.wanted_action.bind(page - 1), page > 0)
	_label("%d / %d" % [page + 1, s.pages], 648, 316, 15, SOFT)
	_button("Next", "下页", 714, 305, 66, GameApp.wanted_action.bind(page + 1), page + 1 < s.pages)
