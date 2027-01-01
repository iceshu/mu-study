extends Control

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const GOLD := Color("f4cb77")
const IVORY := Color("ffefd0")
const MUTED := Color("c5ae87")
const TIERS := ["", "青铜", "白银", "黄金"]
const METAL := [GOLD, Color("efa16d"), Color("cbe6ff"), GOLD]
var state: Dictionary
var panel := Panel.new()
var strip := Panel.new()
var season_tab := Button.new()
var board := Panel.new()
var month := Label.new()
var personal := Label.new()
var rows: Array[Label] = []
var reload_board := Button.new()
var refresh := Button.new()
var accept := Button.new()
var title := Label.new()
var route := Label.new()
var rules := Label.new()
var reward := Label.new()
var note := Label.new()
var status := Label.new()
var guide := Label.new()
var health := ColorRect.new()
var bearing := Polygon2D.new()

func _label(parent: Panel, label: Label, pos: Vector2, width: float, font_size: int, color: Color) -> void:
	parent.add_child(label)
	label.position = pos
	label.size = Vector2(width, 28)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)

func _line(parent: Panel, bar: ColorRect, pos: Vector2, span: Vector2, color: Color) -> void:
	parent.add_child(bar)
	bar.position = pos
	bar.size = span
	bar.color = color
	bar.mouse_filter = MOUSE_FILTER_IGNORE

func _ready() -> void:
	name = "Escort"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 17
	for box in [panel, strip]:
		add_child(box)
		box.add_theme_stylebox_override("panel", PanelSkin.frame())
		box.hide()
	panel.size = Vector2(476, 286)
	_label(panel, title, Vector2(38, 14), 400, 22, GOLD)
	_line(panel, ColorRect.new(), Vector2(22, 52), Vector2(432, 1), Color("806334"))
	_label(panel, route, Vector2(8, 62), 460, 17, IVORY)
	_label(panel, rules, Vector2(8, 93), 460, 14, MUTED)
	_line(panel, ColorRect.new(), Vector2(22, 132), Vector2(432, 40), Color("392b1c"))
	_label(panel, reward, Vector2(8, 138), 460, 16, GOLD)
	_label(panel, note, Vector2(8, 182), 460, 14, IVORY)
	var close := Button.new()
	for b in [close, refresh, accept]:
		panel.add_child(b)
		PanelSkin.chip(b, b == accept)
	close.position = Vector2(426, 5)
	close.text = "×"
	close.pressed.connect(func(): panel.hide(); set_process(false))
	refresh.position = Vector2(22, 222)
	accept.position = Vector2(246, 222)
	refresh.size = Vector2(208, 46)
	accept.size = refresh.size
	refresh.pressed.connect(func(): GameApp.escort_action("refresh"))
	accept.pressed.connect(func(): GameApp.escort_action("accept"))
	_build_board()
	strip.size = Vector2(300, 68)
	strip.mouse_filter = MOUSE_FILTER_IGNORE
	_label(strip, status, Vector2(6, 1), 288, 15, GOLD)
	_line(strip, ColorRect.new(), Vector2(14, 30), Vector2(272, 6), Color("4d2721"))
	_line(strip, health, Vector2(14, 30), Vector2(272, 6), Color("83d699"))
	_label(strip, guide, Vector2(35, 37), 256, 14, IVORY)
	strip.add_child(bearing)
	bearing.position = Vector2(24, 51)
	bearing.polygon = PackedVector2Array([Vector2(10, 0), Vector2(-8, -7), Vector2(-4, 0), Vector2(-8, 7)])
	bearing.color = GOLD
	GameApp.escort_changed.connect(_update)
	set_process(false)

func _build_board() -> void:
	panel.add_child(season_tab)
	PanelSkin.chip(season_tab, true)
	season_tab.text = "赛季榜"
	season_tab.position = Vector2(10, 5)
	season_tab.size = Vector2(90, 44)
	season_tab.pressed.connect(func(): panel.hide(); board.show(); _show_board())
	add_child(board)
	board.hide()
	board.size = Vector2(516, 342)
	board.add_theme_stylebox_override("panel", PanelSkin.frame())
	_label(board, month, Vector2(8, 12), 500, 22, GOLD)
	var hint := Label.new()
	_label(board, hint, Vector2(8, 44), 500, 14, MUTED)
	hint.text = "镖主送达一次计一次，协护不计  ·  北京时间每月结算，邮件发奖"
	var left := [22, 82, 246, 356]
	var widths := [60, 164, 110, 130]
	for col in 4:
		var header := Label.new()
		_label(board, header, Vector2(left[col], 76), widths[col], 15, GOLD)
		header.text = ["名次", "镖主", "送达次数", "奖励金币"][col]
	for i in 3:
		var y := 108 + 38*i
		_line(board, ColorRect.new(), Vector2(20, y), Vector2(476, 35), Color("392b1c") if i == 0 else Color("211d19"))
		for col in 4:
			var cell := Label.new()
			_label(board, cell, Vector2(left[col], y+3), widths[col], 16, GOLD if col == 3 or i == 0 else IVORY)
			cell.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			rows.append(cell)
	_label(board, personal, Vector2(8, 232), 500, 17, GOLD)
	var back := Button.new()
	for btn in [back, reload_board]:
		board.add_child(btn)
		PanelSkin.chip(btn, btn == reload_board)
		btn.size = Vector2(228, 46)
	back.position = Vector2(20, 276)
	back.text = "返回押镖"
	back.pressed.connect(func(): board.hide(); panel.show())
	reload_board.position = Vector2(268, 276)
	reload_board.text = "刷新榜单"
	reload_board.pressed.connect(func(): GameApp.escort_action("info"))

func _show_board() -> void:
	var s: Dictionary = state.season
	month.text = "押镖赛季   ·   " + s.get("month", "排行榜")
	var me: Dictionary = s.get("me", {})
	personal.text = s.get("msg", "我的送达  %d 次     ·     %s" % [me.get("count", 0), "第 %d 名" % me.rank if me.get("rank", 0) else "未上榜"])
	for i in 3:
		var row: Dictionary = s.top[i] if i < s.get("top", []).size() else {}
		rows[i*4].text = str(i+1)
		rows[i*4+1].text = row.get("name", "虚位以待" if not s.has("msg") else "—")
		rows[i*4+2].text = "%d" % row.count if row else "—"
		rows[i*4+3].text = "%d" % s.gold[i] if s.has("gold") else "—"

func _update(data: Dictionary) -> void:
	state = data
	strip.visible = data.active
	season_tab.visible = data.get("season") is Dictionary
	board.visible = board.visible and season_tab.visible and not data.active and not data.get("settled", false)
	if board.visible:
		_show_board()
	panel.visible = not data.active and not board.visible
	set_process(true)
	var tier := int(data.tier)
	if data.active:
		status.text = "%s镖车  %d/%d    路程 %d%%    %ds" % [TIERS[tier], data.hp, data.maxHp, 100.0 * data.step / data.total, data.seconds]
		health.size.x = 272.0 * data.hp / data.maxHp
		health.color = Color("ff7354") if data.enemies > 0 else Color("83d699")
	elif data.get("settled", false):
		panel.size.y = 190
		title.text = "商队押镖   ·   结算"
		title.add_theme_color_override("font_color", GOLD)
		route.text = "今日剩余  %d  次" % data.left
		rules.text = "返回勇者酒馆可再次接镖"
		reward.text = data.msg
		note.text = ""
		refresh.hide()
		accept.hide()
	else:
		panel.size.y = 286
		refresh.show()
		accept.show()
		title.text = "商队押镖   ·   %s镖车" % TIERS[tier]
		title.add_theme_color_override("font_color", METAL[tier])
		route.text = "勇者酒馆  →  南部驿站  (%d, %d)" % [data.destX, data.destY]
		rules.text = "路线：酒馆出发 → 南部驿站 · %d 格内护车 · 劫匪 %d 波 · %d 秒" % [data.radius, data.waves, data.seconds]
		reward.text = "奖励预览（满耐久）  ·  金币 %d   经验 %d   祝福宝石 ×%d" % [data.gold*tier, data.exp*tier, 2*tier]
		note.text = data.msg if data.msg != "" else "耐久越高奖励越多；同队全程协护可获半奖 · 今日剩余 %d/%d 次" % [data.left, data.get("cap", data.left)]
		refresh.text = "已达最高品质" if tier == 3 else "刷新升品  ·  %d 金币" % data.fee
		refresh.disabled = tier == 3 or data.left == 0
		accept.text = "接镖出发  ·  今日余 %d 次" % data.left
		accept.disabled = data.left == 0
	_process(0)

func _process(_delta: float) -> void:
	board.position = ((size - board.size) / 2).round()
	panel.position = ((size - panel.size) / 2).round()
	if not strip.visible:
		return
	strip.position = Vector2(roundf((size.x - strip.size.x) / 2), 106 if GameApp.treasure.get("stage", 0) > 0 else 56)
	var world: Node = get_parent()._map_world()
	var here: Vector2i = world._me.tile if world and is_instance_valid(world._me) else GameApp.my_pos
	var delta := Vector2i(int(state.x), int(state.y)) - here
	var distance := maxi(absi(delta.x), absi(delta.y))
	var direction := Vector2(delta)
	var cam := get_viewport().get_camera_3d()
	if cam:
		var local := cam.global_basis.inverse() * Vector3(delta.x, 0, delta.y)
		direction = Vector2(local.x, -local.y)
	bearing.rotation = direction.angle()
	bearing.visible = distance > 0
	var action := "跟随" if distance <= state.radius else "离队停驶"
	if state.enemies > 0:
		action = "伏击 %d/%d 波 · 余 %d 人" % [state.wave, state.waves, state.enemies]
	guide.text = state.msg if state.msg != "" else "距车 %d 格    %s" % [distance, action]
