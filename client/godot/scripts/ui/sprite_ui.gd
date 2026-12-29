extends Control

const PanelSkin := preload("res://scripts/ui/hud_panel_style.gd")
const COLORS := preload("res://scripts/game/companion.gd").COLORS
const TYPES := ["攻击", "防御", "经验", "自动拾取"]
const GOLD := Color("ffd387")
const DIM := Color("cdbfa9")
var panel := Control.new()
var state: Dictionary
var buttons: Array[Button] = []
var tabs: Array[Button] = []
var tab := 0
var deadline := 0
var remaining := 0

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 22
	var shade := ColorRect.new()
	shade.color = MuTheme.PANEL_SHADE
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	shade.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed: queue_free())
	add_child(panel)
	panel.size = Vector2(746,366)
	panel.draw.connect(_paint)
	var close := Button.new()
	panel.add_child(close)
	close.position = Vector2(686,7)
	close.size = Vector2(44,44)
	close.text = "✕"
	MuTheme.apply_close_button(close)
	close.pressed.connect(queue_free)
	for label in ["陪伴", "进化", "孵化", "精华商店"]:
		var b := Button.new()
		panel.add_child(b)
		b.position = Vector2(176 + 124*tabs.size(),7)
		b.size = Vector2(116,44)
		b.text = label
		b.add_theme_font_override("font",MuTheme.body_font())
		b.pressed.connect(_select.bind(tabs.size()))
		tabs.append(b)
	resized.connect(_fit)
	_fit()
	GameApp.sprites_changed.connect(_update)
	_update(GameApp.sprites)
	GameApp.sprite_action()

func _fit() -> void:
	panel.scale = Vector2.ONE * minf(1.0, minf((size.x-16)/746, (size.y-12)/366))
	panel.position = ((size - panel.size * panel.scale) * 0.5).floor()

func _button(row: Dictionary, x: int, width: int, label: String, action: String, cost := 0, disabled := false) -> void:
	_action(x,63 + (int(row.id)-1)*66,width,label,action,int(row.id),cost,int(row.stage) if action=="evolve" else int(row.level),disabled)

func _action(x:int,y:int,width:int,label:String,action:String,id:int,fee:int,lv:int,disabled:=false) -> void:
	var b := Button.new()
	buttons.append(b)
	panel.add_child(b)
	PanelSkin.chip(b)
	b.position = Vector2(x,y)
	b.size = Vector2(width,44)
	b.add_theme_font_override("font", MuTheme.body_font())
	b.add_theme_font_size_override("font_size", 16)
	b.text = label
	b.disabled = disabled
	b.pressed.connect(GameApp.sprite_action.bind(action,id,fee,lv))

func _select(index:int) -> void:
	tab = index
	for i in tabs.size(): PanelSkin.chip(tabs[i],i==tab)
	_refresh()

func _process(_delta:float) -> void:
	if remaining <= 0: return
	var seconds := maxi(0,ceili((deadline-Time.get_ticks_msec())/1000.0))
	if seconds != remaining:
		remaining = seconds
		if tab == 2: _refresh()

func _update(data: Dictionary) -> void:
	state = data
	remaining = int(data.get("left",0))
	deadline = Time.get_ticks_msec()+remaining*1000
	_select(tab)

func _refresh() -> void:
	var data := state
	for b in buttons: b.queue_free()
	buttons.clear()
	panel.queue_redraw()
	if data.is_empty() or (tab>0 and not data.has("stages")): return
	if tab == 3:
		_action(392,216,242,"兑换祝福宝石 ×1","buy",0,int(data.price),0,int(data.essence)<int(data.price))
		return
	if tab == 2:
		var baby := int(data.baby)
		var brood := int(data.brood)
		if baby:
			var row: Dictionary = data.rows[baby-1]
			var owned := int(row.level)>0
			_action(356,219,150,"提升品质" if owned else "收养","adopt",baby,0,brood,owned and int(row.quality)>=int(data.grade))
			_action(516,219,164,"放生  +%d 精华" % int(data["yield"]),"release",baby,0,brood)
		elif data.incubating:
			_action(385,219,260,"立即孵化   %d 金币" % int(data.instant) if remaining else "免费破壳","hatch",0,int(data.instant) if remaining else 0,brood)
		else:
			_action(385,219,260,"放入精灵蛋 ×1","start",0,0,brood,not int(data.eggs))
		return
	for row in data.get("rows", []):
		if tab == 1:
			if int(row.stage)<3:
				var gate: Dictionary = data.stages[int(row.stage)]
				_button(row,592,124,"进化","evolve",int(gate.gems),int(row.level)<int(gate.level))
			continue
		if int(row.level) == 0:
			_button(row,616,100,"解锁" if row.ready else "未达成","unlock",int(row.goal),not row.ready)
			continue
		if int(row.level) < int(data.cap):
			_button(row,352,135,"金币 %d" % int(row.gold),"gold",int(row.gold))
			_button(row,494,115,"祝福 ×%d" % int(row.gems),"gems",int(row.gems))
		if int(row.id) != int(data.active): _button(row,616,100,"激活","activate")
	panel.queue_redraw()

func _text(x: int, y: int, s: String, ink: Color, px := 16) -> void:
	panel.draw_string(MuTheme.body_font(),Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,ink)

func _paint() -> void:
	PanelSkin.draw_window(panel,Rect2(Vector2.ZERO,panel.size))
	MuTheme.draw_gold_corners(panel,Rect2(Vector2(5,5),panel.size-Vector2(10,10)))
	_text(24,37,"精灵陪伴",GOLD,23)
	if state.is_empty() or (tab>0 and not state.has("stages")):
		_text(300,188,"等待服务器同步",DIM)
		return
	_text(25,345,["喂养提升 1 级   ·   仅陪伴中的精灵提供加成", "每阶属性 +2%   ·   拾取精灵每阶 +1 格", "首领和万魔塔掉落精灵蛋   ·   同类收养保留等级与阶位", "放生新孵化的精灵可获得精华"][tab],DIM,15)
	_text(470,345,str(state.get("msg","")),GOLD,15)
	if tab>=2:
		_nursery()
		return
	for r in state.get("rows", []):
		var i := int(r.id)-1
		var ink: Color = COLORS[i]
		var y := 85 + i*66
		var active := int(state.active) == i+1
		var rect := Rect2(17,y-30,712,60)
		panel.draw_rect(rect, Color("45301d") if active else Color("1e1c1c"))
		panel.draw_rect(rect,GOLD if active else Color("554333"),false,1)
		panel.draw_rect(Rect2(18,y-29,4,58),ink)
		_text(43,y+1,r.name,ink,20)
		for j in i+1:
			var p := Vector2(63+(j-i*0.5)*12,y+15)
			panel.draw_colored_polygon(PackedVector2Array([p+Vector2.UP*5,p+Vector2.RIGHT*4,p+Vector2.DOWN*5,p+Vector2.LEFT*4]),ink)
		_text(112,y+5,"Lv. %02d" % int(r.level) if r.level else "未解锁",DIM)
		if tab == 0: _text(198,y+6,"%s +%d%s" % [TYPES[i],int(r.bonus)," 格" if i==3 else "%"],ink,17)
		if tab == 1:
			var stage := int(r.stage)
			_text(198,y+6,"%s · %d 阶" % [GRADES[int(r.quality)-1] if r.level else "—", stage],ink,17)
			if stage == 3: _text(411,y+6,"已达最高阶",GOLD)
			else:
				var gate: Dictionary = state.stages[stage]
				_text(359,y+6,"Lv. %02d   /   祝福宝石 ×%d" % [int(gate.level),int(gate.gems)],DIM)
			continue
		if not r.level: _text(380,y+6,r.requirement,DIM)
		elif int(r.level) == int(state.cap): _text(451,y+6,"已满级",GOLD)
		if active: _text(639,y+6,"陪伴中",GOLD,18)

const GRADES := ["普通","稀有","史诗"]

func _nursery() -> void:
	var shop := tab == 3
	var baby := int(state.baby)
	var ink: Color = COLORS[1] if shop else (COLORS[baby-1] if baby else GOLD)
	var center := Vector2(178,182)
	panel.draw_rect(Rect2(18,58,710,256),Color("171416"))
	for radius in [104,98,76]:
		panel.draw_arc(center,radius,0,TAU,96,Color(ink,0.37),1.5,true)
	for i in 12:
		panel.draw_circle(center+Vector2.RIGHT.rotated(i*TAU/12)*98,3,ink)
	for i in 32: panel.draw_circle(center,94-i*2,Color(ink,0.022))
	var shape := PackedVector2Array()
	var sides := 6 if shop else 48
	for i in sides:
		var a := i*TAU/sides
		shape.append(center+Vector2(sin(a)*42*(1-0.18*cos(a)),-57*cos(a)))
	panel.draw_colored_polygon(shape,ink.darkened(0.62))
	shape.append(shape[0])
	panel.draw_polyline(shape,ink,3,true)
	panel.draw_colored_polygon(PackedVector2Array([center+Vector2.UP*32,center+Vector2.RIGHT*15,center+Vector2.DOWN*32,center+Vector2.LEFT*15]),ink)
	var title := "精灵蛋   × %d" % int(state.eggs)
	var detail := "孵化耗时 %d 秒   ·   随机种类与品质" % int(state.seconds)
	if shop:
		title = "持有精华   %d" % int(state.essence)
		detail = "%d 精华 / 颗   ·   可用于喂养或进化" % int(state.price)
	elif baby:
		title = "%s   ·   %s" % [state.rows[baby-1].name,GRADES[int(state.grade)-1]]
		detail = "可收养新种类或提升同类品质"
	elif state.incubating:
		title = "孵化中   %02d:%02d" % [remaining/60,remaining%60] if remaining else "即将破壳"
		detail = "倒计时结束后可免费破壳"
		panel.draw_arc(center,104,-PI/2,TAU*(1.0-float(remaining)/state.seconds)-PI/2,96,ink,4,true)
	_text(356,130,title,ink,26)
	_text(356,174,detail,DIM,17)
