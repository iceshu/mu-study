extends Control

const PanelSkin =  preload("res://scripts/ui/hud_panel_style.gd")
const GOLD := Color("f5ca79")
const TEXT := Color("ffeaca")
const SOFT := Color("c7b490")
const MINT := Color("7be4cc")
const DESIGN := Vector2(792, 356)
var panel := Panel.new()
var state: Dictionary
var received: int
var cast: Button
var upgrade: Button
var info: Label
var note: Label
var spot: Label
var food: Label
var quota: Label
var chest: Label
var guidance: Label
var collection: Label
var ranges: Array[Label] = []
var rules: Label
var track := ColorRect.new()
var zone := ColorRect.new()
var cursor := ColorRect.new()
var ranks: Array[Label] = []
var records: Array[Label] = []
var sales: Array[Button] = []
var meals: Array[Button] = []
var switch_tab: Button
var season_tab: Button
var board_title: Label
var showing_season := false
var handbook: Array[Node] = []
var contest_nodes: Array[Node] = []
var countdown: Label
var personal: Label
var contest_rows: Array[Label] = []
var prizes: Array[Label] = []
var showing_contest := false
var refresh_sent := false

func _text(value: String, x: float, y: float, width: float, px := 15, ink := TEXT) -> Label:
	var l := Label.new()
	l.text = value
	l.position = Vector2(x, y)
	l.size = Vector2(width, 26)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", ink)
	panel.add_child(l)
	return l

func _button(value: String, x: int, y: int, width: int, action: Callable, active := false) -> Button:
	var b := Button.new()
	PanelSkin.chip(b, active)
	b.text = value
	b.position = Vector2(x,y)
	b.size = Vector2(width,44)
	b.add_theme_font_size_override("font_size",15)
	b.pressed.connect(action)
	panel.add_child(b)
	return b

func _bar(rect: Rect2, color: Color, node := ColorRect.new()) -> void:
	node.position = rect.position
	node.size = rect.size
	node.color = color
	node.mouse_filter = MOUSE_FILTER_IGNORE
	panel.add_child(node)

func _ready() -> void:
	name = "FishingUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(panel)
	panel.size = DESIGN
	panel.add_theme_stylebox_override("panel", PanelSkin.frame())
	resized.connect(_fit)
	_fit()
	_text("湖畔垂钓", 22, 14, 120, 23, GOLD)
	info = _text("连接中…", 136, 14, 367, 15)
	switch_tab = _button("钓鱼大赛",508,6,106,_toggle_contest,true)
	switch_tab.hide()
	season_tab = _button("赛季榜",622,6,106,_toggle_season,true)
	season_tab.hide()
	_button("×", 738, 6, 44, queue_free)
	_bar(Rect2(18,55,756,1),Color("886831"))
	_bar(Rect2(381,68,1,270),Color("66502f"))
	spot = _text("", 22, 65, 342, 16, GOLD)
	guidance = _text("",22,94,344,14,SOFT)
	_bar(Rect2(22,101,338,14),Color("4e402e"),track)
	_bar(Rect2(22,101,0,14),Color("279982"),zone)
	_bar(Rect2(22,96,4,24),Color("fff0be"),cursor)
	cursor.hide()
	note = _text("",22,122,344,14,MINT)
	cast = _button("抛竿",22,155,146,_cast,true)
	upgrade = _button("升级鱼竿",177,155,183,GameApp.fishing_action.bind("upgrade"))
	cast.disabled = true
	upgrade.disabled = true
	quota = _text("",22,201,350,14,GOLD)
	_text("鱼王榜   /   单尾最重",22,228,205,15,GOLD)
	_text("每 5 分钟更新",254,228,110,13,SOFT)
	for i in 5:
		ranks.append(_text("",24,249+i*18,335,14, TEXT if i else GOLD))
	var first := panel.get_child_count()
	collection = _text("",402,65,186,17,GOLD)
	_text("纪录 / 库存 · 成功收竿概率",585,65,190,14,SOFT)
	for i in 4:
		var y := 94+i*49
		_bar(Rect2(400,y,370,46),Color("30271b" if i%2==0 else "241f18"))
		records.append(_text("",409,y,180,14))
		ranges.append(_text("",409,y+20,180,12,SOFT))
		sales.append(_button("出售",590,y+1,101,GameApp.fishing_action.bind("sell",i+1)))
		meals.append(_button("烹饪",697,y+1,73,GameApp.fishing_action.bind("cook",i+1)))
		sales[i].disabled = true
		meals[i].disabled = true
	chest = _text("",402,290,370,14,GOLD)
	food = _text("",402,314,370,14,MINT)
	handbook = panel.get_children().slice(first)
	first = panel.get_child_count()
	board_title = _text("钓鱼大赛",402,65,110,18,GOLD)
	countdown = _text("",520,65,250,15,MINT)
	rules = _text("",402,92,370,14,SOFT)
	_text("同重按角色 ID 从小到大排 · 前三名邮件领奖",402,114,370,13,SOFT)
	for i in 3:
		var y := 146+i*46
		_bar(Rect2(400,y,370,40),Color("44341d" if i==0 else "292219"))
		_text("%02d" % (i+1),410,y+7,32,16,GOLD)
		contest_rows.append(_text("",445,y+7,211,14))
		prizes.append(_text("",658,y+7,109,14,GOLD))
	personal = _text("",402,297,270,15,MINT)
	_button("刷新",678,288,92,GameApp.fishing_action.bind("info"))
	contest_nodes = panel.get_children().slice(first)
	for node in contest_nodes: node.hide()
	GameApp.fishing_changed.connect(_reply)
	GameApp.fishing_action("info")

func _toggle_contest() -> void:
	showing_season = false
	showing_contest = not showing_contest
	_show_board()

func _toggle_season() -> void:
	showing_contest = false
	showing_season = not showing_season
	_show_board()

func _show_board() -> void:
	var opened := showing_contest or showing_season
	for node in handbook: node.visible = not opened
	for node in contest_nodes: node.visible = opened
	switch_tab.text = "渔获手册" if showing_contest else "钓鱼大赛"
	season_tab.text = "渔获手册" if showing_season else "赛季榜"
	if opened:
		_draw_board()
		_process(0)
		if not cursor.visible: GameApp.fishing_action("info")

func _draw_board() -> void:
	var c: Dictionary = state.season if showing_season else state.contest
	board_title.text = "钓鱼赛季" if showing_season else "钓鱼大赛"
	countdown.text = "%s   ·   北京时间自然月" % c.get("month", "") if showing_season else ""
	var active := showing_season or bool(c.get("active", false))
	rules.text = "本月收竿自动参赛 · 只计最重单尾" if showing_season else "整点起 %d 分钟 · 收竿自动参赛 · 最重单尾，宝箱不计" % c.get("minutes",0)
	for i in 3:
		contest_rows[i].text = "虚位以待" if active else "等待开赛"
		if i < c.get("top", []).size():
			contest_rows[i].text = "%d g   %s" % [c.top[i].grams,c.top[i].name]
		prizes[i].text = "%d 金币" % c.gold[i] if c.has("gold") else ""
	if c.has("msg"):
		personal.text = c.msg
	elif active:
		personal.text = "我的最佳   %d g   ·   第 %d 名" % [c.me.grams,c.me.rank] if c.me.rank else "成功收竿钓到鱼即可上榜"
	else:
		personal.text = "每小时整点开赛 · 持续 %d 分钟" % c.minutes

func _fit() -> void:
	var k := minf(1.36,minf((size.x-16)/DESIGN.x,(size.y-16)/DESIGN.y))
	panel.scale = Vector2.ONE*k
	panel.position = (size-DESIGN*k)*0.5

func _cast() -> void:
	if state.is_empty(): return
	GameApp.fishing_action("reel" if state.end > 0 else ("cast" if state.near else "info"))

func _reply(data: Dictionary) -> void:
	state = data
	received = Time.get_ticks_msec()
	var balance := "%d / %d" % [data.left,data.cap] if data.has("cap") else str(data.left)
	info.text = "钓鱼 Lv.%d  %s     鱼竿 +%d     今日剩余 %s 竿" % [data.level, "满级" if data.level >= 10 else "(%d/%d)" % [data.progress,data.goal],data.rod,balance]
	quota.text = "抛竿扣 1 次，脱钩不退  ·  北京时间零点重置"
	if data.left <= 0:
		quota.text = ("最后一竿 · 仍可收竿" if data.end > 0 else "今日已用完") + "  ·  北京时间零点重置"
	var distance := int(data.get("distance", -2))
	var radius := int(data.get("radius", 2))
	spot.text = data.spot + ("   ·   可垂钓" if data.near else "   ·   请靠近")
	guidance.text = "升竿提高稀有鱼概率 · 收竿窗口延长 0.1 秒" if data.rod < 4 else "鱼竿已满级 · 钓鱼升级提高稀有鱼概率"
	if not data.near:
		var where := "请先换地图" if distance == -1 else ("相距 %d 格" % distance if distance >= 0 else "前往钓点")
		guidance.text = "%s · 靠近至 %d 格内再刷新" % [where,radius]
	note.text = "指针进入青色区域时收竿，过早会脱钩"
	if data.left <= 0 and data.end == 0:
		note.text = "今日次数已用完，明天再来吧"
	if data.msg != "": note.text = data.msg
	if data.end > 0:
		cast.text = "收竿"
		cast.disabled = not data.near
	else:
		cast.text = ("抛竿" if data.left > 0 else "次数用完") if data.near else "刷新钓点"
		cast.disabled = data.near and data.left <= 0
	upgrade.disabled = data.rod >= 4 or data.rod >= data.level or data.end > 0
	upgrade.text = "鱼竿已满级" if data.rod >= 4 else ("Lv.%d 可升竿" % (data.rod+1) if data.rod >= data.level else "升竿 · %d 金币" % data.cost)
	cursor.visible = data.end > 0
	zone.visible = cursor.visible
	track.visible = cursor.visible
	guidance.visible = not cursor.visible
	if cursor.visible:
		zone.position.x = 22 + 338.0*data.open/data.end
		zone.size.x = 360-zone.position.x
	for i in 5:
		ranks[i].text = "等待首位渔王" if i==0 else ""
		if i < data.board.size():
			var row: Dictionary = data.board[i]
			ranks[i].text = "%02d     %d g      %s" % [row.rank,row.best,row.name]
	var discovered := 0
	for i in 4:
		var s: Dictionary = data.species[i]
		if data.best[i] > 0: discovered += 1
		records[i].text = "%s   %s   ×%d" % [s.Name,"%d g" % data.best[i] if data.best[i] else "未收集",data.stock[i]]
		records[i].add_theme_color_override("font_color", TEXT if data.best[i] else SOFT)
		ranges[i].text = "体重 %d – %d g" % [s.Min,s.Max] if s.has("Min") and s.has("Max") else "出售或烹饪保留纪录"
		if data.get("odds", []).size() == 4:
			ranges[i].text = "%.2f%%   ·   %d–%d g" % [data.odds[i]/100.0,s.Min,s.Max]
		sales[i].text = "售 %d 金" % s.Price
		sales[i].disabled = data.stock[i] <= 0 or cursor.visible
	collection.text = "渔获预览   %d / 4" % discovered
	chest.text = "沉没宝箱   %d%%   ·   +%d 金币   ·   不计入比赛" % [data.chestPct,data.chestGold] if data.has("chestPct") else "出售或烹饪不影响收集纪录"
	refresh_sent = false
	switch_tab.visible = data.get("contest") is Dictionary
	season_tab.visible = data.get("season") is Dictionary
	if (showing_contest and not switch_tab.visible) or (showing_season and not season_tab.visible):
		showing_season = false
		showing_contest = false
		_show_board()
	elif showing_contest or showing_season:
		_draw_board()
	_process(0)

func _process(_dt: float) -> void:
	if state.is_empty(): return
	var ms := Time.get_ticks_msec()-received
	var refresh_due: bool = state.has("resetIn") and ms >= state.resetIn*1000
	if switch_tab.visible:
		var remain := maxi(0,int(state.contest.remaining)-floori(ms/1000.0))
		if not showing_contest:
			switch_tab.text = "大赛进行中" if state.contest.active else "钓鱼大赛"
		if showing_contest:
			countdown.text = "%s   %02d:%02d" % ["进行中 · 距结束" if state.contest.active else "休赛中 · 距开赛",floori(remain/60.0),remain%60]
		refresh_due = refresh_due or remain == 0
	if refresh_due and not refresh_sent and not cursor.visible:
		refresh_sent = true
		GameApp.fishing_action("info")
	var left := maxi(0,int(state.food)-floori(ms/1000.0))
	food.text = "料理生效中   ·   伤害 +%d%%   剩余 %d 秒" % [state.bonus,left] if left else "烹饪即食用   ·   伤害 +%d%%   持续 %d 秒" % [state.bonus,state.seconds]
	for i in 4:
		meals[i].disabled = sales[i].disabled or left>0
	if not cursor.visible: return
	var elapsed := float(state.elapsed)+ms
	cursor.position.x = 22+334*clampf(elapsed/state.end,0,1)
	if elapsed >= state.end:
		cursor.hide()
		zone.hide()
		track.hide()
		guidance.show()
		state.end = 0
		cast.disabled = true
		cast.text = "刷新中…"
		GameApp.fishing_action("info")
	elif elapsed >= state.open:
		note.text = "咬钩了！现在收竿"
