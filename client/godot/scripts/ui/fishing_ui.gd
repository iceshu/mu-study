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
var zone := ColorRect.new()
var cursor := ColorRect.new()
var ranks: Array[Label] = []
var records: Array[Label] = []
var sales: Array[Button] = []
var meals: Array[Button] = []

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
	info = _text("连接中…", 148, 14, 575, 16)
	_button("×", 738, 6, 44, queue_free)
	_bar(Rect2(18,55,756,1),Color("886831"))
	_bar(Rect2(381,68,1,270),Color("66502f"))
	spot = _text("", 22, 65, 342, 16, GOLD)
	_bar(Rect2(22,101,338,14),Color("4e402e"))
	_bar(Rect2(22,101,0,14),Color("279982"),zone)
	_bar(Rect2(22,96,4,24),Color("fff0be"),cursor)
	cursor.hide()
	note = _text("",22,122,344,14,MINT)
	cast = _button("抛竿",22,155,146,_cast,true)
	upgrade = _button("升级鱼竿",177,155,183,GameApp.fishing_action.bind("upgrade"))
	cast.disabled = true
	upgrade.disabled = true
	_text("鱼王榜   /   单尾最重",22,208,205,16,GOLD)
	_text("每 5 分钟更新",254,208,110,13,SOFT)
	for i in 5:
		ranks.append(_text("",24,233+i*21,335,14, TEXT if i else GOLD))
	_text("渔获手册",402,65,118,17,GOLD)
	_text("个人纪录  /  库存",553,65,207,14,SOFT)
	for i in 4:
		var y := 100+i*52
		_bar(Rect2(400,y,370,46),Color("30271b" if i%2==0 else "241f18"))
		records.append(_text("",409,y+10,177,14))
		sales.append(_button("出售",590,y+1,101,GameApp.fishing_action.bind("sell",i+1)))
		meals.append(_button("烹饪",697,y+1,73,GameApp.fishing_action.bind("cook",i+1)))
		sales[i].disabled = true
		meals[i].disabled = true
	food = _text("",402,312,370,14,MINT)
	GameApp.fishing_changed.connect(_reply)
	GameApp.fishing_action("info")

func _fit() -> void:
	var k := minf(1.36,minf((size.x-16)/DESIGN.x,(size.y-16)/DESIGN.y))
	panel.scale = Vector2.ONE*k
	panel.position = (size-DESIGN*k)*0.5

func _cast() -> void:
	if state.is_empty(): return
	GameApp.fishing_action("reel" if state.end > 0 else "cast")

func _reply(data: Dictionary) -> void:
	state = data
	received = Time.get_ticks_msec()
	info.text = "钓鱼 Lv.%d   %s       鱼竿 +%d       今日剩余  %d  竿" % [data.level, "满级" if data.level >= 10 else "(%d/%d)" % [data.progress,data.goal],data.rod,data.left]
	spot.text = data.spot + ("   ·   可垂钓" if data.near else "   ·   请靠近")
	note.text = data.msg if data.msg != "" else "指针进入青色区域时收竿，有机会钓到宝箱"
	cast.disabled = not data.near or (data.left <= 0 and data.end == 0)
	cast.text = "收竿" if data.end > 0 else "抛竿"
	upgrade.disabled = data.rod >= 4 or data.rod >= data.level or data.end > 0
	upgrade.text = "鱼竿已满级" if data.rod >= 4 else ("Lv.%d 可升竿" % (data.rod+1) if data.rod >= data.level else "升竿 · %d 金币" % data.cost)
	cursor.visible = data.end > 0
	zone.visible = cursor.visible
	if cursor.visible:
		zone.position.x = 22 + 338.0*data.open/data.end
		zone.size.x = 360-zone.position.x
	for i in 5:
		ranks[i].text = "等待首位渔王" if i==0 else ""
		if i < data.board.size():
			var row: Dictionary = data.board[i]
			ranks[i].text = "%02d     %d g      %s" % [row.rank,row.best,row.name]
	for i in 4:
		var s: Dictionary = data.species[i]
		records[i].text = "%s   %s   ×%d" % [s.Name,"%d g" % data.best[i] if data.best[i] else "—",data.stock[i]]
		sales[i].text = "售 %d 金" % s.Price
		sales[i].disabled = data.stock[i] <= 0 or cursor.visible
	_process(0)

func _process(_dt: float) -> void:
	if state.is_empty(): return
	var ms := Time.get_ticks_msec()-received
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
		state.end = 0
		cast.text = "抛竿"
		GameApp.fishing_action("info")
	elif elapsed >= state.open:
		note.text = "咬钩了！现在收竿"
