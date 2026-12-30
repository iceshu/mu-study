extends Control

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const GOLD := Color("ffd687")
const PALE := Color("fff1d8")
const DIM := Color("c2b59e")
const EDGE := Color("836039")
const SEALS := {1:"蛛",2:"龙",3:"牛",9:"鬼",10:"菇",11:"熊",14:"雪",15:"冰",16:"枪"}
var data := {}
var page := 0
var chosen := 0
var target := 0
var picks: Array[Button] = []
var action: Button
var prev: Button
var next: Button

func _ready() -> void:
	size = Vector2(768,240)
	for i in 3:
		var b := Button.new()
		add_child(b)
		b.position = Vector2(i*174,0)
		b.size = Vector2(164,182)
		b.flat = true
		b.focus_mode = FOCUS_NONE
		for style in ["normal","hover","pressed"]: b.add_theme_stylebox_override(style, StyleBoxEmpty.new())
		b.pressed.connect(_choose.bind(i))
		picks.append(b)
	prev = _button("上一套",0,92)
	next = _button("下一套",420,92)
	prev.pressed.connect(_turn.bind(-1))
	next.pressed.connect(_turn.bind(1))
	action = _button("",540,216)
	action.pressed.connect(_submit)

func _button(title: String, x: int, width: int) -> Button:
	var b := Button.new()
	add_child(b)
	PanelSkin.chip(b)
	b.text = title
	b.add_theme_font_override("font",MuTheme.body_font())
	b.add_theme_font_size_override("font_size",16)
	b.position = Vector2(x,195)
	b.size = Vector2(width,44)
	return b

func sync(snapshot: Dictionary, reset: bool) -> void:
	data = snapshot
	if reset: page = 0
	page = mini(page,data.rules.sets.size()-1)
	prev.disabled = page == 0
	next.disabled = page == data.rules.sets.size()-1
	if reset or not data.rules.sets[page].ids.has(float(chosen)): _choose(0)
	else: _update()

func _turn(step: int) -> void:
	page += step
	chosen = 0
	sync(data,false)

func _choose(index: int) -> void:
	chosen = int(data.rules.sets[page].ids[index])
	target = int(data.cards[str(chosen)].stars)+1
	_update()

func _update() -> void:
	var c: Dictionary = data.cards[str(chosen)]
	action.disabled = true
	if c.stars == data.rules.costs.size(): action.text = "已满星"
	elif c.stars+1 != target: action.text = "请重新选择卡牌"
	else:
		var cost := int(data.rules.costs[target-1])
		action.disabled = c.copies < cost
		action.text = ("收录" if target == 1 else "融合至 %d 星" % target) + "   ·   %d / %d 张" % [c.copies,cost]
	PanelSkin.chip(action,not action.disabled)
	queue_redraw()

func _submit() -> void:
	if action.disabled: return
	action.disabled = true
	GameApp.bind_card(chosen,target)

func _text(x: int,y: int,s: String,ink: Color,px: int,width: int) -> void:
	draw_string(MuTheme.body_font(),Vector2(x,y),s,HORIZONTAL_ALIGNMENT_CENTER,width,px,ink)

func _draw() -> void:
	if data.is_empty(): return
	var group: Dictionary = data.rules.sets[page]
	var n := 0
	for i in 3:
		var id := int(group.ids[i])
		var card: Dictionary = data.cards[str(id)]
		if card.stars > 0: n += 1
		_card(i*174,id,card)
	_text(95,224,"%02d  /  %02d     ·     %s" % [page+1,data.rules.sets.size(),group.name],PALE,17,322)
	draw_style_box(PanelSkin.face(false),Rect2(528,0,240,184))
	_text(528,27,"%s    %d / 3" % [group.name,n],GOLD,18,240)
	_text(528,52,"%s   防御 +%d" % ["套装已激活" if n == 3 else "集齐三张",group.defense],Color("a7e5be") if n == 3 else DIM,15,240)
	draw_line(Vector2(544,65),Vector2(752,65),EDGE)
	_text(528,91,"塔外击杀同名怪物  %d%% 掉落" % data.rules.chance,DIM,15,240)
	_text(528,115,"首张收录，重复卡融合升星",DIM,15,240)
	var c: Dictionary = data.cards[str(chosen)]
	_text(528,143,data.names[str(chosen)],GOLD,17,240)
	var hp := int(data.rules.hpPerStar)
	var stat: String = "生命 +%d" % (hp*c.stars)
	if c.stars < data.rules.costs.size(): stat += "   →   +%d" % (hp*(c.stars+1))
	_text(528,167,stat,PALE,16,240)

func _card(x: int,id: int,c: Dictionary) -> void:
	var owned: bool = c.stars > 0
	var edge := GOLD if chosen == id else (EDGE if owned else Color("51493e"))
	var ink := GOLD if owned else DIM
	var rect := Rect2(x,0,164,182)
	draw_rect(rect,Color("302216") if owned else Color("1e1c1a"))
	draw_rect(rect,edge,false,2 if chosen == id else 1)
	draw_rect(rect.grow(-5),edge.darkened(0.45),false,1)
	for corner in [Vector2(10,10),Vector2(154,10),Vector2(10,172),Vector2(154,172)]:
		draw_circle(Vector2(x,0)+corner,2,edge)
	var mid := Vector2(x+82,51)
	draw_circle(mid,34,Color("16110e"))
	draw_arc(mid,34,0,TAU,64,edge,1,true)
	for i in 8:
		var axis := Vector2.UP.rotated(PI*i/4)
		var side := axis.orthogonal()*5
		var tip := mid+axis*42
		draw_polyline(PackedVector2Array([mid+axis*32+side,tip,mid+axis*32-side]),edge,1,true)
	_text(x,62,SEALS.get(id,data.names[str(id)].left(1)),ink,32,164)
	_text(x,113,data.names[str(id)],PALE if owned else DIM,19,164)
	for k in 3: _text(x+46+k*24,138,"★",GOLD if k < c.stars else Color("776754"),19,24)
	var note: String = "同名卡 × %d" % c.copies if owned else ("可收录" if c.copies else "未收录")
	if c.stars == 3: note = "已满星"
	_text(x,163,note,Color("a7e5be") if c.copies and not owned else DIM,14,164)
