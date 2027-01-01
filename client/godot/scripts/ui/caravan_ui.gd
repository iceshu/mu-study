extends Control

const BoardSkin = preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")
const DESIGN := Vector2(800, 364)
const GOLD := Color("ffcf79")
const SOFT := Color("cbb89a")
const JADE := Color("88dfb3")
var panel := Control.new()
var state := {}
var showing_season := false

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
	if showing_season:
		for i in 3:
			var fill: Color = [Color("49331b"), Color("302a23"), Color("292119")][i]
			panel.draw_style_box(MU._flat_box(fill, Color("79572d"), 1, 4), Rect2(22, 99 + i * 53, 756, 47))
		return
	for i in range(state.get("rows", []).size()):
		var y := 68 + i * 78
		var ink: Color = [Color("ee996d"), Color("afa1ed"), Color("80d8ed")][i]
		panel.draw_style_box(MU._flat_box(Color("272019"), Color("634729"), 1, 4), Rect2(18, y, 764, 70))
		var center := Vector2(58, y + 35)
		for radius in [24, 20]:
			panel.draw_arc(center, radius, 0, TAU, 48, Color(ink, 0.65), 1, true)
		for x in [177, 378, 556]:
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

func _toggle_season() -> void:
	showing_season = not showing_season
	refresh(state)
	if showing_season:
		GameApp.caravan_action()

func _season(s: Dictionary) -> void:
	var board: Dictionary = s.season if s.get("season") is Dictionary else {"msg": "商队赛季暂未开放" if s.has("day") else s.get("msg", "正在查询…")}
	_label("商队赛季", 26, 11, 25, GOLD, 125)
	_label(board.get("month", ""), 165, 15, 20, MU.TEXT_MAIN, 110)
	_label("北京月结  ·  前三名邮件发奖", 284, 18, 16, SOFT, 238)
	_button("Back", "返回商队", 522, 9, 100, _toggle_season)
	var columns := [52, 173, 417, 619]
	var widths := [96, 225, 188, 151]
	for j in 4:
		_label(["名次", "勇者", "净利润", "奖励金币"][j], columns[j], 64, 16, SOFT, widths[j])
	for i in 3:
		var row: Dictionary = board.top[i] if i < board.get("top", []).size() else {}
		var values := ["第 %d 名" % (i+1), row.get("name", "—" if board.has("msg") else "虚位以待"), "%d" % row.profit if row else "—", "%d" % board.gold[i] if board.has("gold") else "—"]
		for j in 4:
			_label(values[j], columns[j], 108 + 53*i, 19, GOLD if i == 0 or j == 3 else MU.TEXT_MAIN, widths[j])
	var me: Dictionary = board.get("me", {})
	var place: String = "第 %d 名" % me.rank if me.get("rank", 0) else "未上榜"
	_label(board.get("msg", "我的净利润   %d 金币      ·      %s" % [me.get("profit", 0), place]), 52, 265, 20, JADE, 700)
	_label("售出时按先进先出扣除买价，盈亏相抵  ·  不扣传送费  ·  净利润为正才上榜", 52, 313, 16, SOFT, 710)

func _margin(prefix: String, delta: int, x: int, y: int, width: int) -> void:
	var ink := JADE if delta > 0 else (Color("ff997e") if delta < 0 else SOFT)
	var amount := "%+d" % delta if delta != 0 else "持平"
	_label(prefix + amount, x, y, 16, ink, width)

func refresh(s: Dictionary) -> void:
	state = s
	for child in panel.get_children():
		panel.remove_child(child)
		child.queue_free()
	panel.queue_redraw()
	_button("Refresh", "刷新", 632, 9, 86, GameApp.caravan_action)
	_button("Close", "×", 736, 9, 44, queue_free)
	if showing_season:
		_season(s)
		return
	_button("Season", "赛季榜", 537, 9, 85, _toggle_season)
	_label("商队贸易", 26, 11, 25, GOLD, 118)
	_label(s.get("market", ""), 145, 17, 17, MU.TEXT_MAIN, 90)
	_label("货舱   %d / %d" % [s.get("used", 0), s.get("capacity", 0)], 236, 18, 16, SOFT, 110)
	_label("金币   %d" % s.get("gold", 0), 350, 18, 16, GOLD, 180)
	if s.get("rows", []).is_empty():
		_label(s.msg, 280, 160, 20, SOFT, 450)
		return
	for i in range(s.rows.size()):
		var r: Dictionary = s.rows[i]
		var y := 68 + i * 78
		_label(str(r.name).right(1), 47, y + 19, 22, GOLD, 27)
		_label(r.name, 94, y + 5, 19, MU.TEXT_MAIN, 80)
		_label("在舱  %d" % r.held, 95, y + 31, 14, SOFT, 80)
		_label("买 %d" % r.buy, 190, y + 7, 17, GOLD, 90)
		_label("卖 %d" % r.sell, 283, y + 7, 17, MU.TEXT_MAIN, 92)
		if r.held == 0:
			_margin("本地转卖  ", r.sell - r.buy, 190, y + 36, 182)
		elif r.has("nextCost"):
			_margin("下件本地卖  ", r.sell - r.nextCost, 190, y + 36, 182)
		else:
			_label("下件成本未知", 190, y + 36, 16, SOFT, 182)
		_label("%s 卖 %d" % [r.dest, r.best], 391, y + 7, 16, MU.TEXT_MAIN, 164)
		_margin("新购转卖  ", r.best - r.buy, 391, y + 36, 164)
		var blocked := "满舱" if s.used >= s.capacity else ("金币不足" if s.gold < r.buy else "")
		_button("Buy%d" % i, blocked if blocked else "买入", 573, y + 13, 93, GameApp.caravan_action.bind("buy", s, r), not blocked)
		_button("Sell%d" % i, "卖出", 676, y + 13, 89, GameApp.caravan_action.bind("sell", s, r), r.held > 0)
	_label(s.msg if s.msg else "每次交易 1 件  ·  右栏按今日异地最高卖价估算", 26, 300, 15, GOLD, 510)
	_label("%s  ·  北京 0 点换价" % s.day, 544, 300, 14, SOFT, 236)
	_label("盈亏未扣传送费，请预留路费  ·  跨日可能亏损，到站先刷新  ·  同种货物先买先卖", 26, 325, 15, SOFT, 750)
