extends ColorRect

const KINDS := ["damage", "cooldown", "mana", "crit"]
const NAMES := ["强攻", "迅捷", "凝神", "会心"]
const STATS := ["伤害 +", "冷却 −", "耗蓝 −", "暴击率 +"]
const TINTS := [Color("ff8969"), Color("66e6ca"), Color("76bbff"), Color("d597ff")]
const GOLD := Color("f8d391")
const DIM := Color("bcaf99")
const EDGE := Color("755634")
const INK := Color("121116")
var board := Control.new()
var state := {}
var selected := 0
var waiting := true

func _ready() -> void:
	name = "RuneUI"
	z_index = 100
	color = Color(0.015, 0.012, 0.02, 0.88)
	add_child(board)
	board.size = Vector2(792, 360)
	get_viewport().size_changed.connect(_center)
	_center()
	GameApp.rune_result.connect(_receive)
	_render()
	GameApp.send_rune({"action":"view"})

func _center() -> void:
	size = get_viewport_rect().size
	board.scale = Vector2.ONE * minf(1, minf(size.x / 800, size.y / 368))
	board.position = ((size - board.size * board.scale) / 2).floor()

func _receive(data: Dictionary) -> void:
	waiting = false
	state = data
	if selected == 0 and data.get("skills") is Array:
		for sk in data.skills:
			selected = int(sk.id)
			if sk.learned: break
	_render()

func _style(bg: Color, edge: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(1)
	s.set_corner_radius_all(5)
	return s

func _box(x: int, y: int, w: int, h: int, bg: Color, edge := EDGE) -> void:
	var p := Panel.new()
	p.position = Vector2(x,y)
	p.size = Vector2(w,h)
	p.add_theme_stylebox_override("panel", _style(bg, edge))
	board.add_child(p)

func _label(txt: String, x: int, y: int, w: int, tint := GOLD, fs := 16) -> void:
	var l := Label.new()
	l.position = Vector2(x,y)
	l.size = Vector2(w,28)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	l.text = txt
	l.add_theme_font_override("font", MuTheme.title_font() if fs >= 19 else MuTheme.body_font())
	l.add_theme_font_size_override("font_size",fs)
	l.add_theme_color_override("font_color",tint)
	board.add_child(l)

func _button(id: String, txt: String, x: int, y: int, w: int, cb: Callable, active := false) -> Button:
	var b := Button.new()
	b.name = id
	b.text = txt
	b.position = Vector2(x,y)
	b.size = Vector2(w,44)
	b.add_theme_font_override("font", MuTheme.body_font())
	b.add_theme_font_size_override("font_size",16)
	b.add_theme_color_override("font_color",GOLD if active else Color("e6ded0"))
	b.add_theme_stylebox_override("normal",_style(Color("51341c") if active else Color("272329"), GOLD if active else EDGE))
	b.add_theme_stylebox_override("hover",_style(Color("413024"),GOLD))
	b.add_theme_stylebox_override("pressed",_style(EDGE,GOLD))
	b.add_theme_stylebox_override("disabled",_style(INK,Color("463a32")))
	b.pressed.connect(cb)
	board.add_child(b)
	return b

func _gem(c: Control, i: int, active: bool) -> void:
	var tint: Color = TINTS[i]
	var pts := PackedVector2Array([Vector2(0,-30),Vector2(22,-9),Vector2(16,16),Vector2(0,30),Vector2(-16,16),Vector2(-22,-9)])
	for n in 6:
		var a := pts[n]
		var b := pts[(n+1)%6]
		c.draw_colored_polygon(PackedVector2Array([a,b,Vector2(5,-6)]),tint.darkened([0.36,0.6,0.75,0.63,0.44,0.15][n]))
		c.draw_line(a,b,tint,1.5,true)
		if active: c.draw_line(a*1.18,b*1.18,GOLD,1.2,true)
	var glyphs := [[-9,5,0,-12,9,5,0,0,0,13], [7,-13,-7,1,4,1,-6,13], [0,-13,-8,4,0,11,8,4,0,-13], [-9,-9,9,9,0,0,-9,9,9,-9]]
	var path := PackedVector2Array()
	for j in range(0,glyphs[i].size(),2): path.append(Vector2(glyphs[i][j],glyphs[i][j+1]))
	c.draw_polyline(path, Color.WHITE, 2.3, true)

func _choose(id: int) -> void:
	selected = id
	_render()

func _send(action: String, i: int) -> void:
	if waiting: return
	waiting = true
	var q := {"action":action,"kind":KINDS[i]}
	if action != "buy": q.skill = selected
	_render()
	GameApp.send_rune(q)

func _render() -> void:
	for child in board.get_children():
		board.remove_child(child)
		child.queue_free()
	_box(0,0,792,360,INK,GOLD)
	_box(5,5,782,350,Color("1b181b"))
	_label("技能符文",14,15,154,GOLD,24)
	_button("Close","×",730,8,48,queue_free)
	if not state.get("skills") is Array or state.skills.is_empty():
		_label(str(state.get("msg","正在读取符文…")),80,160,632)
		return
	_label("装备精华   %d" % state.balance,507,15,213)
	_label("击杀怪物掉落  ·  分解装备兑换",179,15,320,DIM,15)
	_label("选择技能后，逐格镶嵌符文",179,38,320,DIM,13)
	_box(16,60,156,238,INK)
	_label("攻击技能",16,68,156,DIM)
	var skill := {}
	var row := 0
	var list: VBoxContainer
	var scroll: ScrollContainer
	if state.skills.size() > 3:
		scroll = ScrollContainer.new()
		scroll.position = Vector2(20, 99)
		scroll.size = Vector2(148, 194)
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		board.add_child(scroll)
		list = VBoxContainer.new()
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(list)
	for sk in state.skills:
		var current := selected == int(sk.id)
		if current: skill = sk
		var b := _button("Skill%d" % sk.id,sk.name,24,108+row*60,140,_choose.bind(int(sk.id)),current)
		b.icon = load("res://assets/ui/skills/skill_%d.webp" % sk.id)
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width",34)
		if list:
			b.custom_minimum_size.y = 44
			b.reparent(list, false)
			if current:
				scroll.ensure_control_visible.call_deferred(b)
		row += 1
	if skill.is_empty(): return
	var mask := int(skill.mask)
	var count := 0
	for i in 4:
		var x := 182 + i*150
		var active := (mask & (1<<i)) != 0
		if active: count += 1
		_box(x,60,144,238,Color("221f24") if active else INK, GOLD if active else EDGE)
		_label("槽%d  ·  %s" % [i + 1, NAMES[i]],x,65,144,TINTS[i] if active else DIM,14)
		var gem := Control.new()
		gem.position = Vector2(x+72,105)
		board.add_child(gem)
		gem.draw.connect(_gem.bind(gem,i,active))
		_label(NAMES[i]+"  ×%d" % state.stock[i],x,140,144,TINTS[i],19)
		_label(STATS[i]+"%d%%" % state.effects[i],x,166,144,Color("efe5d5"))
		_label("已镶嵌" if active else ("可镶嵌" if skill.learned and state.stock[i] > 0 else "暂无库存"),x,286,144,TINTS[i] if active else DIM,13)
		var btn := _button("Socket%d"%i,"卸下" if active else "镶嵌",x+8,198,128,_send.bind("unequip" if active else "equip",i),active)
		btn.disabled = waiting or not skill.learned or (not active and state.stock[i] <= 0)
		_button("Buy%d"%i,"兑 · %d 精华"%state.cost,x+8,247,128,_send.bind("buy",i)).disabled = waiting or state.balance < state.cost
	_label("套装  %d/4   ·   集齐额外伤害 +%d%%" % [count,state.set],175,311,350,GOLD if count == 4 else DIM)
	_label("卸下免费返还 · 购买消耗装备精华",175,335,350,DIM,12)
	_label("已激活" if count == 4 else "未激活",16,311,156,TINTS[1] if count == 4 else DIM)
	var msg := str(state.get("msg",""))
	if msg.is_empty(): msg = "符文可免费卸下" if skill.learned else "请先学习技能"
	_label("处理中…" if waiting else msg,522,311,252,GOLD if state.ok else TINTS[0],15)
