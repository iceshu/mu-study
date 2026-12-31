extends Control

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const GOLD := Color("f6ce83")
const SOFT := Color("cbbba0")
const MINT := Color("83e2bf")
const RED := Color("ff9379")
const DESIGN := Vector2(792,356)
var panel := Panel.new()
var info: Label
var title: Label
var desc: Label
var odds: Label
var note: Label
var make: Button
var rows: Array[Button] = []
var costs: Array[Label] = []
var quantities: Array[Label] = []
var bar := ProgressBar.new()
var state: Dictionary
var selected := 0
var busy := false
var pending: Dictionary
var season_tab: Button
var season_open := false
var month: Label
var personal: Label
var places: Array[Label] = []
var totals: Array[Label] = []
var prizes: Array[Label] = []
var details: Array[Node] = []
var standings: Array[Node] = []

func _label(x: int,y: int,w: int,px := 16,color := SOFT) -> Label:
	var l := Label.new()
	l.position = Vector2(x,y)
	l.size = Vector2(w,28)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	l.add_theme_font_size_override("font_size",px)
	l.add_theme_color_override("font_color",color)
	panel.add_child(l)
	return l

func _button(x: int,y: int,w: int,text: String,action: Callable) -> Button:
	var b := Button.new()
	PanelSkin.chip(b,true)
	b.position = Vector2(x,y)
	b.size = Vector2(w,44)
	b.text = text
	b.add_theme_font_size_override("font_size",16)
	b.pressed.connect(action)
	panel.add_child(b)
	return b

func _ready() -> void:
	name = "CraftUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(panel)
	panel.size = DESIGN
	panel.add_theme_stylebox_override("panel",PanelSkin.frame())
	panel.draw.connect(_decorate)
	resized.connect(_fit)
	_fit()
	_label(23,12,160,23,GOLD).text = "锻造工坊"
	info = _label(168,14,440)
	season_tab = _button(618,6,107,"赛季榜",_toggle_season)
	season_tab.hide()
	info.text = "连接中…"
	_button(738,6,44,"×",queue_free)
	for i in 5:
		var b := _button(21,69+i*54,263,"",_select.bind(i))
		b.hide()
		rows.append(b)
	var first := panel.get_child_count()
	title = _label(326,69,130,21,GOLD)
	desc = _label(455,70,314,15)
	_label(326,109,150,15,GOLD).text = "所需材料"
	_label(617,109,150,15,GOLD).text = "库存  /  消耗"
	for i in 3:
		costs.append(_label(339,141+31*i,260))
		quantities.append(_label(617,141+31*i,140))
	odds = _label(326,242,438,16,GOLD)
	bar.position = Vector2(326,279)
	bar.size = Vector2(435,8)
	bar.show_percentage = false
	bar.add_theme_stylebox_override("background",PanelSkin.face(false))
	var fill := StyleBoxFlat.new()
	fill.bg_color = GOLD
	fill.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("fill",fill)
	panel.add_child(bar)
	note = _label(326,305,298,14,MINT)
	make = _button(628,298,133,"开始打造",_make)
	make.disabled = true
	details = panel.get_children().slice(first)
	first = panel.get_child_count()
	month = _label(326,68,435,20,GOLD)
	_label(339,109,171,15,GOLD).text = "名次  /  角色"
	_label(520,109,100,15,GOLD).text = "打造次数"
	_label(627,109,140,15,GOLD).text = "邮件奖励"
	for i in 3:
		places.append(_label(339,141+31*i,171,16,GOLD if i==0 else SOFT))
		totals.append(_label(520,141+31*i,100))
		prizes.append(_label(627,141+31*i,130,16,GOLD))
	personal = _label(326,240,435,17,MINT)
	_label(326,275,435,14).text = "每次消耗材料计 1 次，失败也计入，暴击不翻倍。"
	_label(326,306,315,14).text = "北京时间每月结算 · 同分按角色 ID 升序"
	_button(650,298,111,"刷新",GameApp.craft_action.bind("info"))
	standings = panel.get_children().slice(first)
	_show_season(false)
	GameApp.craft_changed.connect(_reply)
	GameApp.craft_action("info")

func _toggle_season() -> void:
	if not busy:
		_show_season(not season_open)
		if season_open: GameApp.craft_action("info")

func _show_season(open: bool) -> void:
	season_open = open
	season_tab.text = "返回打造" if open else "赛季榜"
	for child in details: child.visible = not open
	for child in standings: child.visible = open

func _season(data: Dictionary) -> void:
	season_tab.visible = data.get("season") is Dictionary
	if not season_tab.visible:
		_show_season(false)
		return
	var s: Dictionary = data.season
	var me: Dictionary = s.get("me",{})
	month.text = "锻造赛季     ·     " + s.get("month","")
	personal.text = s.get("msg","我的排名    暂未上榜")
	if me.get("rank",0)>0:
		personal.text = "我的排名    第 %d 名      ·      累计打造 %d 次" % [me.rank,me.count]
	for i in 3:
		places[i].text = "%02d    虚位以待" % (i+1)
		totals[i].text = "—"
		prizes[i].text = "%d 金币" % s.gold[i] if s.has("gold") else "—"
		if i<s.get("top",[]).size():
			var p: Dictionary = s.top[i]
			places[i].text = "%02d    %s" % [p.rank,p.name.left(8)]
			totals[i].text = "%d 次" % p.count

func _decorate() -> void:
	panel.draw_line(Vector2(18,54),Vector2(774,54),Color("886831"))
	panel.draw_line(Vector2(303,69),Vector2(303,332),Color("66502f"))
	for i in 3:
		panel.draw_rect(Rect2(326,141+i*31,435,29),Color("302718" if i%2==0 else "241f18"))

func _fit() -> void:
	var k := minf(1.36,minf((size.x-16)/DESIGN.x,(size.y-16)/DESIGN.y))
	panel.scale = Vector2.ONE*k
	panel.position = (size-DESIGN*k)*0.5

func _select(i: int, from_reply := false) -> void:
	if busy: return
	if season_open and not from_reply: _show_season(false)
	selected = i
	bar.value = 0
	note.text = "失败仍消耗材料 · 每次打造 +1 经验"
	note.add_theme_color_override("font_color",SOFT)
	for j in state.recipes.size():
		PanelSkin.chip(rows[j],i==j)
	var v: Dictionary = state.recipes[i]
	title.text = v.name
	desc.text = v.desc
	odds.text = "成功率   %d%%          成功后暴击率   %d%%" % [v.success,v.crit]
	var enough := true
	for j in costs.size():
		costs[j].text = ""
		quantities[j].text = ""
		if j>=v.costs.size(): continue
		var m: Dictionary = v.costs[j]
		costs[j].text = m.name
		if m.have<m.need: enough = false
		var qty := quantities[j]
		qty.text = "%d  /  %d" % [m.have,m.need]
		qty.add_theme_color_override("font_color",MINT if m.have>=m.need else RED)
	make.disabled = state.level<v.level or not enough
	make.text = "Lv.%d 解锁" % v.level if state.level<v.level else ("开始打造" if enough else "材料不足")

func _make() -> void:
	if busy or make.disabled: return
	busy = true
	season_tab.disabled = true
	make.disabled = true
	make.text = "打造中…"
	note.text = "炉火升温中…"
	bar.value = 0
	GameApp.craft_action("make",int(state.recipes[selected].id))
	var tween := create_tween()
	tween.tween_property(bar,"value",100.0,0.85)
	await tween.finished
	busy = false
	if not pending.is_empty():
		_reply(pending)
		pending = {}
		bar.value = 100
	else:
		note.text = "等待服务器确认…"

func _reply(data: Dictionary) -> void:
	if busy:
		pending = data
		return
	state = data
	season_tab.disabled = false
	_season(data)
	info.text = "锻造  Lv.%d     %s            矿脉  ·  家园  ·  渔获" % [data.level,"满级" if data.level>=10 else "经验  %d / %d" % [data.progress,data.goal]]
	for i in rows.size():
		var b := rows[i]
		b.visible = i<data.recipes.size()
		if not b.visible: continue
		var v: Dictionary = data.recipes[i]
		b.text = "%s       Lv.%d%s" % [v.name,v.level," 未解锁" if v.level>data.level else ""]
		b.modulate = Color("a89e91") if v.level>data.level else Color.WHITE
		var path := "res://assets/ui/icons/item_%d.png" % int(v.item)
		b.icon = load(path) if ResourceLoader.exists(path) else null
		b.add_theme_constant_override("icon_max_width",34)
	_select(mini(selected,data.recipes.size()-1),true)
	if not data.msg.is_empty():
		note.text = data.msg
		note.add_theme_color_override("font_color",GOLD if data.quality=="critical" else (MINT if data.quality=="normal" else RED))
