extends Control

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const GOLD := Color("ffd687")
const PALE := Color("fff1d8")
const DIM := Color("c2b59e")
const GREEN := Color("a7e5be")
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
	sync({},true)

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
	if not _valid_page():
		data = {}
		chosen = 0
		target = 0
		prev.disabled = true
		next.disabled = true
		action.disabled = true
		action.text = "等待同步"
		for b in picks: b.hide()
		queue_redraw()
		return
	for b in picks: b.show()
	prev.disabled = page == 0
	next.disabled = page == data.rules.sets.size()-1
	# Keep the original target on refresh: a changed star must require a fresh tap.
	if not reset:
		for id in data.rules.sets[page].ids:
			if int(id) == chosen:
				_update()
				return
	_choose(0)

func _valid_page() -> bool:
	if not data.get("rules") is Dictionary or not data.get("cards") is Dictionary or not data.get("names") is Dictionary: return false
	var rules: Dictionary = data.rules
	if not rules.get("sets") is Array or rules.sets.is_empty(): return false
	if not rules.get("costs") is Array or rules.costs.size() != 3: return false
	for cost in rules.costs:
		if not _count(cost) or cost < 1: return false
	if not _count(rules.get("chance")) or not _count(rules.get("hpPerStar")): return false
	page = clampi(page,0,rules.sets.size()-1)
	var group = rules.sets[page]
	if not group is Dictionary or not group.get("ids") is Array or group.ids.size() != picks.size(): return false
	if not group.get("name") is String or not _count(group.get("defense")): return false
	for id in group.ids:
		if not _count(id): return false
		var key := str(int(id))
		var card = data.cards.get(key)
		if not data.names.get(key) is String or not card is Dictionary: return false
		if not _count(card.get("stars")) or card.stars > rules.costs.size() or not _count(card.get("copies")): return false
	return true

func _count(value: Variant) -> bool:
	return (value is int or value is float) and value >= 0 and value == floor(value)

func _turn(step: int) -> void:
	if data.is_empty() or page + step < 0 or page + step >= data.rules.sets.size(): return
	page += step
	chosen = 0
	sync(data,false)

func _choose(index: int) -> void:
	if data.is_empty() or index < 0 or index >= picks.size(): return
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
		var verb := "收录首张" if target == 1 else "融合至 %d 星" % target
		action.text = verb + ("  ·  还差 %d 张" % (cost-c.copies) if action.disabled else "  ·  消耗 %d 张" % cost)
	PanelSkin.chip(action,not action.disabled)
	queue_redraw()

func _submit() -> void:
	if action.disabled: return
	action.disabled = true
	GameApp.bind_card(chosen,target)

func _text(x: int,y: int,s: String,ink: Color,px: int,width: int) -> void:
	draw_string(MuTheme.body_font(),Vector2(x,y),s,HORIZONTAL_ALIGNMENT_CENTER,width,px,ink)

func _set_hint(group: Dictionary) -> String:
	var missing := PackedStringArray()
	var ready := PackedStringArray()
	for id in group.ids:
		var key := str(int(id))
		var card: Dictionary = data.cards[key]
		if card.stars > 0: continue
		var need := int(data.rules.costs[0] - card.copies)
		if need > 0: missing.append("%s ×%d" % [data.names[key],need])
		else: ready.append(data.names[key])
	if not ready.is_empty():
		var hint := "可收录：" + "、".join(ready)
		if not missing.is_empty(): hint += "  ·  缺 " + "、".join(missing)
		return hint
	if not missing.is_empty(): return "还缺：" + "、".join(missing)
	return "已集齐 · 重复卡可融合升星"

func _preview(c: Dictionary) -> Array[String]:
	var stars := int(c.stars)
	var hp := int(data.rules.hpPerStar)
	var name_text: String = data.names[str(chosen)]
	if stars == data.rules.costs.size():
		return [name_text + "  ·  满星", "永久生命 +%d" % (stars*hp), "无需同名卡", "已停止掉落"]
	var cost := int(data.rules.costs[stars])
	var remaining := 0
	for level in range(stars,data.rules.costs.size()):
		remaining += int(data.rules.costs[level])
	var source := "塔外猎杀同名怪 · 掉率 %d%%" % int(data.rules.chance)
	if c.copies >= remaining: source = "满星材料已齐 · 停止掉落"
	return ["%s   %d 星 → %d 星" % [name_text,stars,stars+1],
		"永久生命  +%d → +%d" % [stars*hp,(stars+1)*hp],
		"同名卡 %d 张  ·  消耗 %d 张" % [c.copies,cost], source]

func _draw() -> void:
	if data.is_empty(): return
	var group: Dictionary = data.rules.sets[page]
	var n := 0
	for i in 3:
		var id := int(group.ids[i])
		var card: Dictionary = data.cards[str(id)]
		if card.stars > 0: n += 1
		_card(i*174,id,card)
	_text(95,207,"第 %d / %d 套" % [page+1,data.rules.sets.size()],DIM,14,322)
	_text(95,231,_set_hint(group),GREEN if n == group.ids.size() else GOLD,15,322)
	draw_style_box(PanelSkin.face(false),Rect2(528,0,240,184))
	var complete: bool = n == group.ids.size()
	_text(528,26,"%s   收录 %d / %d" % [group.name,n,group.ids.size()],GOLD,17,240)
	for i in group.ids.size():
		var collected: bool = data.cards[str(int(group.ids[i]))].stars > 0
		draw_rect(Rect2(547+i*69,36,64,4),GREEN if collected else Color("61503c"))
	var status := "已激活" if complete else "集齐后激活"
	_text(528,62,"套装防御 +%d   %s" % [group.defense,status],GREEN if complete else DIM,16,240)
	draw_line(Vector2(544,73),Vector2(752,73),EDGE)
	var c: Dictionary = data.cards[str(chosen)]
	var preview := _preview(c)
	_text(528,98,preview[0],GOLD,17,240)
	_text(528,123,preview[1],GREEN,16,240)
	_text(528,147,preview[2],PALE,16,240)
	_text(528,170,preview[3],DIM,14,240)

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
	if chosen == id:
		draw_colored_polygon(PackedVector2Array([Vector2(x+71,1),Vector2(x+93,1),Vector2(x+82,11)]),GOLD)
	var mid := Vector2(x+82,50)
	draw_circle(mid,29,Color("16110e"))
	draw_arc(mid,29,0,TAU,64,edge,1,true)
	for i in 8:
		var axis := Vector2.UP.rotated(PI*i/4)
		var side := axis.orthogonal()*5
		var tip := mid+axis*36
		draw_polyline(PackedVector2Array([mid+axis*27+side,tip,mid+axis*27-side]),edge,1,true)
	_text(x,60,SEALS.get(id,data.names[str(id)].left(1)),ink,30,164)
	_text(x,107,data.names[str(id)],PALE,19,164)
	if owned:
		_text(x+20,133,"已收录",PALE,15,54)
		for k in 3: _text(x+78+k*21,133,"★",GOLD if k < c.stars else Color("776754"),18,21)
		var note := "已满星"
		var can_fuse := false
		if c.stars < data.rules.costs.size():
			var need := int(data.rules.costs[int(c.stars)] - c.copies)
			can_fuse = need <= 0
			note = "可融合  ·  持有 %d 张" % c.copies if can_fuse else "融合还差 %d 张" % need
		_text(x,160,note,GREEN if can_fuse else DIM,15,164)
	else:
		var ready: bool = c.copies >= data.rules.costs[0]
		_text(x,133,"可收录  × %d" % c.copies if ready else "收录还差 %d 张" % (data.rules.costs[0]-c.copies),GREEN if ready else GOLD,16,164)
		_text(x,160,"选择后收录首张" if ready else "塔外猎杀同名怪 %d%%" % data.rules.chance,DIM,14,164)
