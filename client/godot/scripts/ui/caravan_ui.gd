extends Control

const BoardSkin = preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")
const DESIGN := Vector2(800, 364)
const GOLD := Color("ffcf79")
const SOFT := Color("cbb89a")
const JADE := Color("88dfb3")
var panel := Control.new()
var state := {}

func _ready() -> void:
	name = "CaravanUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	panel.size = DESIGN
	panel.draw.connect(_draw_market)
	add_child(panel)
	resized.connect(_fit)
	_fit()
	GameApp.caravan_changed.connect(refresh)
	refresh({"msg":"正在查询行情…"})
	GameApp.caravan_action()

func _fit() -> void:
	var factor := minf(1.45, minf((size.x - 16) / DESIGN.x, (size.y - 16) / DESIGN.y))
	panel.scale = Vector2.ONE * factor
	panel.position = (size - DESIGN * factor) / 2

func _draw_market() -> void:
	BoardSkin.draw_window(panel, Rect2(Vector2.ZERO, DESIGN))
	for i in range(state.get("rows", []).size()):
		var y := 68 + i * 78
		var ink: Color = [Color("ee996d"), Color("afa1ed"), Color("80d8ed")][i]
		panel.draw_style_box(MU._flat_box(Color("272019"), Color("634729"), 1, 4), Rect2(18, y, 764, 70))
		var center := Vector2(58, y + 35)
		for radius in [24, 20]:
			panel.draw_arc(center, radius, 0, TAU, 48, Color(ink, 0.65), 1, true)
		for x in [177, 365, 556]:
			panel.draw_line(Vector2(x, y + 13), Vector2(x, y + 57), Color("665032"))
		panel.draw_rect(Rect2(95, y + 54, 66, 3), Color("59462d"))
		panel.draw_rect(Rect2(95, y + 54, 66 * minf(1, float(state.rows[i].held) / state.capacity), 3), ink)

func _label(value: String, x: int, y: int, px: int, ink: Color, width: int) -> void:
	var l := Label.new()
	l.text = value
	l.position = Vector2(x, y)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", ink)
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.size.x = width
	panel.add_child(l)

func _button(key: String, title: String, x: int, y: int, width: int, action: Callable, enabled := true) -> void:
	var b := Button.new()
	b.name = key
	b.text = title
	BoardSkin.chip(b, enabled and key.begins_with("Buy"))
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
	_label("商队贸易", 26, 11, 25, GOLD, 118)
	_label(s.get("market", ""), 159, 17, 18, MU.TEXT_MAIN, 108)
	_label("货舱   %d / %d" % [s.get("used", 0), s.get("capacity", 0)], 273, 18, 17, SOFT, 124)
	_label("金币   %d" % s.get("gold", 0), 416, 18, 17, GOLD, 209)
	_button("Refresh", "刷新", 632, 9, 86, GameApp.caravan_action)
	_button("Close", "×", 736, 9, 44, queue_free)
	if s.get("rows", []).is_empty():
		_label(s.msg, 280, 160, 20, SOFT, 450)
		return
	for i in range(s.rows.size()):
		var r: Dictionary = s.rows[i]
		var y := 68 + i * 78
		_label(str(r.name).right(1), 47, y + 19, 22, GOLD, 27)
		_label(r.name, 94, y + 5, 19, MU.TEXT_MAIN, 80)
		_label("在舱  %d" % r.held, 95, y + 31, 14, SOFT, 80)
		_label("买入价", 198, y + 8, 14, SOFT, 74)
		_label(str(r.buy), 198, y + 28, 21, GOLD, 80)
		_label("卖出价", 284, y + 8, 14, SOFT, 74)
		_label(str(r.sell), 284, y + 28, 21, MU.TEXT_MAIN, 80)
		_label("异地最高卖价", 389, y + 8, 14, SOFT, 160)
		_label("%s   %d" % [r.dest, r.best], 389, y + 29, 17, JADE if r.best > r.buy else SOFT, 164)
		var blocked := "满舱" if s.used >= s.capacity else ("金币不足" if s.gold < r.buy else "")
		_button("Buy%d" % i, blocked if blocked else "买入", 573, y + 13, 93, GameApp.caravan_action.bind("buy", s, r), not blocked)
		_button("Sell%d" % i, "卖出", 676, y + 13, 89, GameApp.caravan_action.bind("sell", s, r), r.held > 0)
	_label(s.msg if s.msg else "每次交易 1 件  ·  绿色报价高于本地买价，未扣传送费", 26, 313, 15, GOLD, 510)
	_label("%s    北京 0 点换价" % s.day, 552, 314, 14, SOFT, 224)
