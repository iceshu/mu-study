extends ColorRect

const GOLD := Color("f5ce82")
const DIM := Color("b5a790")
const JADE := Color("81e6c4")
const BLUE := Color("84c9ff")
const INK := Color("161519")
const EDGE := Color("765a32")
var board: Control
var quote := {}
var selected := {}
var blue := false
var page := 0
var shop_page := 0
var pending := {}
var waiting := false

func _ready() -> void:
	name = "SalvageUI"
	z_index = 100
	color = Color(0.015, 0.013, 0.02, 0.86)
	board = Control.new()
	add_child(board)
	board.size = Vector2(756, 354)
	get_viewport().size_changed.connect(_center)
	_center()
	GameApp.salvage_result.connect(_receive)
	_render()
	GameApp.send_salvage({"action":"view"})

func _center() -> void:
	size = get_viewport_rect().size
	board.scale = Vector2.ONE * minf(1, minf(size.x / 764, size.y / 362))
	board.position = ((size - board.size * board.scale) / 2).floor()

func _receive(data: Dictionary) -> void:
	quote = data
	waiting = false
	selected.clear()
	pending.clear()
	blue = false
	page = 0
	_render()

func _style(bg: Color, edge: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(1)
	s.set_corner_radius_all(4)
	return s

func _box(rect: Rect2, bg: Color, edge: Color) -> Panel:
	var p := Panel.new()
	board.add_child(p)
	p.position = rect.position
	p.size = rect.size
	p.add_theme_stylebox_override("panel", _style(bg, edge))
	return p

func _label(txt: String, x: int, y: int, w: int, tint := GOLD, fs := 16) -> void:
	var l := Label.new()
	board.add_child(l)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.text = txt
	l.clip_text = true
	l.position = Vector2(x, y)
	l.size = Vector2(w, 26)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", MuTheme.title_font() if fs >= 19 else MuTheme.body_font())
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", tint)

func _button(id: String, text: String, x: int, y: int, w: int, cb: Callable, active := false) -> Button:
	var b := Button.new()
	b.name = id
	board.add_child(b)
	b.position = Vector2(x, y)
	b.size = Vector2(w, 44)
	b.text = text
	b.add_theme_font_override("font", MuTheme.body_font())
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_color_override("font_color", GOLD if active else Color("e2d8c5"))
	b.add_theme_stylebox_override("normal", _style(Color("50341c") if active else Color("222127"), GOLD if active else EDGE))
	b.add_theme_stylebox_override("hover", _style(Color("443224"), GOLD))
	b.add_theme_stylebox_override("pressed", _style(EDGE, GOLD))
	b.add_theme_stylebox_override("disabled", _style(INK, Color("433933")))
	b.pressed.connect(cb)
	return b

func _icon(tpl: int, x: int, y: int) -> void:
	var tex: Texture2D = get_parent().item_detail.texture(tpl)
	if not tex:
		_label("◆", x + 7, y + 4, 30, GOLD, 21)
		return
	var art := TextureRect.new()
	board.add_child(art)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.texture = tex
	art.position = Vector2(x, y)
	art.size = Vector2(36, 36)

func _toggle(p: Dictionary) -> void:
	if not selected.erase(int(p.slot)):
		selected[int(p.slot)] = int(p["yield"])
	_render()

func _select_all() -> void:
	var eligible := {}
	for p in quote.pieces:
		if (blue or p.level < 7) and not GameApp.inventory.locked({"tplId": p.tpl}):
			eligible[int(p.slot)] = int(p["yield"])
	selected = {} if selected.size() == eligible.size() else eligible
	_render()

func _switch_blue() -> void:
	blue = not blue
	selected.clear()
	_render()

func _ask(request: Dictionary) -> void:
	pending = request
	_render()

func _submit() -> void:
	if waiting or pending.is_empty(): return
	waiting = true
	pending.token = quote.token
	GameApp.send_salvage(pending.duplicate(true))
	pending.clear()
	_render()

func _render() -> void:
	for child in board.get_children():
		board.remove_child(child)
		child.queue_free()
	_box(Rect2(0, 0, 756, 354), Color("100f13"), GOLD)
	_box(Rect2(5, 5, 746, 344), INK, EDGE)
	_label("◆  装备分解", 23, 16, 180, GOLD, 23)
	_label("持有精华   %d" % quote.get("balance", 0), 510, 16, 170, JADE, 18)
	_button("Close", "关闭", 675, 8, 66, queue_free)
	if not quote.get("pieces") is Array:
		_label(str(quote.get("msg", "正在读取背包…")), 284, 156, 400)
		return
	var pieces: Array = quote.pieces
	var offers: Array = quote.shop
	var pages := maxi(1, ceili(pieces.size() / 4.0))
	var shops := maxi(1, ceili(offers.size() / 4.0))
	shop_page %= shops
	_button("All", "全选 / 清空", 18, 56, 121, _select_all)
	_button("Blue", "蓝装  ·  " + ("开启" if blue else "保护"), 147, 56, 130, _switch_blue, blue)
	_button("Page", "翻页   %d / %d" % [page + 1, pages], 285, 56, 126, func():
		page = (page + 1) % pages
		_render()).disabled = pages == 1
	_label("精华商店", 442, 65, 132, GOLD, 19)
	if shops > 1:
		_button("ShopPage", "翻页 %d/%d" % [shop_page+1, shops], 620, 56, 115, func():
			shop_page += 1
			_render())
	else:
		_label("每次兑换 1 件", 620, 65, 118, DIM, 14)
	_box(Rect2(425, 57, 1, 226), EDGE, EDGE)
	if pieces.is_empty():
		_label("暂无可分解的装备", 133, 174, 250, DIM)
	for i in range(4):
		var y := 105 + i * 46
		if page * 4 + i < pieces.size():
			var p: Dictionary = pieces[page * 4 + i]
			var chosen := selected.has(int(p.slot))
			var locked: bool = p.level >= 7 and not blue
			var favorite: bool = GameApp.inventory.locked({"tplId": p.tpl})
			_button("Slot%d" % p.slot, "", 18, y, 393, _toggle.bind(p), chosen).disabled = locked or favorite
			_label("◆" if chosen else "◇", 29, y+9, 25, GOLD if chosen else DIM)
			_icon(p.tpl, 55, y+4)
			_label(("★ " if favorite else "") + "%s  +%d" % [ServerRules.item_name(p.tpl), p.level], 101, y+9, 202, BLUE if p.level >= 7 else Color("f3ecdc"))
			_label("保护中" if locked else "+%d 精华" % p["yield"], 321, y+9, 86, DIM if locked else JADE)
		if shop_page * 4 + i < offers.size():
			var o: Dictionary = offers[shop_page * 4 + i]
			_box(Rect2(440, y, 296, 44), Color("1d1c21"), Color("403632"))
			_icon(o.tpl, 447, y+4)
			_label(ServerRules.item_name(o.tpl), 491, y+9, 110, Color("f3ecdc"))
			_button("Buy%d" % o.tpl, "%d  兑换" % o.cost, 618, y, 118, _ask.bind({"action":"buy", "tpl":int(o.tpl)}), true).disabled = quote.balance < o.cost
	var total := 0
	for amount in selected.values(): total += int(amount)
	var status := str(quote.get("msg", ""))
	if status.is_empty() or not selected.is_empty():
		status = "已保护 %d 件 · 卓越、幸运、特殊属性、翅膀及 +10 以上" % quote.protected
	_label(status, 20, 302, 424, DIM if quote.ok else Color.SALMON, 14)
	_button("Break", "分解 %d 件    ›    +%d 精华" % [selected.size(), total], 449, 294, 287, _ask.bind({"action":"break", "slots":selected.keys(), "blue":blue}), true).disabled = selected.is_empty()
	if waiting or not pending.is_empty():
		_box(Rect2(0,0,756,354), Color(0,0,0,0.75), EDGE)
		_box(Rect2(155,94,446,166), INK, GOLD)
		if waiting:
			_label("正在处理…", 334, 125, 200)
			_button("Exit", "关闭", 293, 185, 170, queue_free)
			return
		var title := "分解 %d 件装备，获得 %d 精华？" % [selected.size(), total]
		if pending.action == "buy":
			for o in offers:
				if o.tpl == pending.tpl:
					title = "消耗 %d 精华，兑换 %s？" % [o.cost, ServerRules.item_name(o.tpl)]
		_label(title, 188, 116, 401, GOLD, 19)
		var warning := "操作不可撤销，请核对后确认。"
		if pending.action == "break" and blue:
			warning = "已解除蓝装保护，分解后无法恢复。"
		_label(warning, 188, 151, 400, DIM)
		_button("Cancel", "取消", 188, 194, 170, _ask.bind({}))
		_button("Confirm", "确认", 397, 194, 170, _submit, true)
