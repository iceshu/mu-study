extends Control

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const Spots = preload("res://scripts/game/mining_markers.gd")
const COLORS = Spots.COLORS
var previews: Array[Label] = []
var costs: Array[Label] = []
var stamina: Label
var last_cell: Vector2i
var elapsed := -1
const GOLD := Color("f5ca79")
const SOFT := Color("c9b894")
const MINT := Color("80e5c8")
const DESIGN := Vector2(792,356)
var panel := Panel.new()
var info: Label
var note: Label
var tool: Label
var upgrade: Button
var repair: Button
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
	_text("野外采集",22,58,100,17,GOLD)
	_text("2 格内可采  ·  先采先得",188,58,182,14)
	recipe_headers.append(_text("矿料精炼",408,62,100,17,GOLD))
	recipe_headers.append(_text("库存 / 单次用量          本次产出",529,62,240,14))
	month = _text("",408,62,365,16,GOLD)
	for i in 3:
		places.append(_text("",446,106+i*52,201,16))
		prizes.append(_text("",648,106+i*52,113,15,GOLD))
		prizes[i].horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	personal = _text("",446,262,225,16,MINT)
	refresh = _button("刷新",680,253,86,GameApp.mining_action.bind("info"))
	for i in 4:
		var y := 85+i*46
		veins.append(_text("",31,y-2,223,16))
		previews.append(_text("",31,y+19,223,14))
		mines.append(_button("",258,y+1,109,_mine.bind(i)))
		mines[i].hide()
	tool = _text("",22,280,114,14,GOLD)
	repair = _button("修理",137,271,108,GameApp.mining_action.bind("repair"))
	repair.hide()
	upgrade = _button("升级矿镐",249,271,120,GameApp.mining_action.bind("upgrade"))
	upgrade.disabled = true
	for i in 4:
		var y := 96+i*52
		stock.append(_text("",446,y-2,174,16,COLORS[i] if i<3 else Color("d4abff")))
		costs.append(_text("",446,y+19,174,14))
		refine.append(_button("精炼",623,y+1,143,_refine.bind(i)))
		refine[i].disabled = true
	note = _text("",22,313,360,15,MINT)
	stamina = _text("",405,313,365,15,MINT)
	stamina.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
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
		panel.draw_rect(Rect2(21,85+i*46,350,44),bg)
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
	for c in recipe_headers + stock + costs: c.visible = not season_open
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
	elapsed = -1
	info.text = "挖矿 Lv.%d  %s       体力  %d / %d       稀有晶核  %d%%" % [data.level,"满级" if data.level>=10 else "(%d/%d)" % [data.progress,data.goal],data.left,data.cap,data.chance]
	tool.text = "%d阶镐 · 耐久%d/%d" % [data.pick,data.get("life",8),data.get("maxLife",8)]
	tool.add_theme_color_override("font_color", GOLD if data.get("life",8)>2 else Color("ff9379"))
	repair.visible = data.has("repair")
	repair.disabled = data.get("repair",0)==0
	repair.text = "修理 %d金" % data.get("repair",0) if not repair.disabled else "耐久已满"
	upgrade.disabled = data.pick>=3 or data.level<=data.pick
	upgrade.text = "已满阶" if data.pick>=3 else ("Lv.%d 解锁" % (data.pick+1) if upgrade.disabled else "升级 %d金" % data.cost)
	stamina.text = "消耗 1 耐久 + 1 体力 · 剩 %d 次 · 体力 0 点恢复" % data.left
	stamina.add_theme_color_override("font_color", MINT if data.left > 1 else Color("ff976b"))
	note.text = data.msg if not data.msg.is_empty() else ("今日体力已耗尽，仍可精炼库存" if data.left <= 0 else "每次采集有 %d%% 概率额外获得 %s ×1" % [data.chance,data.recipes[3].name])
	for i in 4:
		var recipe: Dictionary = data.recipes[i]
		var batch := int(recipe.get("batch", min(10, int(data.stock[i]) / int(recipe.need))))
		var total := int(recipe.get("total", batch * int(recipe.need)))
		var output := int(recipe.get("output", batch))
		var missing := int(recipe.need)-int(data.stock[i])
		stock[i].text = "%s    %d / %d" % [recipe.name,data.stock[i],recipe.need]
		costs[i].text = "消耗 %d  ·  剩余 %d" % [total,int(data.stock[i])-total] if batch > 0 else ("还缺 %d 份" % missing if missing > 0 else "背包空间不足")
		refine[i].text = "炼制 %s ×%d" % [recipe.reward,output] if batch > 0 else recipe.reward
		refine[i].disabled = batch < 1
	for i in 4:
		mines[i].visible = i<data.nodes.size()
		previews[i].visible = mines[i].visible
		if not mines[i].visible:
			veins[i].text = "此地无矿，请前往勇者大陆" if i==0 else ""
	_process(0)

func _process(_delta: float) -> void:
	if state.is_empty(): return
	var seconds := floori((Time.get_ticks_msec()-received)/1000.0)
	if seconds == elapsed and last_cell == GameApp.my_pos: return
	elapsed = seconds
	last_cell = GameApp.my_pos
	for i in state.nodes.size():
		var p: Dictionary = state.nodes[i]
		var tier := int(p.tier)
		var distance := Spots.distance_to_spot(last_cell,p)
		var label := Spots.status(state,p,distance,elapsed)
		veins[i].text = "%d阶  %s   (%d, %d)" % [tier,state.recipes[tier-1].name,p.x,p.y]
		veins[i].add_theme_color_override("font_color", SOFT if p.wait > elapsed else COLORS[tier-1])
		var pick := maxi(tier,int(state.pick))
		previews[i].text = "距离 %d 格  ·  %s %d–%d 份" % [distance,"升级后" if tier > state.pick else "预计",pick,pick+2]
		previews[i].add_theme_color_override("font_color", MINT if label == "采集" else SOFT)
		if p.get("herb",false):
			veins[i].text = "药草丛   (%d, %d)" % [p.x,p.y]
			veins[i].add_theme_color_override("font_color",SOFT if p.wait > elapsed else MINT)
			previews[i].text = "距离 %d 格  ·  药草 +2  ·  库存 %d" % [distance,state.herbs]
		mines[i].text = label
		mines[i].disabled = label!="采集"
