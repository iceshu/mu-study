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
	if action == "pet_page":
		PanelSkin.chip(b,pet_page == id)
		b.pressed.connect(func() -> void:
			pet_page = id
			_refresh())
	elif action == "pet_mode":
		PanelSkin.chip(b,pet_batch == (id == 1))
		b.pressed.connect(func() -> void:
			pet_batch = id == 1
			_refresh())
	elif action == "select_agent":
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
		if tab == 2:
			# Keep the paid action stable under a held touch until the fee changes.
			if remaining: panel.queue_redraw()
			else: _refresh()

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
		var blocked_reason := _challenge_block(a)
		_action(366,266,108,"返回竞技" if replay else "上场战报","replay",0,0,0,str(a.replay).is_empty())
		_action(580,266,136,"挑战镜像" if blocked_reason.is_empty() else blocked_reason,"duel",int(a.ticket),0,int(a.serial),not blocked_reason.is_empty())
		PanelSkin.chip(buttons.back(),blocked_reason.is_empty())
		_action(482,266,90,"赛季榜","season",0,0,0)
		_action(245,99,82,"刷新","info",0,0,0)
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
			var blocked := owned and int(row.quality)>=int(data.grade)
			_action(356,219,150,"品质不升" if blocked else ("提升品质" if owned else "收养"),"adopt",baby,0,brood,blocked)
			var overflow := _release_overflow()
			_action(516,219,164,"请先兑换精华" if overflow else "放生  +%d 精华" % int(data["yield"]),"release",baby,0,brood,overflow)
		elif data.incubating:
			var fee := int(data.instant) if remaining else 0
			var shortfall := fee - int(data.get("gold",fee))
			var label := "立即孵化   %d 金币" % fee if remaining else "免费破壳"
			_action(385,219,260,"还差 %d 金币" % shortfall if shortfall>0 else label,"hatch",0,fee,brood,shortfall>0)
		else:
			_action(385,219,260,"放入精灵蛋 ×1" if int(data.eggs) else "暂无精灵蛋","start",0,0,brood,not int(data.eggs))
		return
	for row in data.get("rows", []):
		if tab == 1:
			if int(row.stage)<data.stages.size():
				var gate: Dictionary = data.stages[int(row.stage)]
				var missing := int(gate.level)-int(row.level)
				var label := "先解锁" if not row.level else ("还差 %d 级" % missing if missing>0 else "进化")
				var deficit := int(gate.gems)-int(data.get("bless",gate.gems))
				if missing<=0 and deficit>0: label = "缺 %d 颗祝福" % deficit
				_button(row,592,124,label,"evolve",int(gate.gems),missing>0 or deficit>0)
				PanelSkin.chip(buttons.back(),not buttons.back().disabled)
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
	_text(25,345,["喂养提升 1 级   ·   仅陪伴中的精灵提供加成", "按当前等级预览   ·   陪伴页升级，商店兑换祝福宝石", "首领和万魔塔掉落精灵蛋   ·   同类收养保留等级与阶位", "放生新孵化的精灵可获得精华"][tab],DIM,15)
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
			var full: bool = stage >= state.stages.size()
			var grade: String = GRADES[int(r.quality)-1] if r.level else "未拥有"
			_text(202,y+5,grade,ink)
			_text(274,y-4,"%d 阶" % stage if full else "%d → %d 阶" % [stage,stage+1],GOLD)
			_text(386,y-4,_evolution_preview(r,full),ink,17)
			if full:
				_text(619,y+6,"已满阶",GOLD,18)
			else:
				var gate: Dictionary = state.stages[stage]
				var cost := int(gate.gems)
				var balance := int(state.get("bless",cost))-cost
				_text(274,y+18,"需 Lv.%02d" % gate.level,GOLD if int(r.level)>=int(gate.level) else DIM,15)
				var info := "祝福 ×%d" % cost
				if state.has("bless"): info += "   ·   缺 %d" % -balance if balance<0 else "   ·   余 %d" % balance
				_text(386,y+18,info,Color("ffa581") if balance<0 else DIM,15)
			continue
		if not r.level: _text(380,y+6,r.requirement,DIM)
		elif int(r.level) == int(state.cap): _text(451,y+6,"已满级",GOLD)
		if active: _text(639,y+6,"陪伴中",GOLD,18)

# Sprite.power (spriteevo.go): hold level and quality fixed for this comparison.
func _evolution_preview(row: Dictionary, full: bool) -> String:
	var i := int(row.id)-1
	var unit := " 格" if i==3 else "%"
	var value := int(row.bonus)
	var text := "%s +%d%s" % [TYPES[i],value,unit]
	if not full:
		text += " → +%d%s" % [value+(1 if i==3 else 2),unit]
	return text

const Growth = preload("res://scripts/ui/companion_growth.gd")

const PetGrowth = preload("res://scripts/ui/pet_growth.gd")
var pet_batch := false
var pet_page := 0

func _pet_away(id: int) -> bool:
	for trip in state.get("expedition", {}).get("trips", []):
		if int(trip.agent) == id: return true
	return false

func _pet_actions(data: Dictionary) -> void:
	if data.has("training"):
		if pet_page:
			_training_actions(data)
			return
		_action(590,308,135,"繁育 · 书 · 榜","pet_page",1,0,0)
	var p: Dictionary = data.collection
	for i in 4:
		var x := 28 + i*179
		var lv := int(p.levels[i])
		if lv == 0:
			_action(x,254,153,"孵化  ×1 蛋" if int(p.eggs) else "缺少宠物蛋","pet_hatch",i+1,0,0,int(p.eggs)<1)
			continue
		var full := lv >= int(data.rules.cap)
		var q := PetGrowth.quote(data,lv,pet_batch)
		var missing := int(q.fee) - int(data.get("gold",q.fee))
		var label: String = ("进化" if q.evolves else "喂养") + " %d 金币" % q.fee
		if missing > 0: label = "还差 %d 金币" % missing
		_action(x,207,153,"已满级" if full else label,"pet_feed_gate" if pet_batch else "pet_feed",i+1,q.fee,lv,full or missing > 0)
		var active := int(p.active) == i+1
		var away := _pet_away(i+1)
		_action(x,254,153,"远征中" if away else ("收回" if active else "跟随"),"pet_rest" if active else "pet_follow",i+1,0,lv,away)
		PanelSkin.chip(buttons.back(), active)
	_action(20,308,94,"喂养 1 级","pet_mode",0,0,0)
	_action(119,308,146,"批量至下一阶","pet_mode",1,0,0)

func _pet_line(x: int, y: int, label: String, ink: Color) -> void:
	panel.draw_string(MuTheme.body_font(),Vector2(x-84,y),label,HORIZONTAL_ALIGNMENT_CENTER,168,15,ink)

func _paint_pets(data: Dictionary) -> void:
	if pet_page and data.has("training"):
		_paint_training(data)
		return
	var p: Dictionary = data.collection
	var rules: Dictionary = data.rules
	var owned := 0
	for level in p.levels:
		if int(level): owned += 1
	var track: Dictionary = data.get("growth",{})
	for i in 4:
		var lv := int(p.levels[i])
		var x := 104 + i*179
		var active := int(p.active) == i+1
		var ink: Color = COLORS[i] if lv else Color("948778")
		var rect := Rect2(x-85,88,171,215)
		panel.draw_rect(rect,Color("33251b") if active else Color("191617"))
		panel.draw_rect(rect,GOLD if active else Color("695036"),false,1)
		var center := Vector2(x,115)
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
		var status := "跟随中" if active else ("已收藏" if lv else "未收藏")
		if _pet_away(i+1): status = "远征中"
		_pet_line(x,153,"%s  ·  %s" % [rules.names[i],status],ink if lv else DIM)
		Growth.draw_track(panel,track,Vector2(x-60,163),lv,120)
		if lv:
			var q := PetGrowth.quote(data,lv,pet_batch)
			var preview := "Lv.%d   防御 +%d" % [lv,q.defense]
			if lv < int(q.target): preview = "Lv.%d→%d  防 %d→%d" % [lv,q.target,q.defense,q.defense+q.gain]
			_pet_line(x,183,preview,DIM)
			var hint: String = "已达等级上限" if lv >= int(rules.cap) else "%d 级 · %s · 生命 +%d" % [q.gate,q.passive,q.hp]
			if q.hp == 0 and lv < int(rules.cap): hint = "%d 级 · %s" % [q.gate,q.passive]
			_pet_line(x,201,hint,Growth.MINT if q.evolves else GOLD)
		else:
			_pet_line(x,190,"孵化 · 防御 +%d" % rules.defense,DIM)
			if owned == 3 and track.has("complete"): _pet_line(x,214,"集齐 · 生命 +%d" % track.complete,Growth.MINT)
			_pet_line(x,239,"塔外首领掉蛋 %d%%" % rules.get("chance",25),GOLD)
	_text(24,78,"蛋 ×%d   金币 %d   防御 +%d" % [p.eggs,data.get("gold",0),data.bonus],GOLD,16)
	_text(332,78,Growth.summary(track,owned),Growth.MINT if owned == 4 else DIM,16)
	if int(data.get("heal",0)) > 0:
		_text(274,326,"%d阶 攻+%d 宠疗%d%%/%d秒 拾取%s" % [data.stage,data.attack,data.heal,rules.cooldown,"开" if p.get("autoLoot",false) else "关"],Growth.MINT,15)
	else:
		_text(274,326,"收藏加成永久叠加，不必跟随。",DIM,15)
	var msg := str(state.get("msg",""))
	_text(274,347,"塔外首领掉蛋 %d%% · 喂养金币成长" % rules.get("chance",25) if msg.is_empty() else msg.left(20),GOLD,14)

func _training_actions(data: Dictionary) -> void:
	var p: Dictionary = data.collection
	var a: Dictionary = data.training
	var id := int(p.active)
	for i in 4:
		_action(20+i*123,62,116,["返回收藏","血脉繁育","技能书","宠物天梯"][i],"pet_page",i,0,0)
	_action(620,62,104,"刷新","info",0,0,0)
	if not id: return
	var serial := int(p.serial)
	if pet_page == 1:
		var column := 0
		for i in 4:
			if i+1 == id: continue
			var blocked := int(p.eggs)<1 or int(p.lineage[id-1])>=3 or mini(int(p.levels[id-1]),int(p.levels[i]))<4 or _pet_away(i+1)
			_action(36+column*237,235,198,"远征中" if _pet_away(i+1) else "配对 · 1 枚蛋","pet_breed",id,i+1,serial,blocked)
			column += 1
	elif pet_page == 2:
		for i in 3:
			var x := 36+i*237
			var known := int(p.skills[id-1]) == i+1
			_action(x,234,112,"购入 %d" % a.price,"pet_buy",id,i+1,serial,int(data.gold)<int(a.price) or int(p.books[i])>=int(a.limit))
			_action(x+118,234,80,"已学" if known else ("替换" if int(p.skills[id-1]) else "学习"),"pet_learn",id,i+1,serial,known or not int(p.books[i]))
	else:
		var blocked := not int(a.left) or not int(a.rival.id)
		_action(39,232,280,"挑战镜像 · 剩余 %d 次" % a.left,"pet_duel",id,int(a.ticket),serial,blocked)
		PanelSkin.chip(buttons.back(),not blocked)

func _skill_name(data: Dictionary, skill: int) -> String:
	return str(data.training.names[skill-1]) if skill else "无技能"

func _paint_training(data: Dictionary) -> void:
	var p: Dictionary = data.collection
	var a: Dictionary = data.training
	var k := int(p.active)-1
	var names: Array = data.rules.names
	if k < 0:
		_text(215,221,"请先在收藏页选择一只宠物跟随",GOLD,20)
		return
	_text(26,137,"%s   Lv.%d   ·   血脉 %d/3   ·   %s" % [names[k],p.levels[k],p.lineage[k],_skill_name(data,int(p.skills[k]))],Growth.MINT,18)
	_text(486,137,"宠物蛋 ×%d     金币 %d" % [p.eggs,data.gold],GOLD)
	var note := ""
	if pet_page < 3:
		for col in 3:
			var x := 20+237*col
			var i := col+1 if pet_page == 1 and col >= k else col
			var ink: Color = COLORS[i]
			var box := Rect2(x,152,230,139)
			panel.draw_rect(box,Color(ink,0.08))
			panel.draw_rect(box,Color(ink,0.55),false,1)
			var title: String
			var detail: String
			if pet_page == 1:
				title = "%s   Lv.%d" % [names[i],p.levels[i]] if int(p.levels[i]) else "%s · 未收藏" % names[i]
				detail = "子代 · " + _skill_name(data,int(p.skills[k]) if int(p.skills[k]) else int(p.skills[i]))
				note = "双亲需 4 级 · 子代接替跟随宠，保留等级与技能，空槽继承副亲技能。每代双攻 +2。"
			else:
				title = "%s之书   ×%d" % [a.names[i],p.books[i]]
				detail = ["双攻 +6  /  对战伤害 +4","防御 +6  /  对战减伤 4","宠疗 +8%  /  次轮回复 18"][i]
				note = "每宠一个技能槽 · 学习消耗一本，替换会覆盖旧技能。跟随时生效。天梯获胜也可得书。"
			_text(x+20,186,title,ink,20)
			_text(x+20,218,detail,DIM,15)
	else:
		var r: Dictionary = a.rival
		_text(30,175,"积分 %d    ·    排名 %s" % [p.ladder.points,str(int(a.rank)) if int(a.rank) else "待刷新"],GOLD,19)
		var foe := "暂无对手 · 每 5 分钟更新"
		if int(r.id): foe = "对手 %s · %s Lv.%d · %s" % [str(r.name).left(7),names[int(r.id)-1],r.level,_skill_name(data,int(r.skill))]
		_text(30,209,foe,DIM,15)
		_text(396,174,"天梯前三                          积分",GOLD,17)
		var n := 0
		for row in (a.top if a.get("top") else []):
			_text(396,206+n*32,"%d    %s · %s" % [n+1,str(row.name).left(8),names[int(row.id)-1]],COLORS[int(row.id)-1])
			_text(638,206+n*32,str(int(row.points)),GOLD)
			n += 1
		note = "每日 5 次 · 五轮比余血，平局守方胜。胜 +24 分及随机技能书，败 −8 分。"
		_text(28,343,str(p.ladder.replay),Growth.MINT,15)
	_text(28,318,note,DIM,15)
	if state.get("msg",""):
		panel.draw_rect(Rect2(20,324,705,28),Color("211916"))
		_text(28,345,str(state.msg),GOLD)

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

func _challenge_block(a: Dictionary) -> String:
	if not int(a.left): return "今日已达上限"
	if not int(state.active): return "请先激活"
	if not int(a.rival.id): return "暂无对手"
	return ""

# spriteMirror.power before round variance, guard and counter (spritearena.go).
func _arena_power(row: Dictionary) -> int:
	return 12 + 2*int(row.level) + 4*int(row.stage) + 3*(int(row.quality)-1)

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
	elif not int(state.active):
		_text(387,151,"尚未派出精灵",GOLD,21)
		_text(387,191,"在陪伴页解锁并激活一只精灵",DIM)
	elif not int(rival.id):
		_text(387,151,"暂无其他玩家的精灵镜像",GOLD,20)
		_text(387,191,"下一轮天梯更新后，点击刷新再试",DIM)
	else:
		var ink: Color = COLORS[int(rival.id)-1]
		var center := Vector2(425,129)
		for r in [44,50]: panel.draw_arc(center,r,0,TAU,64,Color(ink,0.5),1.5,true)
		for i in 8:
			var v := Vector2.UP.rotated(i*TAU/8)
			panel.draw_colored_polygon(PackedVector2Array([center+v*38,center+v.rotated(0.65)*16,center+v*9]),ink if i%2==0 else ink.darkened(0.55))
		_text(494,95,"镜像   ·   "+str(rival.name).left(8),DIM)
		_text(494,130,"%s    Lv.%d" % [state.rows[int(rival.id)-1].name,int(rival.level)],ink,25)
		_text(494,161,"%s   /   %d 阶   /   %d 分" % [GRADES[int(rival.quality)-1],int(rival.stage),int(rival.points)],DIM)
		var me: Dictionary = state.rows[int(state.active)-1]
		var mine := _arena_power(me)
		var enemy := _arena_power(rival)
		var mint := Color("89e6c4")
		_text(380,197,"出战  %s  Lv.%d  /  %s  /  %d 阶" % [me.name,me.level,GRADES[int(me.quality)-1],me.stage],mint)
		_text(380,220,"基础战力   我方 %d   :   镜像 %d" % [mine,enemy],DIM)
		_text(640,220,"%+d" % (mine-enemy),mint if mine>=enemy else Color("ffa581"),18)
		panel.draw_rect(Rect2(380,227,322,4),Color("dd8263"))
		panel.draw_rect(Rect2(380,227,322.0*mine/(mine+enemy),4),mint)
	if not replay:
		_text(380,251,"五轮总伤害决胜，有波动，平局镜像胜" if int(a.left) else "次数已用完，北京时间零点重置",GOLD)
	_text(24,346,"胜  +%d 分 / %d 金币     负  -%d 分 / %d 金币" % [int(a.gain),int(a.gold),int(a.loss),int(a.consolation)],DIM,15)
	_text(486,346,str(state.get("msg","")),GOLD,15)

const GRADES := ["普通","稀有","史诗"]

func _release_overflow() -> bool:
	return state.has("essenceCap") and int(state.essence)+int(state["yield"])>int(state.essenceCap)

# Sprite.power halves the combined stage and quality bonus for pickup.
func _hatch_preview(row: Dictionary, grade: int) -> String:
	var i := int(row.id)-1
	var divisor := 2 if i==3 else 1
	var unit := " 格" if i==3 else "%"
	var current := int(row.bonus)
	var gain := (grade-1)/divisor - (int(row.quality)-1)/divisor
	if not row.level: return "收养后   %s +%d%s" % [TYPES[i],current+gain,unit]
	var text := "%s +%d%s" % [TYPES[i],current,unit]
	if grade<=int(row.quality): return text + "   ·   保持不变"
	return text + " → +%d%s" % [current+gain,unit]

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
		detail = _adoption_hint(state.rows[baby-1],int(state.grade))
		_text(356,201,_hatch_preview(state.rows[baby-1],int(state.grade)),ink,17)
		var total := int(state.essence)+int(state["yield"])
		var release := "仅放生幼体   ·   精华 %d → %d" % [state.essence,total]
		if _release_overflow(): release = "精华将超上限 %d，请先去商店兑换" % (total-int(state.essenceCap))
		_text(356,291,release,GOLD,15)
	elif state.incubating:
		title = "孵化中   %02d:%02d" % [remaining/60,remaining%60] if remaining else "孵化完成"
		detail = "等待可免费破壳，提前破壳消耗金币" if remaining else "点击免费破壳，查看种类与品质"
		panel.draw_arc(center,104,-PI/2,TAU*(1.0-float(remaining)/state.seconds)-PI/2,96,ink,4,true)
	if not shop and not baby:
		_text(356,201,"四种精灵   ·   普通 / 稀有 / 史诗",GOLD,16)
		var hint := "放生可得 4 / 8 / 12 精华   ·   可兑换祝福"
		if state.incubating and remaining and state.has("gold"):
			hint = "持有 %d 金币   ·   等待结束后免费" % state.gold
		_text(356,291,hint,DIM,15)
	_text(356,130,title,ink,26)
	_text(356,174,detail,DIM,17)

func _adoption_hint(row: Dictionary, grade: int) -> String:
	if not row.level: return "新种类   ·   收养后从 Lv.1 开始"
	var quality := int(row.quality)
	if quality >= grade: return "已有%s，无法提升品质，可放生换精华" % GRADES[quality-1]
	return "%s → %s   ·   保留 Lv.%d 和 %d 阶" % [GRADES[quality-1],GRADES[grade-1],row.level,row.stage]
