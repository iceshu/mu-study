extends Control

const PanelSkin =  preload("res://scripts/ui/hud_panel_style.gd")
const GOLD := Color("ffd384")
const IVORY := Color("fff0d4")
const DIM := Color("b9ab95")
const LABELS := ["怪物", "物品", "地图", "称号", "装备升星", "卡牌图鉴"]
const ALBUM := 5
var album := preload("res://scripts/ui/card_album.gd").new()
const GEAR := 4
var picks: Array[Button] = []
var feed: Button
var chosen := 0
var target := 0
const FOUND := ["首杀", "曾拥有", "已到访", "已解锁"]
const FILTERS := ["全部", "已收录", "未收录"]
var panel := Control.new()
var search := LineEdit.new()
var tabs: Array[Button] = []
var filter: Button
var mode := 0
var selected := 0
var selected_row_index := -1
var page := 0
var state := {}
var matches: Array[int] = []
var prev: Button
var next: Button
var refresh := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(panel)
	panel.size = Vector2(800,370)
	panel.draw.connect(_paint)
	resized.connect(_fit)
	_fit()
	var close := _button("✕", 741, 6, 44)
	MuTheme.apply_close_button(close)
	close.pressed.connect(queue_free)
	for i in LABELS.size():
		var b := _button(LABELS[i], 16+i*94, 65, 90)
		b.add_theme_font_size_override("font_size", 14)
		b.pressed.connect(_select.bind(i))
		tabs.append(b)
	panel.add_child(search)
	search.placeholder_text = "搜索名称"
	search.clear_button_enabled = true
	search.position = Vector2(580,65)
	search.add_theme_font_override("font", MuTheme.body_font())
	search.add_theme_font_size_override("font_size", 16)
	search.add_theme_stylebox_override("normal", PanelSkin.face(false))
	search.add_theme_stylebox_override("focus", PanelSkin.face(true))
	search.size = Vector2(96,44)
	search.text_changed.connect(func(_s): _update(true))
	filter = _button(FILTERS[0],680,65,104)
	filter.pressed.connect(_cycle)
	prev = _button("上一页",16,313,90)
	next = _button("下一页",453,313,90)
	prev.pressed.connect(_turn.bind(-1))
	next.pressed.connect(_turn.bind(1))
	for j in 8:
		var pick := Button.new()
		panel.add_child(pick)
		pick.flat = true
		pick.position = Vector2(16+j%2*267,117+floori(j/2.0)*49)
		pick.size = Vector2(260,45)
		pick.pressed.connect(_choose.bind(j))
		picks.append(pick)
	feed = _button("升星",565,301,207)
	feed.pressed.connect(_feed)
	panel.add_child(album)
	album.position = Vector2(16,117)
	GameApp.codex_changed.connect(_sync)
	_update(true)
	GameApp.request_codex()

func _process(delta: float) -> void:
	refresh += delta
	if refresh >= 5.0:
		refresh = 0.0
		GameApp.request_codex()

func _fit() -> void:
	panel.scale = Vector2.ONE * minf(1.0, minf((size.x-12)/800, (size.y-10)/370))
	panel.position = ((size-panel.size*panel.scale)*0.5).floor()

func _button(caption: String, x: int, y: int, width: int) -> Button:
	var b := Button.new()
	panel.add_child(b)
	PanelSkin.chip(b)
	b.text = caption
	b.add_theme_font_override("font", MuTheme.body_font())
	b.add_theme_font_size_override("font_size", 16)
	b.position = Vector2(x,y)
	b.size = Vector2(width,44)
	return b

func _sync(data: Dictionary) -> void:
	state = data
	if selected == ALBUM and not state.get("album") is Dictionary: _select(0)
	if not state.get("gear") is Dictionary and selected == GEAR: _select(0)
	for i in 4:
		var count := 0
		for r in state.tabs[i]:
			if r.count > 0: count += 1
		tabs[i].text = "%s  %.0f%%" % [LABELS[i], 100.0*count/maxi(1,state.tabs[i].size())]
	_update(false)

func _select(i: int) -> void:
	selected = i
	selected_row_index = -1
	search.clear()
	mode = 0
	_update(true)

func _cycle() -> void:
	mode = (mode+1)%3
	_update(true)

func _turn(step: int) -> void:
	chosen = 0
	selected_row_index = -1
	page += step
	_update(false)

func _update(reset: bool) -> void:
	if reset:
		chosen = 0
		selected_row_index = -1
	for i in tabs.size(): PanelSkin.chip(tabs[i], i == selected)
	tabs[GEAR].disabled = not state.get("gear") is Dictionary
	tabs[ALBUM].disabled = not state.get("album") is Dictionary
	album.visible = selected == ALBUM
	for node in [search, filter, prev, next]: node.visible = not album.visible
	if album.visible:
		feed.hide()
		for pick in picks: pick.hide()
		album.sync(state.album, reset)
		panel.queue_redraw()
		return
	PanelSkin.chip(filter, mode != 0)
	filter.text = ["全部","已升星","未升星"][mode] if selected == GEAR else FILTERS[mode]
	matches.clear()
	if not state.is_empty():
		var rows: Array = _rows()
		for i in rows.size():
			var row: Dictionary = rows[i]
			if mode == 1 and row.count == 0 or mode == 2 and row.count > 0: continue
			if str(row.name).findn(search.text.strip_edges()) >= 0 or search.text.strip_edges().is_empty(): matches.append(i)
	page = 0 if reset else clampi(page,0,maxi(0,ceili(matches.size()/8.0)-1))
	prev.disabled = page == 0
	next.disabled = (page+1)*8 >= matches.size()
	feed.visible = selected == GEAR
	feed.disabled = true
	feed.text = "请选择装备"
	for j in 8:
		picks[j].visible = page*8+j < matches.size()
		if picks[j].visible:
			var r: Dictionary = _rows()[matches[page*8+j]]
			picks[j].tooltip_text = str(r.get("source", ""))
			if r.id == chosen and r.count+1 == target:
				feed.text = "已满星"
				if r.count < state.gear.tiers.size():
					var cost := int(state.gear.tiers[int(r.count)].cost)
					feed.disabled = r.spare < cost
					feed.text = "消耗 %d 件  ·  升至 %d 星" % [cost,target] if not feed.disabled else "重复装备不足"
	PanelSkin.chip(feed, not feed.disabled)
	panel.queue_redraw()

func _rows() -> Array:
	return state.gear.rows if selected == GEAR else state.tabs[selected]

func _choose(j: int) -> void:
	var row_index := page*8+j
	if row_index < 0 or row_index >= matches.size(): return
	selected_row_index = matches[row_index]
	var r: Dictionary = _rows()[selected_row_index]
	chosen = int(r.id)
	target = int(r.count)+1
	_update(false)

func _feed() -> void:
	if feed.disabled: return
	feed.disabled = true
	GameApp.feed_gear_codex(chosen,target)

func _text(x: int,y: int,s: String,ink := IVORY,px := 15,width := -1) -> void:
	panel.draw_string(MuTheme.body_font(), Vector2(x,y), s, HORIZONTAL_ALIGNMENT_LEFT, width, px, ink)

func _paint() -> void:
	PanelSkin.draw_window(panel, Rect2(Vector2.ZERO,panel.size))
	MuTheme.draw_gold_corners(panel,Rect2(5,5,790,360))
	_text(21,37,"收集图鉴", GOLD,23)
	if state.is_empty():
		_text(330,220,"等待服务器同步",DIM,18)
		return
	if selected == ALBUM:
		var a: Dictionary = state.album
		var total := 0
		for c in a.cards.values():
			if c.stars > 0: total += 1
		_text(164,36,"怪物卡   %d / %d" % [total,a.cards.size()],IVORY,17)
		_text(369,36,"永久生命  +%d" % a.bonus.hp,GOLD,17)
		_text(550,36,"套装防御  +%d" % a.bonus.def,GOLD,17)
		return
	_text(150,36,"已收录  %d" % state.total, IVORY,17)
	_text(289,36,"完整页  %d   ·   每页防御 +%d" % [state.pages,state.per], DIM,16)
	_text(543,36,"永久防御  +%d / %d" % [state.defense,state.cap], GOLD,17)
	for j in mini(8,matches.size()-page*8):
		var index := matches[page*8+j]
		_card(16+j%2*267,117+floori(j/2.0)*49,index,_rows()[index])
	if matches.is_empty(): _text(205,218,"没有符合条件的收录", DIM,16)
	var number := "%d / %d" % [page+1,maxi(1,ceili(matches.size()/8.0))]
	_text(161,341,"第  %s  页     ·     共 %d 条" % [number,matches.size()],IVORY,16)
	if selected == GEAR: _stars()
	else: _rewards()

func _card(x: int,y: int,index: int,r: Dictionary) -> void:
	var done: bool = r.count > 0
	var box := Rect2(x,y,260,45)
	var edge := GOLD if index == selected_row_index else (Color("976d35") if done else Color("493e31"))
	panel.draw_rect(box,Color("352919") if done else Color("201d1a"))
	panel.draw_rect(box,edge,false,1)
	var path := "res://assets/ui/icons/item_%d.png" % int(r.get("id",0))
	if selected in [1,GEAR] and ResourceLoader.exists(path):
		panel.draw_texture_rect(load(path),Rect2(x+4,y+4,37,37),false,Color.WHITE if done else Color("888888"))
	else:
		var mid := Vector2(x+23,y+22)
		var p := PackedVector2Array()
		for j in 5: p.append(mid+Vector2.UP.rotated(j*PI/2)*18)
		panel.draw_polyline(p,edge,1.5,true)
		_text(x+15,y+27,"%02d" % (index+1), GOLD if done else DIM,12)
	if selected == GEAR:
		if r.id == chosen: panel.draw_rect(box,GOLD,false,2)
		_text(x+47,y+19,r.name,IVORY,16,202)
		for k in state.gear.tiers.size():
			_text(x+47+k*18,y+38,"★",GOLD if k < r.count else Color("796952"),16)
		var ready: bool = r.count < state.gear.tiers.size() and r.spare >= state.gear.tiers[int(r.count)].cost
		_text(x+147,y+37,"可升星" if ready else ("已满星" if r.count == state.gear.tiers.size() else "可用"),GOLD if ready else DIM,14)
		_text(x+212,y+37,"×%d" % r.spare,IVORY,14)
		return
	var detail: String = FOUND[selected] if done else "未收录"
	if selected == 0 and done:
		if r.get("first",0): detail += " " + Time.get_date_string_from_unix_time(int(r.first))
		else: detail += " · 历史记录"
	var source := str(r.get("source", ""))
	_text(x+47,y+19,r.name,GOLD if done else DIM,16,160)
	if source != "":
		_text(x+47,y+37,source,DIM,12,145)
		_text(x+194,y+28,"已收录" if done else "未收录",GOLD if done else DIM,12,62)
	else:
		_text(x+47,y+37,detail,DIM,13)
	if selected == 0: _text(x+181,y+28,"× %d" % r.count,IVORY if done else DIM,14)
	elif done: _text(x+225,y+29,"◆",GOLD,17)

func _stars() -> void:
	var g: Dictionary = state.gear
	panel.draw_rect(Rect2(553,117,231,239),Color("292117"))
	panel.draw_rect(Rect2(553,117,231,239),Color("765631"),false,1)
	_text(566,142,"永久加成",GOLD,17)
	_text(566,166,"生命 +%d     防御 +%d" % [g.hp,g.def],IVORY,16)
	panel.draw_line(Vector2(565,177),Vector2(771,177),Color("765631"))
	_text(566,270,"同款保留一件（含穿戴）",DIM,14)
	_text(566,290,"仅消耗背包普通白装，不可撤回",DIM,13)
	for j in mini(8,matches.size()-page*8):
		var r: Dictionary = g.rows[matches[page*8+j]]
		if r.id != chosen: continue
		_text(566,201,r.name,GOLD,17,206)
		if r.count+1 != target:
			_text(566,230,"星级已更新，请重新选择",IVORY)
			return
		var current: Dictionary = g.tiers[int(r.count)-1] if r.count else {"hp":0,"def":0}
		var tier: Dictionary = g.tiers[mini(target,g.tiers.size())-1]
		_text(566,225,"生命 %d → %d   防御 %d → %d" % [current.hp,tier.hp,current.def,tier.def],IVORY)
		_text(566,247,"可用重复装备：%d 件" % r.spare,DIM,14)
		return
	_text(566,220,"点选左侧装备查看升星",IVORY)

func _rewards() -> void:
	panel.draw_rect(Rect2(553,117,231,239),Color("292117"))
	panel.draw_rect(Rect2(553,117,231,239),Color("765631"),false,1)
	_text(568,141,"收录提示",GOLD,17)
	_text(706,140,"里程碑",DIM,14)
	var rows: Array = _rows()
	var completed := 0
	for r in rows:
		if r.count > 0: completed += 1
	_text(566,164,"当前进度  %d / %d" % [completed, rows.size()],IVORY,14)
	var preview: Dictionary = {}
	if selected_row_index >= 0 and selected_row_index < rows.size():
		preview = rows[selected_row_index]
	if not preview.is_empty():
		_text(566,190,"选中：" + str(preview.name),GOLD,14,196)
		_text(566,211,"来源预览",DIM,12)
		_text(566,231,str(preview.get("source", "探索世界")),IVORY,13,204)
		_text(566,251,"已收录" if preview.count > 0 else "下一项收录目标",GOLD if preview.count > 0 else DIM,13)
	else:
		_text(566,190,"点击条目查看来源与提示",IVORY,13,204)
		_text(566,211,"优先完成未收录项",DIM,13)
	var y := 264
	_text(566,y,"里程碑",GOLD,14)
	y += 7
	for r in state.rewards:
		panel.draw_line(Vector2(565,y), Vector2(771,y), Color("53412c"))
		var ink := GOLD if r.done else DIM
		_text(565,y+15,"%d" % r.goal,ink,13)
		var prize: String = "%d 金币" % r.gold
		if r.gems: prize += "  宝石 ×%d" % r.gems
		_text(605,y+15,prize,IVORY,12)
		if r.done: _text(755,y+15,"◆",GOLD,12)
		y += 20
	_text(566,345,"待发祝福宝石 ×%d" % state.pending if state.pending else "宝石奖励为祝福宝石",DIM,13)
