extends Control

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const GOLD := Color("f4cb77")
const IVORY := Color("ffefd0")
const MUTED := Color("c5ae87")
const ALERT := Color("ff886c")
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
var daily := Label.new()
var estimate := Label.new()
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
	panel.size = Vector2(476, 316)
	_label(panel, title, Vector2(38, 14), 400, 22, GOLD)
	_line(panel, ColorRect.new(), Vector2(22, 52), Vector2(432, 1), Color("806334"))
	_label(panel, route, Vector2(8, 62), 460, 17, IVORY)
	_label(panel, rules, Vector2(8, 93), 460, 14, MUTED)
	_line(panel, ColorRect.new(), Vector2(22, 132), Vector2(432, 40), Color("392b1c"))
	_label(panel, reward, Vector2(8, 138), 460, 16, GOLD)
	_label(panel, note, Vector2(8, 177), 460, 14, IVORY)
	_label(panel, daily, Vector2(8, 207), 460, 14, MUTED)
	var close := Button.new()
	for b in [close, refresh, accept]:
		panel.add_child(b)
		PanelSkin.chip(b, b == accept)
	close.position = Vector2(426, 5)
	close.text = "×"
	close.pressed.connect(func(): panel.hide(); set_process(false))
	refresh.position = Vector2(22, 250)
	accept.position = Vector2(246, 250)
	refresh.size = Vector2(208, 46)
	accept.size = refresh.size
	refresh.pressed.connect(func(): GameApp.escort_action("refresh"))
	accept.pressed.connect(func(): GameApp.escort_action("accept"))
	_build_board()
	strip.size = Vector2(352, 92)
	strip.mouse_filter = MOUSE_FILTER_IGNORE
	_label(strip, status, Vector2(6, 1), 340, 15, GOLD)
	_line(strip, ColorRect.new(), Vector2(40, 29), Vector2(272, 6), Color("4d2721"))
	_line(strip, health, Vector2(40, 29), Vector2(272, 6), Color("83d699"))
	_label(strip, estimate, Vector2(6, 35), 340, 14, MUTED)
	_label(strip, guide, Vector2(35, 59), 308, 15, IVORY)
	strip.add_child(bearing)
	bearing.position = Vector2(24, 73)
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

# Match escortReward: floor each owner reward separately, minimum one.
func _payout(full: int, hp: int, maximum: int) -> int:
	@warning_ignore("integer_division")
	return maxi(1, full * hp / maximum)

func _update_trip(tier: int) -> void:
	var maximum := int(state.get("maxHp", 0))
	var hp := clampi(int(state.get("hp", 0)), 0, maximum)
	var fraction := float(hp) / maxi(1, maximum)
	var total := int(state.get("total", 0))
	var remaining := maxi(0, total - int(state.get("step", 0)))
	var seconds := int(state.get("seconds", -1))
	var progress := "%d%% · 余 %d 格" % [100.0 * (total - remaining) / total, remaining] if total > 0 else "路程未知"
	var clock := "%d 秒" % seconds if seconds >= 0 else "—"
	# The cart advances at most one tile per second, even without ambushes.
	var urgent := seconds >= 0 and seconds <= remaining + 10
	status.text = "%s镖车  %d/%d   %s   %s%s" % [TIERS[tier], hp, maximum, progress, "抓紧！" if urgent else "", clock]
	status.add_theme_color_override("font_color", ALERT if urgent else GOLD)
	health.size.x = 272.0 * fraction
	health.color = ALERT if state.get("enemies", 0) > 0 or fraction <= 0.3 else Color("83d699")
	estimate.text = "耐久越低奖励越少 · 车毁无奖"
	if maximum > 0 and hp > 0 and state.has("gold") and state.has("exp"):
		var full_gold := int(state.gold) * tier
		var gold := _payout(full_gold, hp, maximum)
		var xp := _payout(int(state.exp) * tier, hp, maximum)
		var gems := _payout(2 * tier, hp, maximum)
		estimate.text = "耐久预估 · 金币 %d/%d  经验 %d  祝福 ×%d" % [gold, full_gold, xp, gems]
	elif maximum > 0 and hp == 0:
		estimate.text = "镖车已毁 · 无奖励"

func _update(data: Dictionary) -> void:
	state = data
	strip.visible = data.active
	season_tab.visible = data.get("season") is Dictionary
	board.visible = board.visible and season_tab.visible and not data.active and not data.get("settled", false)
	if board.visible:
		_show_board()
	panel.visible = not data.active and not board.visible
	set_process(true)
	var tier := clampi(int(data.get("tier", 1)), 1, 3)
	if data.active:
		_update_trip(tier)
		_process(0)
		return
	var left := int(data.get("left", 0))
	var attempts := "%d/%d" % [left, data.cap] if data.has("cap") else str(left)
	daily.text = "今日剩余 %s 次   ·   北京时间每日 00:00 重置" % attempts
	if data.get("settled", false):
		panel.size.y = 250
		title.text = "商队押镖   ·   结算"
		title.add_theme_color_override("font_color", GOLD)
		route.text = "返回勇者酒馆可再次接镖" if left > 0 else "今日次数已用完 · 明日再来"
		rules.text = "送达自动发奖，无需手动领取"
		reward.text = data.get("msg", "")
		note.text = ""
		refresh.hide()
		accept.hide()
	else:
		panel.size.y = 316
		refresh.show()
		accept.show()
		title.text = "商队押镖   ·   %s镖车" % TIERS[tier]
		title.add_theme_color_override("font_color", METAL[tier])
		route.text = "勇者酒馆  →  南部驿站  (%d, %d)" % [data.destX, data.destY]
		rules.text = "接镖后紧跟镖车 · %d 格内护车 · 劫匪 %d 波 · 限时 %d 秒" % [data.radius, data.waves, data.seconds]
		reward.text = "奖励预览（满耐久）  ·  金币 %d   经验 %d   祝福宝石 ×%d" % [data.gold*tier, data.exp*tier, 2*tier]
		note.text = data.get("msg", "")
		if note.text.is_empty():
			note.text = "耐久越低奖励越少 · 车毁无奖 · 同队全程协护可获半奖"
		refresh.text = "已达最高品质" if tier == 3 else "刷新升品  ·  %d 金币" % data.fee
		refresh.disabled = tier == 3 or left <= 0
		accept.text = "接镖出发" if left > 0 else "次数已用完 · 明日再来"
		accept.disabled = left <= 0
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
	var radius := int(state.radius)
	var away := distance > radius
	var attacked: bool = state.get("enemies", 0) > 0
	var step := int(state.get("step", 0))
	var arrived: bool = state.get("total", 0) > 0 and step >= state.total
	var action := "出发 · 跟紧镖车" if step == 0 else "跟车前往南部驿站"
	if attacked:
		action = "%s伏击 %d/%d 波 · 击退 %d 人" % ["速回！" if away else "", state.get("wave", 0), state.get("waves", 0), state.enemies]
	elif away:
		action = "停驶 · 快回车旁 %d 格内" % radius
	elif arrived:
		action = "留在车旁 · 到站自动领奖"
	elif state.get("waves", 0) > 0 and state.get("wave", 0) >= state.waves:
		action = "护送到站 · 自动领奖"
	guide.text = "距车 %d 格  ·  %s" % [distance, action]
	var message := str(state.get("msg", ""))
	if not message.is_empty():
		guide.text = "背包已满 · 腾出空位后留在车旁领奖" if message == "背包已满" else message
	guide.add_theme_color_override("font_color", ALERT if away or attacked or not message.is_empty() else IVORY)
