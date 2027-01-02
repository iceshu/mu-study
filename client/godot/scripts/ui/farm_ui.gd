extends Control

const MU = preload("res://scripts/ui/mu_theme.gd")
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const DESIGN := Vector2(800, 368)
const LEAF := Color("98d799")
var panel := Control.new()
var tiles: Array[Button] = []
var actions: Array[String] = []
var harvest_all: Button
var harvest_queue: Array[int] = []
var harvest_total := 0
var starting_herbs := 0
var buy: Button
var seed: Button
var potion: Button
var food: Button
var visit: Button
var home: Button
var exchange: Button
var season_tab: Button
var refresh_board: Button
var season_open := false
var state := {}
var selected := 0
var stamp := 0
var clock := 0
var message := ""
var busy := false
var initial_peer := ""

func _ready() -> void:
	name = "FarmUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(panel)
	panel.size = DESIGN
	panel.draw.connect(_paint)
	resized.connect(_fit)
	_fit()
	var close := _button("✕", 739, 7, 44, queue_free)
	MU.apply_close_button(close)
	season_tab = _button("赛季榜", 391, 7, 85, _toggle_season)
	refresh_board = _button("刷新", 450, 255, 88, _reload)
	_button("住宅", 483, 7, 70, _housing).name = "Housing"
	home = _button("我的", 560, 7, 70, _request.bind("info", 0, ""))
	visit = _button("好友 ›", 637, 7, 91, _visit)
	for i in 12:
		var b := _button("", 19 + i % 4 * 134, 67 + floori(i / 4.0) * 83, 128, _tile.bind(i))
		b.size.y = 76
		b.draw.connect(_plot.bind(i))
		tiles.append(b)
		actions.append("")
	harvest_all = _button("", 339, 315, 209, _harvest_all)
	seed = _button("", 566, 67, 214, _cycle)
	buy = _button("", 566, 118, 214, _obtain)
	potion = _button("", 566, 211, 214, _request.bind("potion"))
	food = _button("", 566, 262, 214, _request.bind("food"))
	exchange = _button("", 566, 313, 214, _exchange)
	GameApp.farm_changed.connect(_reply)
	_request("info", 0, initial_peer)

func _toggle_season() -> void:
	season_open = not season_open
	_refresh()

func _reload() -> void:
	_request("info", 0, state.peer)

func _housing() -> void:
	var ui := preload("res://scripts/ui/housing_ui.gd").new()
	panel.hide()
	ui.tree_exiting.connect(_return_home)
	add_child(ui)

func _return_home() -> void:
	panel.show()
	_request("info")

func _fit() -> void:
	var factor := minf(1.5, minf((size.x - 16) / DESIGN.x, (size.y - 16) / DESIGN.y))
	panel.scale = Vector2.ONE * factor
	panel.position = (size - DESIGN * factor) * 0.5

func _button(caption: String, x: int, y: int, width: int, callback: Callable) -> Button:
	var b := Button.new()
	panel.add_child(b)
	PanelSkin.chip(b, true)
	b.add_theme_font_override("font", MU.body_font())
	b.add_theme_font_size_override("font_size", 16)
	b.text = caption
	b.position = Vector2(x, y)
	b.size = Vector2(width, 44)
	b.pressed.connect(callback)
	return b

func _visit() -> void:
	var names: Array = state.friends
	_request("info", 0, names[(names.find(state.peer) + 1) % names.size()])

func _exchange() -> void:
	_request("exchange", 0, state.peer)

# Seed 6 crosses the two rare parents rather than the next common pair.
func _first_parent() -> int:
	return 3 if selected == 5 else selected - 3

func _required_level() -> int:
	return selected - 1 if selected >= 3 else selected + 1

func _obtain() -> void:
	_request("breed" if selected >= 3 else "buy")

func _cycle() -> void:
	selected = (selected + 1) % state.crops.size()
	_refresh()

func _tile(i: int) -> void:
	# Expansion acts on the next free slot, not an existing plot.
	_request(actions[i], 0 if actions[i] == "expand" else i, state.peer)

# 1157 accepts one plot. Keep the in-flight index at the front until
# 1158 confirms it was cleared; never enqueue crops ripening mid-batch.
func _harvest_all() -> void:
	if busy or state.is_empty() or state.peer != "" or season_open: return
	for i in actions.size():
		if actions[i] == "harvest": harvest_queue.append(i)
	starting_herbs = int(state.herbs)
	harvest_total = harvest_queue.size()
	if harvest_total > 0: _request("harvest", harvest_queue[0])

func _request(action: String, index := 0, peer := "") -> void:
	if busy or action == "": return
	busy = true
	_refresh()
	GameApp.farm_action(action, peer, index, selected + 1)

func _reply(data: Dictionary) -> void:
	busy = false
	message = data.get("msg", "")
	state = data if data.has("plots") else {}
	stamp = Time.get_ticks_msec()
	clock = int(state.get("now", 0))
	if not harvest_queue.is_empty():
		var previous: int = harvest_queue.pop_front()
		if state.is_empty() or state.peer != "" or previous >= state.plots.size() or state.plots[previous].seed != 0:
			harvest_queue.clear()
			if message.is_empty(): message = "收获已暂停，请刷新田地"
		else:
			while not harvest_queue.is_empty() and _action(harvest_queue[0]) != "harvest":
				harvest_queue.pop_front()
				harvest_total -= 1
			if not harvest_queue.is_empty():
				_request("harvest", harvest_queue[0])
				return
			message = "已收获 %d 块 · 药草 +%d" % [harvest_total, int(state.herbs) - starting_herbs]
	_refresh()

func _process(_delta: float) -> void:
	if state.is_empty(): return
	var now := int(state.now) + floori((Time.get_ticks_msec() - stamp) / 1000.0)
	if now != clock:
		clock = now
		_refresh()

func _action(i: int) -> String:
	var own: bool = state.peer == ""
	if i >= state.plots.size():
		return "expand" if own and i == state.plots.size() else ""
	var p: Dictionary = state.plots[i]
	if p.seed == 0: return "plant" if own and state.level >= _required_level() and state.seeds[selected] > 0 else ""
	if p.ready > clock:
		if own: return "water" if not p.watered else ""
		return "help" if p.get("helper", "") == "" and state.get("helpLeft", 0) > 0 else ""
	if own: return "harvest"
	return "steal" if p.thief == "" and state.left > 0 else ""

func _net_yield(plot: Dictionary) -> int:
	return int(state.crops[int(plot.seed) - 1].yield) + int(plot.get("extra", 0)) - (1 if plot.thief != "" else 0)

func _plant_hint() -> String:
	if state.level < _required_level(): return "收获提升家园等级，或点「换种」"
	if selected >= 3:
		var a := _first_parent()
		if selected == 5:
			return "各耗 1 · 月星兰(%d) 炎星莲(%d) 花粉(%d)" % [state.seeds[a],state.seeds[a+1],state.pollen]
		return "各耗 1 粒 · %s (%d) + %s (%d)" % [state.crops[a].name,state.seeds[a],state.crops[a+1].name,state.seeds[a+1]]
	if state.seeds[selected] == 0:
		if selected == 0: return "每击杀 %d 只怪得 1 粒%s种子" % [state.drop, state.crops[0].name]
		return "购买种子或点「换种」选择其他作物"
	var empty := actions.count("plant")
	if empty: return "点空地种%s · 可种 %d 块" % [state.crops[selected].name, mini(empty, int(state.seeds[selected]))]
	if actions.has("harvest"): return "收获成熟作物，腾出空地再种植"
	if actions.has("water"): return "点「浇水」缩短生长期 · 每株一次"
	return "暂无空地，等待作物成熟后收获"

func _refresh() -> void:
	panel.queue_redraw()
	season_tab.visible = state.get("season") is Dictionary
	if not season_tab.visible: season_open = false
	season_tab.text = "返回田地" if season_open else "赛季榜"
	season_tab.disabled = busy
	refresh_board.visible = season_open
	refresh_board.disabled = busy
	panel.get_node("Housing").disabled = busy
	home.disabled = busy
	visit.disabled = busy or state.is_empty() or state.friends.is_empty()
	exchange.visible = state.has("exchangeCost")
	if exchange.visible:
		exchange.disabled = busy or state.friendship < state.exchangeCost
		exchange.text = "%d 友情点  ›  药草 ×%d" % [state.exchangeCost, state.exchangeHerbs]
		exchange.position.y = 313 if state.peer == "" else 262
	for b in [seed, buy, food, potion]:
		b.visible = not state.is_empty() and state.peer == ""
	for i in tiles.size():
		tiles[i].visible = not state.is_empty() and not season_open
		if state.is_empty(): continue
		actions[i] = _action(i)
		tiles[i].disabled = busy or actions[i] == ""
		tiles[i].queue_redraw()
	harvest_all.visible = not state.is_empty() and state.peer == "" and not season_open
	if harvest_all.visible:
		var mature := actions.count("harvest")
		harvest_all.disabled = busy or mature == 0
		var herbs := 0
		for i in state.plots.size():
			if actions[i] == "harvest": herbs += _net_yield(state.plots[i])
		harvest_all.text = "收获 %d 块 · 预计 +%d 药草" % [mature, herbs] if mature else "暂无成熟作物"
		if not harvest_queue.is_empty():
			harvest_all.text = "收获中 %d / %d" % [harvest_total - harvest_queue.size() + 1, harvest_total]
	if state.is_empty(): return
	var c: Dictionary = state.crops[selected]
	seed.text = "换种  ·  %s ×%d  ›" % [c.name, state.seeds[selected]]
	seed.disabled = busy
	if state.level < _required_level():
		buy.text = "家园 Lv.%d 解锁" % _required_level()
		buy.disabled = true
	elif selected >= 3:
		var a := _first_parent()
		var missing: bool = state.seeds[a] < 1 or state.seeds[a+1] < 1
		buy.text = "杂交 · 缺少亲本种子" if missing else "杂交稀有种子  ×%d" % (2 if state.doubleBreed else 1)
		if selected == 5 and state.pollen < 1:
			buy.text = "缺花粉 · 去住宅茶会"
			missing = true
		buy.disabled = busy or missing
	else:
		buy.text = "购买种子  /  %d 金币" % c.price if state.gold >= c.price else "购买还差 %d 金币" % (c.price - state.gold)
		buy.disabled = busy or state.gold < c.price
	potion.text = "调制药水  /  药草 %d" % state.potion
	potion.disabled = busy or state.herbs < state.potion
	food.text = "享用药膳  /  药草 %d" % state.food if state.until <= clock else "药膳生效中  %ds" % (state.until - clock)
	food.disabled = busy or state.herbs < state.food or state.until > clock

func _text(canvas: Control, x: int, y: int, text: String, px: int, color: Color, width := -1) -> void:
	canvas.draw_string(MU.body_font(), Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, width, px, color)

func _duration(seconds: int) -> String:
	var minutes := floori(seconds / 60.0)
	if minutes >= 60: return "%d:%02d:%02d" % [floori(minutes / 60.0), minutes % 60, seconds % 60]
	return "%02d:%02d" % [minutes, seconds % 60]

func _plot(i: int) -> void:
	if state.is_empty(): return
	var b := tiles[i]
	var caption := "待开垦"
	var hint := "—"
	var verb := ""
	var ink := MU.TEXT_MUTED
	var ratio := 0.0
	if i < state.plots.size():
		var p: Dictionary = state.plots[i]
		caption = "空地"
		hint = "休耕"
		if state.peer == "":
			hint = "种植 · " + state.crops[selected].name if actions[i] == "plant" else ("未解锁" if state.level < _required_level() else "缺少种子")
		ink = MU.GOLD_HI
		if p.seed > 0:
			var c: Dictionary = state.crops[int(p.seed) - 1]
			caption = c.name
			var left := maxi(0, int(p.ready) - clock)
			ratio = clampf(1.0 - float(left) / c.grow, 0.0, 1.0)
			ink = LEAF if left == 0 else Color("acd4ea")
			if left > 0:
				verb = "生长中"
				if actions[i] == "water": verb = "浇水"
				elif actions[i] == "help":
					verb = "帮浇"
					ink = LEAF
				elif p.get("helper", "") != "": verb = "已帮浇"
				elif state.peer == "": verb = "已浇水"
				elif state.has("helpLeft"): verb = "已达限"
				hint = "剩余 " + _duration(left)
			elif state.peer == "": hint = ("已被摘 · +%d" if p.thief != "" else "收获 · 药草 +%d") % _net_yield(p)
			else: hint = "偷摘 +1" if actions[i] == "steal" else "不可采摘"
	elif actions[i] == "expand":
		caption = "开垦"
		hint = "%d 金币" % state.expand
		ink = MU.GOLD_HI
	if verb != "":
		_text(b, 9, 24, caption, 16, MU.TEXT_MAIN, 60)
		_text(b, 72, 24, verb, 15, ink)
	else:
		_text(b, 10, 24, "%02d" % (i + 1), 13, MU.GOLD_DIM)
		_text(b, 46, 25, caption, 17, ink)
	if verb != "" or ratio > 0:
		b.draw_rect(Rect2(11, 35, 106, 5), Color("120f0d"))
		b.draw_rect(Rect2(11, 35, 106 * ratio, 5), ink)
	else:
		b.draw_line(Vector2(21, 37), Vector2(107, 37), MU.GOLD_DIM)
	b.draw_string(MU.body_font(), Vector2(5, 63), hint, HORIZONTAL_ALIGNMENT_CENTER, 118, 15, ink)

func _paint_season(s: Dictionary) -> void:
	_text(panel, 25, 88, "种植赛季   ·   " + s.get("month", ""), 21, MU.GOLD_HI)
	_text(panel, 314, 87, "北京时间每月结算 · 同分按角色 ID", 14, MU.TEXT_SUB)
	_text(panel, 35, 119, "名次     角色", 15, MU.GOLD_DIM)
	_text(panel, 279, 119, "收获次数", 15, MU.GOLD_DIM)
	_text(panel, 401, 119, "邮件奖励", 15, MU.GOLD_DIM)
	for i in 3:
		var y := 127 + i * 40
		var p: Dictionary = s.top[i] if i < s.get("top", []).size() else {}
		panel.draw_rect(Rect2(22, y, 516, 37), Color("42311c" if i == 0 else "27231e"))
		_text(panel, 35, y + 25, "%02d" % (i + 1), 18, MU.GOLD_HI)
		_text(panel, 82, y + 25, p.get("name", "虚位以待"), 17, MU.TEXT_MAIN, 185)
		_text(panel, 279, y + 25, "%d 次" % p.count if p.has("count") else "—", 17, LEAF)
		_text(panel, 401, y + 25, "%d 金币" % s.gold[i] if s.has("gold") else "—", 17, MU.GOLD_HI)
	var me: Dictionary = s.get("me", {})
	var rank := "我的排名   第 %d 名   ·   收获 %d 次" % [me.rank, me.count] if me.get("rank", 0) > 0 else "我的排名   暂未上榜"
	_text(panel, 25, 270, s.get("msg", rank), 17, LEAF, 415)
	_text(panel, 25, 296, "自家每收获一块成熟作物计 1 次，采摘好友作物不计。", 14, MU.TEXT_SUB)

func _paint() -> void:
	var rect := Rect2(Vector2.ZERO, DESIGN)
	PanelSkin.draw_window(panel, rect)
	MU.draw_gold_corners(panel, rect.grow(-4), 18)
	_text(panel, 21, 39, "家园种植", 25, MU.GOLD_HI)
	if state.is_empty():
		_text(panel, 300, 190, message, 18, MU.TEXT_SUB)
		return
	_text(panel, 143, 26, "Lv.%d   (%d/%d)     药草 %d" % [state.level, state.xp, state.goal, state.herbs], 15, MU.TEXT_MAIN, 240)
	_text(panel, 143, 47, "金币  %d" % state.gold, 15, MU.GOLD_HI, 130)
	if season_open: _paint_season(state.season)
	panel.draw_line(Vector2(556, 68), Vector2(556, 307), MU.GOLD_DIM)
	if state.peer == "":
		var c: Dictionary = state.crops[selected]
		_text(panel, 575, 191, "生长 %s  ·  药草 ×%d" % [_duration(int(c.grow)), c.yield], 15, MU.TEXT_SUB)
		if exchange.visible:
			_text(panel, 276, 47, "友情点 %d" % state.friendship, 15, LEAF, 110)
		else:
			_text(panel, 566, 340, "物魔倍率 +%d%%  /  %d 秒" % [state.bonus, state.seconds], 15, LEAF)
	else:
		_text(panel, 575, 91, state.peer, 22, MU.GOLD_HI, 200)
		_text(panel, 575, 122, "好友家园 · 今日可摘 %d 次" % state.left, 16, MU.TEXT_MAIN)
		if state.has("helpLimit"):
			var available := actions.count("help")
			var status := "点击「帮浇」地块 · %d 块" % available if available else "暂无可帮浇的作物"
			if state.helpLeft == 0: status = "今日帮浇次数已用完"
			_text(panel, 575, 157, "今日帮浇剩余 %d / %d 次" % [state.helpLeft, state.helpLimit], 16, LEAF if state.helpLeft else MU.TEXT_WARN)
			if not season_open: _text(panel, 571, 341, status, 16, LEAF if available else MU.GOLD_HI)
			_text(panel, 575, 185, "生长期 −%d%%  ·  友情点 +%d" % [state.helpWater, state.helpPoints], 15, MU.TEXT_SUB)
			panel.draw_line(Vector2(575, 203), Vector2(770, 203), MU.GOLD_DIM)
			_text(panel, 575, 239, "我的友情点    %d" % state.friendship, 19, MU.GOLD_HI, 200)
	var tip := message if message != "" else str(state.notice)
	if harvest_all.visible:
		_text(panel, 23, 333, _plant_hint(), 16, MU.GOLD_HI, 310)
		if tip == "": tip = "可浇水 %d 块 · 药膳 +%d%% / %ds" % [actions.count("water"), state.bonus, state.seconds]
		_text(panel, 23, 353, tip, 14, MU.TEXT_SUB, 310)
	else:
		if tip == "" and state.peer != "": tip = "每株限帮浇一次 · 成熟后可采摘 · 操作会通知主人"
		_text(panel, 23, 341, tip, 16, MU.GOLD_HI, 525)
