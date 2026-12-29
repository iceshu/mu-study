extends Control

const PanelSkin =  preload("res://scripts/ui/hud_panel_style.gd")
const GOLD := Color("ffd384")
const IVORY := Color("fff0d4")
const DIM := Color("b9ab95")
const LABELS := ["怪物", "物品", "地图", "称号"]
const FOUND := ["首杀", "曾拥有", "已到访", "已解锁"]
const FILTERS := ["全部", "已收录", "未收录"]
var panel := Control.new()
var search := LineEdit.new()
var tabs: Array[Button] = []
var filter: Button
var mode := 0
var selected := 0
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
	for i in 4:
		var b := _button(LABELS[i], 16+i*114, 65, 108)
		b.pressed.connect(_select.bind(i))
		tabs.append(b)
	panel.add_child(search)
	search.placeholder_text = "搜索名称"
	search.clear_button_enabled = true
	search.position = Vector2(478,65)
	search.add_theme_font_override("font", MuTheme.body_font())
	search.add_theme_font_size_override("font_size", 16)
	search.add_theme_stylebox_override("normal", PanelSkin.face(false))
	search.add_theme_stylebox_override("focus", PanelSkin.face(true))
	search.size = Vector2(194,44)
	search.text_changed.connect(func(_s): _update(true))
	filter = _button(FILTERS[0],680,65,104)
	filter.pressed.connect(_cycle)
	prev = _button("上一页",16,313,90)
	next = _button("下一页",453,313,90)
	prev.pressed.connect(_turn.bind(-1))
	next.pressed.connect(_turn.bind(1))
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
	for i in 4:
		var count := 0
		for r in state.tabs[i]:
			if r.count > 0: count += 1
		tabs[i].text = "%s  %d%%" % [LABELS[i], 100.0*count/maxi(1,state.tabs[i].size())]
	_update(false)

func _select(i: int) -> void:
	selected = i
	search.clear()
	mode = 0
	_update(true)

func _cycle() -> void:
	mode = (mode+1)%3
	_update(true)

func _turn(step: int) -> void:
	page += step
	_update(false)

func _update(reset: bool) -> void:
	for i in 4: PanelSkin.chip(tabs[i], i == selected)
	PanelSkin.chip(filter, mode != 0)
	filter.text = FILTERS[mode]
	matches.clear()
	if not state.is_empty():
		var rows: Array = state.tabs[selected]
		for i in rows.size():
			var row: Dictionary = rows[i]
			if mode == 1 and row.count == 0 or mode == 2 and row.count > 0: continue
			if str(row.name).findn(search.text.strip_edges()) >= 0 or search.text.strip_edges().is_empty(): matches.append(i)
	page = 0 if reset else clampi(page,0,maxi(0,ceili(matches.size()/8.0)-1))
	prev.disabled = page == 0
	next.disabled = (page+1)*8 >= matches.size()
	panel.queue_redraw()

func _text(x: int,y: int,s: String,ink := IVORY,px := 15,width := -1) -> void:
	panel.draw_string(MuTheme.body_font(), Vector2(x,y), s, HORIZONTAL_ALIGNMENT_LEFT, width, px, ink)

func _paint() -> void:
	PanelSkin.draw_window(panel, Rect2(Vector2.ZERO,panel.size))
	MuTheme.draw_gold_corners(panel,Rect2(5,5,790,360))
	_text(21,37,"收集图鉴", GOLD,23)
	if state.is_empty():
		_text(330,220,"等待服务器同步",DIM,18)
		return
	_text(150,36,"已收录  %d" % state.total, IVORY,17)
	_text(289,36,"完整页  %d   ·   每页防御 +%d" % [state.pages,state.per], DIM,16)
	_text(543,36,"永久防御  +%d / %d" % [state.defense,state.cap], GOLD,17)
	for j in mini(8,matches.size()-page*8):
		var index := matches[page*8+j]
		_card(16+j%2*267,117+floori(j/2.0)*49,index,state.tabs[selected][index])
	if matches.is_empty(): _text(205,218,"没有符合条件的收录", DIM,16)
	var number := "%d / %d" % [page+1,maxi(1,ceili(matches.size()/8.0))]
	_text(161,341,"第  %s  页     ·     共 %d 条" % [number,matches.size()],IVORY,16)
	_rewards()

func _card(x: int,y: int,index: int,r: Dictionary) -> void:
	var done: bool = r.count > 0
	var box := Rect2(x,y,260,45)
	var edge := Color("976d35") if done else Color("493e31")
	panel.draw_rect(box,Color("352919") if done else Color("201d1a"))
	panel.draw_rect(box,edge,false,1)
	var path := "res://assets/ui/icons/item_%d.png" % int(r.get("id",0))
	if selected == 1 and ResourceLoader.exists(path):
		panel.draw_texture_rect(load(path),Rect2(x+4,y+4,37,37),false,Color.WHITE if done else Color("888888"))
	else:
		var mid := Vector2(x+23,y+22)
		var p := PackedVector2Array()
		for j in 5: p.append(mid+Vector2.UP.rotated(j*PI/2)*18)
		panel.draw_polyline(p,edge,1.5,true)
		_text(x+15,y+27,"%02d" % (index+1), GOLD if done else DIM,12)
	var detail: String = FOUND[selected] if done else "未收录"
	if selected == 0 and done:
		if r.get("first",0): detail += " " + Time.get_date_string_from_unix_time(int(r.first))
		else: detail += " · 历史记录"
	_text(x+47,y+19,r.name,GOLD if done else DIM,16,160)
	_text(x+47,y+37,detail,DIM,13)
	if selected == 0: _text(x+181,y+28,"× %d" % r.count,IVORY if done else DIM,14)
	elif done: _text(x+225,y+29,"◆",GOLD,17)

func _rewards() -> void:
	panel.draw_rect(Rect2(553,117,231,239),Color("292117"))
	panel.draw_rect(Rect2(553,117,231,239),Color("765631"),false,1)
	_text(568,141,"里程碑",GOLD,17)
	_text(706,140,"自动发放",DIM,14)
	var y := 149
	for r in state.rewards:
		panel.draw_line(Vector2(565,y), Vector2(771,y), Color("53412c"))
		var ink := GOLD if r.done else DIM
		_text(565,y+22,"%d" % r.goal,ink,15)
		var prize: String = "%d 金币" % r.gold
		if r.gems: prize += "  宝石 ×%d" % r.gems
		_text(605,y+22,prize,IVORY,14)
		if r.done: _text(755,y+22,"◆",GOLD,14)
		if r.title:
			y += 17
			_text(605,y+22,"称号 · " + r.title,GOLD,14)
		y += 31
	_text(566,345,"待发祝福宝石 ×%d" % state.pending if state.pending else "宝石奖励为祝福宝石",DIM,13)
