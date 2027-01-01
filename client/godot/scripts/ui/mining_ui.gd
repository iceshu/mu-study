extends Control

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const COLORS = preload("res://scripts/game/mining_markers.gd").COLORS
const GOLD := Color("f5ca79")
const SOFT := Color("c9b894")
const MINT := Color("80e5c8")
const DESIGN := Vector2(792,356)
var panel := Panel.new()
var info: Label
var note: Label
var tool: Label
var upgrade: Button
var mines: Array[Button] = []
var veins: Array[Label] = []
var stock: Array[Label] = []
var refine: Array[Button] = []
var state: Dictionary
var received: int
var season_tab: Button
var season_open := false
var recipe_headers: Array[Label] = []
var month: Label
var places: Array[Label] = []
var prizes: Array[Label] = []
var personal: Label
var refresh: Button

func _text(value: String, x: int, y: int, width: int, px := 15, ink := SOFT) -> Label:
	var l := Label.new()
	l.text = value
	l.position = Vector2(x,y)
	l.size = Vector2(width,26)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	l.add_theme_font_size_override("font_size",px)
	l.add_theme_color_override("font_color",ink)
	panel.add_child(l)
	return l

func _button(value: String,x: int,y: int,width: int,action: Callable) -> Button:
	var b := Button.new()
	PanelSkin.chip(b,true)
	b.text = value
	b.position = Vector2(x,y)
	b.size = Vector2(width,44)
	b.add_theme_font_size_override("font_size",15)
	b.pressed.connect(action)
	panel.add_child(b)
	return b

func _ready() -> void:
	name = "MiningUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(panel)
	panel.size = DESIGN
	panel.add_theme_stylebox_override("panel",PanelSkin.frame())
	panel.draw.connect(_decorate)
	resized.connect(_fit)
	_fit()
	_text("矿脉工坊",22,13,120,23,GOLD)
	info = _text("连接中…",145,14,465,16,Color("ffeaca"))
	season_tab = _button("赛季榜",620,6,108,_toggle_season)
	season_tab.hide()
	_button("×",738,6,44,queue_free)
	_text("本地矿脉",22,62,100,17,GOLD)
	_text("靠近 2 格  ·  先采先得",189,62,182,14)
	recipe_headers.append(_text("矿料精炼",408,62,100,17,GOLD))
	recipe_headers.append(_text("库存 / 消耗                 成品 × 1",547,62,226,14))
	month = _text("",408,62,365,16,GOLD)
	for i in 3:
		places.append(_text("",446,106+i*52,201,16))
		prizes.append(_text("",648,106+i*52,113,15,GOLD))
		prizes[i].horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	personal = _text("",446,262,225,16,MINT)
	refresh = _button("刷新",680,253,86,GameApp.mining_action.bind("info"))
	for i in 3:
		var y := 96+i*52
		veins.append(_text("",31,y+10,223,16))
		mines.append(_button("",258,y+1,109,_mine.bind(i)))
		mines[i].hide()
	tool = _text("",24,267,164,16,GOLD)
	upgrade = _button("升级矿镐",185,258,182,GameApp.mining_action.bind("upgrade"))
	upgrade.disabled = true
	for i in 4:
		var y := 96+i*52
		stock.append(_text("",449,y+10,174,16,COLORS[i] if i<3 else Color("d4abff")))
		refine.append(_button("精炼",623,y+1,143,_refine.bind(i)))
		refine[i].disabled = true
	note = _text("每次采集消耗 1 体力   ·   北京时间 0 点恢复",22,313,740,15,MINT)
	_paint_season()
	GameApp.mining_changed.connect(_reply)
	GameApp.mining_action("info")

func _decorate() -> void:
	panel.draw_line(Vector2(18,54),Vector2(774,54),Color("886831"))
	panel.draw_line(Vector2(387,65),Vector2(387,302),Color("66502f"))
	for i in 4:
		var y := 96+i*52
		var bg := Color("312719" if i%2==0 else "241f18")
		panel.draw_rect(Rect2(405,y,365,46),bg)
		if i<3: panel.draw_rect(Rect2(21,y,350,46),bg)
		if season_open: continue
		var c: Color = COLORS[i] if i<3 else Color("d4abff")
		var a := Vector2(426,y+9)
		var b := Vector2(426,y+37)
		panel.draw_colored_polygon([a,b,Vector2(416,y+21)],c)
		panel.draw_colored_polygon([a,b,Vector2(436,y+21)],c.darkened(0.38))

func _fit() -> void:
	var k := minf(1.36,minf((size.x-16)/DESIGN.x,(size.y-16)/DESIGN.y))
	panel.scale = Vector2.ONE*k
	panel.position = (size-DESIGN*k)*0.5

func _mine(i: int) -> void:
	GameApp.mining_action("mine",int(state.nodes[i].id))

func _refine(i: int) -> void:
	var recipe: Dictionary = state.recipes[i]
	var count := int(recipe.get("batch", 1))
	GameApp.mining_action("refine", i + 1, count)

func _toggle_season() -> void:
	season_open = not season_open
	_paint_season()
	if season_open: GameApp.mining_action("info")

func _paint_season() -> void:
	season_tab.visible = state.get("season") is Dictionary
	season_open = season_open and season_tab.visible
	season_tab.text = "返回精炼" if season_open else "赛季榜"
	for c in recipe_headers + stock: c.visible = not season_open
	for b in refine: b.visible = not season_open
	for c in places + prizes + [month,personal,refresh]: c.visible = season_open
	panel.queue_redraw()
	if not season_open: return
	var d: Dictionary = state.season
	month.text = d.get("msg", "%s   ·   月产量榜      前三名邮件奖励" % d.get("month",""))
	var top: Array = d.get("top",[])
	for i in 3:
		places[i].text = "%02d    " % (i+1) + ("%s   ·   %d" % [str(top[i].name).left(6),top[i].ore] if i<top.size() else "虚位以待")
		places[i].add_theme_color_override("font_color",[GOLD,Color("dae4ed"),Color("e1a578")][i])
		prizes[i].text = "%d 金币" % d.gold[i] if d.has("gold") else ""
	personal.text = "我的产量   %d   ·   第 %d 名" % [d.me.ore,d.me.rank] if d.get("me",{}).get("rank",0)>0 else ("暂无数据" if d.has("msg") else "采集矿料即可上榜")

func _reply(data: Dictionary) -> void:
	state = data
	_paint_season()
	received = Time.get_ticks_msec()
	info.text = "挖矿 Lv.%d  %s       体力  %d / %d       稀有晶核  %d%%" % [data.level,"满级" if data.level>=10 else "(%d/%d)" % [data.progress,data.goal],data.left,data.cap,data.chance]
	tool.text = "%d 阶矿镐   ·   产量 %d–%d" % [data.pick,data.pick,data.pick+2]
	upgrade.disabled = data.pick>=3 or data.level<=data.pick
	upgrade.text = "已满阶" if data.pick>=3 else ("Lv.%d 解锁" % (data.pick+1) if upgrade.disabled else "升级   %d 金币" % data.cost)
	if not data.msg.is_empty(): note.text = data.msg
	for i in 4:
		var recipe: Dictionary = data.recipes[i]
		var batch := int(recipe.get("batch", min(10, int(data.stock[i]) / int(recipe.need))))
		var total := int(recipe.get("total", batch * int(recipe.need)))
		var output := int(recipe.get("output", batch))
		var status: String = "可做 %d 批 · 需 %d" % [batch,total] if batch > 0 else "缺 %d" % max(0, int(recipe.need)-int(data.stock[i]))
		stock[i].text = "%s  %d/%d  · %s → %s ×%d" % [recipe.name,data.stock[i],recipe.need,status,recipe.reward,output]
		refine[i].text = "炼制 ×%d" % batch if batch > 1 else "炼制  "+recipe.reward
		refine[i].disabled = batch < 1
	for i in 3:
		mines[i].visible = i<data.nodes.size()
		if not mines[i].visible:
			veins[i].text = "此地无矿，请前往勇者大陆" if i==0 else ""
			continue
		var p: Dictionary = data.nodes[i]
		veins[i].text = "%d阶  %s    (%d, %d)" % [p.tier,data.recipes[int(p.tier)-1].name,p.x,p.y]
		if int(p.wait) > 0: veins[i].text += "  · %d秒后刷新" % int(p.wait)
		veins[i].modulate = Color.WHITE if p.wait==0 else Color("999999")
	_process(0)

func _process(_delta: float) -> void:
	if state.is_empty(): return
	for i in state.nodes.size():
		var p: Dictionary = state.nodes[i]
		var wait := int(p.wait)-floori((Time.get_ticks_msec()-received)/1000.0)
		var dx := absi(GameApp.my_pos.x-int(p.x))
		var dy := absi(GameApp.my_pos.y-int(p.y))
		var label := "采集"
		if wait>0: label = "%d 秒刷新" % wait
		elif p.tier>state.pick: label = "需 %d 阶镐" % p.tier
		elif state.left<=0: label = "体力不足"
		elif maxi(dx,dy)>2: label = "距离过远"
		mines[i].text = label
		mines[i].disabled = label!="采集"
