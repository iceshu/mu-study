extends Control

const DESIGN := Vector2(800, 398)
const GOLD := Color("f1c573")
const SOFT := Color("c4b499")
const JADE := Color("8be2bd")
const EDGE := Color("76552b")
var panel := Control.new()
# Canvas draw commands need the texture to stay alive after _draw_board returns.
var icons := {}

func _ready() -> void:
	name = "BlackMarketUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	panel.size = DESIGN
	panel.draw.connect(_draw_board)
	add_child(panel)
	resized.connect(_fit)
	_fit()
	GameApp.blackmarket_changed.connect(refresh)
	refresh()
	GameApp.request_blackmarket()

func _fit() -> void:
	var factor := minf(1.45, minf((size.x - 16) / DESIGN.x, (size.y - 16) / DESIGN.y))
	panel.scale = Vector2.ONE * factor
	panel.position = (size - DESIGN * factor) / 2

func _draw_board() -> void:
	panel.draw_style_box(MuTheme._flat_box(Color("101013"), GOLD, 2, 8), Rect2(Vector2.ZERO, DESIGN))
	var s: Dictionary = GameApp.blackmarket
	if s.is_empty(): return
	for i in 3:
		var o: Dictionary = s.offers[i]
		var x := 148 + i * 252
		panel.draw_style_box(MuTheme._flat_box(Color("211d1b"), EDGE, 1, 6), Rect2(x - 120, 64, 240, 286))
		panel.draw_rect(Rect2(x - 119, 65, 238, 3), GOLD if o.bought < o.stock else EDGE)
		var diamond := PackedVector2Array([Vector2(x, 71), Vector2(x+44,115), Vector2(x,159), Vector2(x-44,115), Vector2(x,71)])
		panel.draw_colored_polygon(diamond, Color("121114"))
		panel.draw_polyline(diamond, EDGE, 1.5, true)
		var path: String = "res://assets/ui/icons/item_%d.png" % o.id
		if not icons.has(path) and ResourceLoader.exists(path):
			icons[path] = load(path)
		if icons.has(path):
			panel.draw_texture_rect(icons[path], Rect2(x-36, 79, 72, 72), false)
		panel.draw_rect(Rect2(x-98, 244, 196, 1), EDGE)

func _label(value: String, x: int, y: int, width: int, px: int, ink: Color) -> void:
	var l := Label.new()
	l.text = value
	l.position = Vector2(x,y)
	l.size.x = width
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", ink)
	panel.add_child(l)

func _button(title: String, x: int, y: int, width: int, key: String, callback: Callable, enabled := true) -> void:
	var b := Button.new()
	b.name = key
	b.text = title
	b.position = Vector2(x,y)
	b.size = Vector2(width,44)
	b.disabled = not enabled
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_stylebox_override("normal", MuTheme._flat_box(GOLD, Color("ffe2a7"), 1, 5))
	b.add_theme_color_override("font_color", Color("261809"))
	b.add_theme_stylebox_override("disabled", MuTheme._flat_box(Color("151414"), EDGE, 1, 5))
	b.add_theme_color_override("font_disabled_color", SOFT)
	b.pressed.connect(callback)
	panel.add_child(b)

func refresh() -> void:
	for child in panel.get_children():
		panel.remove_child(child)
		child.queue_free()
	panel.queue_redraw()
	_label("黑  市", 20, 10, 90, 26, GOLD)
	_label("北京时间每日 0 点换货并重置限购", 110, 8, 260, 15, GOLD)
	_label("刷新只同步报价和库存，不换货", 110, 31, 260, 14, SOFT)
	_button("刷新报价", 612, 10, 110, "info", GameApp.request_blackmarket)
	_button("×", 732, 10, 44, "close", queue_free)
	var s: Dictionary = GameApp.blackmarket
	if s.is_empty():
		_label("连接服务器后查看今日商品", 0, 166, 800, 18, SOFT)
		return
	_label("持有金币   %d" % s.gold, 372, 16, 238, 18, GOLD)
	for i in 3:
		var x := 28 + i * 252
		var o: Dictionary = s.offers[i]
		var left := int(o.stock - o.bought)
		_label("%d 折" % o.tenths, x+8, 80, 60, 18, JADE)
		_label(o.name, x, 158, 240, 20, Color("fff1d6"))
		_label("%d 金" % o.price, x, 185, 240, 22, GOLD)
		_label("原价 %d" % o.base, x+2, 217, 116, 14, SOFT)
		_label("省 %d 金" % (o.base - o.price), x+118, 217, 120, 14, JADE)
		_label("今日已购 %d/%d   ·   还可买 %d" % [o.bought, o.stock, left], x, 248, 240, 15, SOFT)
		var balance := int(s.gold - o.price)
		var hint := "买后剩 %d 金" % balance
		var title := "购买 × 1"
		var ink := JADE
		if left == 0:
			title = "今日已达上限"
			hint = "明日 0 点重置限购"
			ink = SOFT
		elif balance < 0:
			title = "金币不足"
			hint = "还差 %d 金" % -balance
			ink = Color("ffab88")
		_label(hint, x, 271, 240, 15, ink)
		_button(title, x+20, 296, 200, "buy_%d" % i, GameApp.request_blackmarket.bind("buy", s.day, o.id, o.price, o.bought), left > 0 and s.gold >= o.price)
	_label(s.msg if s.msg else "每个角色按商品独立限购", 28, 362, 360, 15, GOLD)
	var day := str(int(s.day))
	_label("报价日期   %s-%s-%s  ·  北京时间" % [day.left(4), day.substr(4, 2), day.right(2)], 412, 362, 360, 15, SOFT)
