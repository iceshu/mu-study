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
var replay := false
var beast_report := false
var deadline := 0
var remaining := 0
var trip_clock := 0
var trip_tick := 0
var agent := 0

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
	for label in ["陪伴", "进化", "孵化", "商店", "竞技", "宠物", "远征", "神兽"]:
		var b := Button.new()
		panel.add_child(b)
		b.position = Vector2(122 + 70*tabs.size(),7)
		b.size = Vector2(67,44)
		b.add_theme_font_size_override("font_size", 15)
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
	if action == "select_agent":
		PanelSkin.chip(b,agent == id)
		b.pressed.connect(func() -> void:
			agent = id
			_refresh())
	elif action == "beast_report":
		b.pressed.connect(func() -> void:
			beast_report = not beast_report
			_refresh())
	elif action == "season":
		b.pressed.connect(_open_season)
	elif action == "replay":
		b.pressed.connect(func() -> void:
			replay = not replay
			_refresh())
	else:
		b.pressed.connect(GameApp.sprite_action.bind(action,id,fee,lv))

func _open_season() -> void:
	if not panel.visible: return
	const Board = preload("res://scripts/ui/countseason_ui.gd")
	var board := Board.new()
	board.kind = {6: Board.Kind.EXPEDITION, 7: Board.Kind.BEAST}.get(tab, Board.Kind.SPRITE)
	panel.hide()
	board.tree_exited.connect(panel.show)
	add_child(board)

func _select(index:int) -> void:
	tab = index
	for i in tabs.size(): PanelSkin.chip(tabs[i],i==tab)
	_refresh()

func _process(_delta:float) -> void:
	if trip_clock and Time.get_ticks_msec() >= trip_tick + 1000:
		var elapsed := (Time.get_ticks_msec() - trip_tick) / 1000
		trip_tick += elapsed * 1000
		var previous := trip_clock
		trip_clock += elapsed
		if tab == 6:
			panel.queue_redraw()
			for trip in state.expedition.trips:
				if previous < int(trip.ready) and int(trip.ready) <= trip_clock:
					_refresh()
					break
	if remaining <= 0: return
	var seconds := maxi(0,ceili((deadline-Time.get_ticks_msec())/1000.0))
	if seconds != remaining:
		remaining = seconds
		if tab == 2: _refresh()

func _update(data: Dictionary) -> void:
	if tab == 4 and int(data.get("arena",{}).get("serial",0)) > int(state.get("arena",{}).get("serial",0)):
		replay = true
	if tab == 7 and state.has("beast") and int(data.get("beast",{}).get("serial",0)) > int(state.beast.serial):
		beast_report = true
	state = data
	trip_clock = int(data.get("expedition",{}).get("now",0))
	trip_tick = Time.get_ticks_msec()
	if trip_clock:
		var ids: Array = data.expedition.available
		if not ids.has(agent): agent = 0 if ids.is_empty() else int(ids[0])
	remaining = int(data.get("left",0))
	deadline = Time.get_ticks_msec()+remaining*1000
	_select(tab)

func _refresh() -> void:
	var data := state
	for b in buttons: b.queue_free()
	buttons.clear()
	panel.queue_redraw()
	if data.is_empty() or (tab>0 and not data.has("stages")): return
	if tab == 7:
		if not data.has("beast"): return
		var beast: Dictionary = data.beast
		var blocked := not bool(beast.me.ready) or not bool(beast.rival.ready) or not int(beast.left)
		_action(18,300,84,"刷新","info",0,0,0)
		_action(422,300,136,"返回对阵" if beast_report else "上场战报","beast_report",0,0,0,str(beast.replay).is_empty())
		_action(566,300,161,"挑战神兽" if int(beast.left) else "今日已达上限","beast",int(beast.ticket),0,int(beast.serial),blocked)
		PanelSkin.chip(buttons.back(),not blocked)
		_action(110,300,90,"赛季榜","season",0,0,0)
		return
	if tab == 6:
		if trip_clock:
			_trip_actions(data.expedition)
			_action(618,319,104,"赛季榜","season",0,0,0)
		return
	if tab == 5:
		if data.has("pets"): _pet_actions(data.pets)
		return
	if tab == 4:
		if not data.has("arena"): return
		var a: Dictionary = data.arena
		var locked := not int(data.active) or not int(a.rival.id) or not int(a.left)
		_action(366,266,108,"返回竞技" if replay else "上场战报","replay",0,0,0,str(a.replay).is_empty())
		_action(580,266,136,"挑战镜像" if int(a.left) else "今日已达上限","duel",int(a.ticket),0,int(a.serial),locked)
		_action(482,266,90,"赛季榜","season",0,0,0)
		return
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

func _paint_beast(a: Dictionary) -> void:
	_text(23,84,"神兽竞技",GOLD,21)
	_text(145,83,"今日剩余  %d / %d" % [a.left,a.daily],DIM)
	_text(307,83,"积分  %d" % a.me.points,GOLD)
	var rank: String = "第 %d 名" % a.rank if int(a.rank) else "未上榜"
	_text(522,83,"天梯榜   ·   " + rank,GOLD,18)
	for rect in [Rect2(18,97,480,188),Rect2(509,97,218,188)]:
		panel.draw_rect(rect,Color("191718"))
		panel.draw_rect(rect,Color("80603c"),false,1)
	var leaders: Array = a.top if a.top is Array else []
	if leaders.is_empty(): _text(559,175,"等待队伍入榜",DIM)
	for i in leaders.size():
		var y := 132 + 45*i
		_text(521,y,"0%d" % (i+1),[GOLD,Color("bad5ea"),Color("da956b")][i],18)
		_text(552,y,str(leaders[i].name).left(5),DIM)
		_text(644,y,str(leaders[i].points),GOLD)
	_text(534,270,"每 5 分钟更新一次",DIM,15)
	if beast_report:
		var lines := str(a.replay).split("\n")
		for i in lines.size(): _text(104,131+i*31,lines[i],GOLD if i==0 or i==4 else DIM,18)
	else:
		for i in 2:
			var t: Dictionary = a.me if not i else a.rival
			var x := 34 + 264*i
			var ink := Color("90d9dc") if not i else Color("f8a17e")
			panel.draw_rect(Rect2(x,113,4,19),ink)
			_text(x+11,129,"我的战队" if not i else str(t.name).left(8) if t.ready else "暂无对手",ink,18)
			if i and not t.ready:
				_text(x,182,"等待其他队伍入榜",DIM)
				continue
			_text(x,165,str(t.mount).left(6),DIM,17)
			_text(x,199,str(t.pet).left(6),DIM,17)
			_text(x+109,165,"冲锋 %d" % t.charge,GOLD)
			_text(x+109,199,"追击 %d" % t.strike,GOLD)
			_text(x,234,"合计战力   %d" % (int(t.charge)+int(t.strike)),ink,18)
		panel.draw_colored_polygon(PackedVector2Array([Vector2(258,139),Vector2(284,175),Vector2(258,211),Vector2(232,175)]),Color("51351e"))
		_text(244,182,"VS",GOLD,21)
		_text(34,271,"胜  +%d 分  +%d 金币      败  −%d 分  +%d 金币" % [a.gain,a.gold,a.loss,a.consolation],DIM,15)
	var hint := "三轮总伤害决胜，平局守方胜"
	if not a.me.ready: hint = "请装备坐骑并让宠物跟随"
	if state.get("msg","") != "": hint = state.msg
	_text(210,328,str(hint).left(14),DIM,14)

func _paint() -> void:
	PanelSkin.draw_window(panel,Rect2(Vector2.ZERO,panel.size))
	MuTheme.draw_gold_corners(panel,Rect2(Vector2(5,5),panel.size-Vector2(10,10)))
	_text(24,37,"精灵陪伴",GOLD,23)
	if state.is_empty() or (tab>0 and not state.has("stages")):
		_text(300,188,"等待服务器同步",DIM)
		return
	if tab == 7:
		if state.has("beast"): _paint_beast(state.beast)
		else: _text(282,188,"神兽竞技暂未开放",DIM)
		return
	if tab == 6:
		if trip_clock: _paint_trips(state.expedition)
		else: _text(282,188,"远征暂未开放",DIM)
		return
	if tab == 5:
		if state.has("pets"): _paint_pets(state.pets)
		else: _text(282,188,"宠物收藏暂未开放",DIM)
		return
	if tab == 4:
		if state.has("arena"): _arena(state.arena)
		else: _text(282,188,"竞技场暂未开放",DIM)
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

const Growth = preload("res://scripts/ui/companion_growth.gd")

func _pet_away(id: int) -> bool:
	for trip in state.get("expedition", {}).get("trips", []):
		if int(trip.agent) == id: return true
	return false

func _pet_actions(data: Dictionary) -> void:
	var p: Dictionary = data.collection
	for i in 4:
		var x := 28 + i*179
		var lv := int(p.levels[i])
		if lv == 0:
			_action(x,266,153,"孵化  ×1 蛋","pet_hatch",i+1,0,0,int(p.eggs)<1)
			continue
		var full := lv >= int(data.rules.cap)
		var fee := lv * int(data.rules.feed)
		var evolves := lv % int(data.rules.step) == 0
		var label := ("进化" if evolves else "喂养") + " %d 金币" % fee
		_action(x,216,153,"已满级" if full else label,"pet_feed",i+1,fee,lv,full or fee > int(data.get("gold",fee)))
		var active := int(p.active) == i+1
		var away := _pet_away(i+1)
		_action(x,266,153,"远征中" if away else ("收回" if active else "跟随"),"pet_rest" if active else "pet_follow",i+1,0,lv,away)
		PanelSkin.chip(buttons.back(), active)

func _paint_pets(data: Dictionary) -> void:
	var p: Dictionary = data.collection
	var rules: Dictionary = data.rules
	var owned := 0
	for i in 4:
		var lv := int(p.levels[i])
		if lv: owned += 1
		var x := 104 + i*179
		var active := int(p.active) == i+1
		var ink: Color = COLORS[i] if lv else Color("948778")
		var rect := Rect2(x-85,91,171,227)
		panel.draw_rect(rect,Color("33251b") if active else Color("191617"))
		panel.draw_rect(rect,GOLD if active else Color("695036"),false,1)
		var center := Vector2(x,120)
		for r in [20,24]: panel.draw_arc(center,r,0,TAU,48,Color(ink,0.45),1,true)
		for r in 14: panel.draw_circle(center,21-r,Color(ink,0.04))
		if lv:
			for side in [-1,1]:
				for j in 3:
					var tip := Vector2(side*(49-j*8),-22+j*13)
					panel.draw_colored_polygon(PackedVector2Array([center,center+tip,center+tip+Vector2(-side*10,11)]),ink.darkened(j*0.17))
		panel.draw_circle(center,14,ink.darkened(0.45))
		panel.draw_circle(center,10,ink.lightened(0.45))
		panel.draw_circle(center-Vector2(3,3),4,Color.WHITE)
		var title := str(rules.names[i]) + ("  ·  跟随中" if active else "")
		_text(x-MuTheme.body_font().get_string_size(title,0,-1,18).x/2,163,title,ink,18)
		Growth.draw_track(panel,data.get("growth",{}),Vector2(x-60,177),lv,120)
		if lv:
			var defense := int(rules.defense)+(lv-1)/int(rules.step)
			var preview := "Lv.%d   防御 +%d" % [lv,defense]
			if lv < int(rules.cap): preview = "Lv.%d→%d  防 %d→%d" % [lv,lv+1,defense,int(rules.defense)+lv/int(rules.step)]
			_text(x-68,204,preview,DIM,15)
		else:
			_text(x-49,208,"孵化 · 防御 +%d" % rules.defense,DIM,15)
			_text(x-56,245,"塔外首领掉蛋",GOLD)
	var track: Dictionary = data.get("growth",{})
	_text(24,78,"蛋 ×%d   金币 %d   防御 +%d" % [p.eggs,data.get("gold",0),data.bonus],GOLD,16)
	_text(332,78,Growth.summary(track,owned),Growth.MINT if owned == 4 else DIM,16)
	_text(24,345,Growth.roadmap(track,"级"),DIM,15)
	_text(470,345,str(state.get("msg","")),GOLD,15)

func _agent_name(id: int) -> String:
	return "佣兵" if id == 5 else str(state.pets.rules.names[id-1])

func _trip_actions(data: Dictionary) -> void:
	var x := 118
	for id in data.available:
		_action(x,64,94,_agent_name(int(id)),"select_agent",int(id),0,0)
		x += 99
	for i in 3:
		var t: Dictionary = data.trips[i]
		var r: Dictionary = data.routes[i]
		x = 33 + i*238
		if int(t.agent):
			var busy := int(t.ready) > trip_clock
			_action(x,262,204,"远征中" if busy else "领取战利品","claim_trip",i+1,0,int(t.serial),busy)
		elif i and not t.unlocked:
			_action(x,262,204,"解锁  %d 金币" % int(r.fee),"unlock_trip",i+1,int(r.fee),int(t.serial),int(data.gold)<int(r.fee))
		else:
			_action(x,262,204,"派遣  " + _agent_name(agent) if agent else "暂无伙伴","dispatch",i+1,agent,int(t.serial),not agent)
		if int(t.agent) and int(t.ready)<=trip_clock: PanelSkin.chip(buttons.back(),true)

func _paint_trips(data: Dictionary) -> void:
	_text(24,92,"远征派遣",GOLD,19)
	if not agent: _text(126,91,"请收回跟随宠物或雇用在役佣兵",DIM)
	_text(618,91,"金币 %d" % int(data.gold),DIM,14)
	for i in 3:
		var t: Dictionary = data.trips[i]
		var r: Dictionary = data.routes[i]
		var id := int(t.agent)
		var loot: Dictionary = t if id else r
		var left := maxi(0,int(t.ready)-trip_clock)
		var ink: Color = [Color("92d6b0"),Color("94cbfa"),Color("efa168")][i]
		var x := 20+i*238
		var rect := Rect2(x,116,230,201)
		panel.draw_rect(rect,Color("181517"))
		panel.draw_rect(rect,ink.darkened(0.55),false,1)
		var c := Vector2(x+42,159)
		for radius in [25,30]: panel.draw_arc(c,radius,0,TAU,48,Color(ink,0.45),1,true)
		for j in 8:
			var v := Vector2.UP.rotated(j*TAU/8)
			var tip := c+v*(29 if j%2==0 else 15)
			for side in [-1,1]:
				panel.draw_colored_polygon(PackedVector2Array([c,tip,c+v.rotated(side*PI/4)*8]),ink if side==1 else ink.darkened(0.55))
		panel.draw_circle(c,4,GOLD)
		_text(x+84,152,str(r.name),ink,21)
		_text(x+84,178,"%02d:%02d:%02d" % [int(loot.seconds)/3600,int(loot.seconds)/60%60,int(loot.seconds)%60],DIM)
		_text(x+20,211,"金币 +%d    精华 +%d" % [int(loot.gold),int(loot.essence)],GOLD,17)
		var status := "待派遣" if not i or t.unlocked else "永久解锁"
		if id:
			status = _agent_name(id) + ("   %02d:%02d:%02d" % [left/3600,left/60%60,left%60] if left else "   已归队")
		_text(x+20,242,status,ink)
		panel.draw_rect(Rect2(x+15,250,200,3),Color("453727"))
		if id: panel.draw_rect(Rect2(x+15,250,200*(1.0-float(left)/int(t.seconds)),3),ink)
	_text(24,345,"离线计时   ·   领取后伙伴归队   ·   佣兵远征期间不助战",DIM,15)
	_text(422,345,str(state.get("msg","")),GOLD,14)

func _arena(a: Dictionary) -> void:
	for rect in [Rect2(18,58,326,264),Rect2(354,58,374,264)]:
		panel.draw_rect(rect,Color("191617"))
		panel.draw_rect(rect,Color("705333"),false,1)
	_text(36,94,"天梯积分   %d" % int(a.points),GOLD,22)
	_text(240,93,"第 %d 名" % int(a.rank) if int(a.rank) and int(state.active) else "未上榜",DIM)
	_text(36,129,"今日免费挑战     %d / %d" % [int(a.left),int(a.daily)],Color("89e6c4"),18)
	panel.draw_line(Vector2(36,148),Vector2(326,148),Color("705333"))
	_text(36,178,"天梯前三     ·     每 5 分钟更新",DIM,15)
	if a.top:
		for i in a.top.size():
			var row: Dictionary = a.top[i]
			var y: int = 214+i*40
			_text(36,y,"0%d" % (i+1),GOLD,18)
			_text(78,y,str(row.name).left(8),DIM)
			_text(250,y,str(int(row.points)),GOLD,17)
	else: _text(36,225,"暂无排名",DIM)
	var rival: Dictionary = a.rival
	if replay:
		var lines := str(a.replay).split("\n")
		for i in lines.size():
			_text(380,87+i*27,lines[i],GOLD if i==0 or i==6 else DIM,17)
	elif not int(rival.id):
		_text(387,161,"暂无其他玩家的精灵镜像",GOLD,20)
		_text(387,204,"请在下一轮天梯更新后再来",DIM)
	else:
		var ink: Color = COLORS[int(rival.id)-1]
		var center := Vector2(425,153)
		for r in [44,50]: panel.draw_arc(center,r,0,TAU,64,Color(ink,0.5),1.5,true)
		for i in 8:
			var v := Vector2.UP.rotated(i*TAU/8)
			panel.draw_colored_polygon(PackedVector2Array([center+v*38,center+v.rotated(0.65)*16,center+v*9]),ink if i%2==0 else ink.darkened(0.55))
		_text(494,105,"镜像   ·   "+str(rival.name).left(8),DIM)
		_text(494,147,"%s    Lv.%d" % [state.rows[int(rival.id)-1].name,int(rival.level)],ink,25)
		_text(494,184,"%s   /   %d 阶   /   %d 分" % [GRADES[int(rival.quality)-1],int(rival.stage),int(rival.points)],DIM)
		_text(380,240,"五回合累计伤害决胜，平局守方胜" if int(state.active) else "请先在陪伴页激活精灵",GOLD)
	_text(24,346,"胜  +%d 分 / %d 金币     负  -%d 分 / %d 金币" % [int(a.gain),int(a.gold),int(a.loss),int(a.consolation)],DIM,15)
	_text(486,346,str(state.get("msg","")),GOLD,15)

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
