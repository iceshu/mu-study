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
var sources: Array[Label] = []
var gaps: Array[Label] = []
var bar := ProgressBar.new()
var state: Dictionary
var selected := 0
var busy := false
var pending: Dictionary
var batch := 1
var minus: Button
var plus: Button
var maximum: Button
var count_label: Label
var tracker: Label
var completed := 0
var successes := 0
var critical := 0
var stop_requested := false
const LIMIT := 10
var season_tab: Button
var season_open := false
var month: Label
var personal: Label
var places: Array[Label] = []
var totals: Array[Label] = []
var prizes: Array[Label] = []
var details: Array[Node] = []
var standings: Array[Node] = []
var job_tab: Button
var jobs_open := false
var board: Array[Node] = []
var objectives: Array[Label] = []
var rewards: Array[Label] = []
var claims: Array[Button] = []
var feedback: Label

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
	info = _label(146,14,192)
	tracker = _label(338,14,148,15,MINT)
	job_tab = _button(490,6,120,"每日委托",_toggle_jobs)
	job_tab.hide()
	season_tab = _button(618,6,107,"赛季榜",_toggle_season)
	season_tab.hide()
	info.text = "连接中…"
	_button(738,6,44,"×",queue_free)
	_label(24,60,260,16,GOLD).text = "配方书                         库存可做"
	for i in 5:
		var b := _button(21,93+i*51,263,"",_select.bind(i))
		b.hide()
		rows.append(b)
	var first := panel.get_child_count()
	title = _label(326,69,130,21,GOLD)
	desc = _label(455,70,314,15)
	_label(339,109,210,15,GOLD).text = "材料                  获取途径"
	_label(552,109,210,15,GOLD).text = "持有 / 总需             缺口"
	for i in 3:
		costs.append(_label(339,141+31*i,105))
		sources.append(_label(447,141+31*i,95,15))
		quantities.append(_label(552,141+31*i,128))
		gaps.append(_label(687,141+31*i,74,15))
	odds = _label(326,235,438,15,GOLD)
	bar.position = Vector2(326,288)
	bar.size = Vector2(435,8)
	bar.show_percentage = false
	bar.add_theme_stylebox_override("background",PanelSkin.face(false))
	var fill := StyleBoxFlat.new()
	fill.bg_color = GOLD
	fill.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("fill",fill)
	panel.add_child(bar)
	note = _label(326,260,435,14,MINT)
	minus = _button(326,301,46,"−",_change.bind(-1))
	count_label = _label(374,309,64,18,GOLD)
	count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	plus = _button(440,301,46,"+",_change.bind(1))
	maximum = _button(496,301,105,"最大",_max_batch)
	make = _button(612,301,149,"开始打造",_make)
	for b in [minus,plus,maximum,make]: b.disabled = true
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
	first = panel.get_child_count()
	_label(326,66,435,20,GOLD).text = "工匠行会   ·   每日委托"
	_label(326,97,435,14).text = "北京时间 0 点重置   ·   暴击只计一次，奖励直接入库"
	for i in 3:
		var y := 132+i*58
		objectives.append(_label(337,y,298,17,GOLD))
		rewards.append(_label(337,y+24,298,15,MINT))
		claims.append(_button(647,y+3,108,"领取",_claim.bind(i)))
	feedback = _label(326,309,438,15,MINT)
	board = panel.get_children().slice(first)
	_show_season(false)
	GameApp.craft_changed.connect(_reply)
	GameApp.craft_action("info")

func _toggle_jobs() -> void:
	if busy: return
	jobs_open = not jobs_open
	_show_season(false)
	if jobs_open: GameApp.craft_action("info")

func _claim(i: int) -> void:
	if busy or claims[i].disabled: return
	claims[i].disabled = true
	GameApp.craft_action("claim",int(state.jobs[i].id))

func _jobs(data: Dictionary) -> void:
	job_tab.visible = data.get("jobs",[]).size()==3
	if not job_tab.visible: return
	var ready := 0
	for i in 3:
		var j: Dictionary = data.jobs[i]
		objectives[i].text = "%s     %d / %d" % [j.name,j.progress,j.goal]
		rewards[i].text = "奖励   ·   " + j.reward
		claims[i].disabled = j.claimed or j.progress < j.goal
		claims[i].text = "已领取" if j.claimed else ("进行中" if claims[i].disabled else "领取")
		if not claims[i].disabled: ready += 1
	job_tab.text = "返回打造" if jobs_open else ("委托可领 ×%d" % ready if ready else "每日委托")
	feedback.text = data.msg if not data.msg.is_empty() else "日常 → 挖矿可采集药草和矿石，点击配方返回打造"

func _toggle_season() -> void:
	if not busy:
		_show_season(not season_open)
		if season_open: GameApp.craft_action("info")

func _show_season(open: bool) -> void:
	if open: jobs_open = false
	season_open = open
	_jobs(state)
	for child in board: child.visible = jobs_open
	panel.queue_redraw()
	season_tab.text = "返回打造" if open else "赛季榜"
	for child in details: child.visible = not open and not jobs_open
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
	if jobs_open:
		for i in 3:
			panel.draw_rect(Rect2(326,131+i*58,435,53),Color("302718" if i%2==0 else "241f18"))
		return
	for i in 3:
		panel.draw_rect(Rect2(326,141+i*31,435,29),Color("302718" if i%2==0 else "241f18"))

func _fit() -> void:
	var k := minf(1.36,minf((size.x-16)/DESIGN.x,(size.y-16)/DESIGN.y))
	panel.scale = Vector2.ONE*k
	panel.position = (size-DESIGN*k)*0.5

func _capacity(recipe: Dictionary) -> int:
	var n := 2147483647
	for m in recipe.costs:
		n = mini(n,floori(float(m.have)/m.need))
	return n

func _limit(recipe: Dictionary) -> int:
	return 1 if recipe.item==0 else LIMIT

func _change(delta: int) -> void:
	if busy or state.is_empty(): return
	batch = clampi(batch+delta,1,_limit(state.recipes[selected]))
	_select(selected,true)

func _max_batch() -> void:
	_change(_capacity(state.recipes[selected])-batch)

func _select(i: int, from_reply := false) -> void:
	if busy: return
	if not from_reply and (season_open or jobs_open):
		jobs_open = false
		_show_season(false)
	if not from_reply: batch = 1
	selected = i
	bar.value = 0
	note.text = "失败仍消耗材料 · 每次打造 +1 经验"
	note.add_theme_color_override("font_color",SOFT)
	for j in state.recipes.size():
		PanelSkin.chip(rows[j],i==j)
	var v: Dictionary = state.recipes[i]
	title.text = v.name
	desc.text = v.desc
	var cap := _limit(v)
	batch = mini(batch,cap)
	count_label.text = "%d 次" % batch
	minus.disabled = batch<=1
	plus.disabled = batch>=cap
	var available := mini(cap,_capacity(v))
	maximum.text = "最大 ×%d" % available
	maximum.disabled = available==0 or available==batch
	odds.text = "单次成功率  %d%%      成功后暴击率  %d%%      上限 %d 次" % [v.success,v.crit,cap]
	var enough := true
	for j in costs.size():
		costs[j].text = ""
		quantities[j].text = ""
		sources[j].text = ""
		gaps[j].text = ""
		if j>=v.costs.size(): continue
		var m: Dictionary = v.costs[j]
		costs[j].text = m.name
		sources[j].text = m.get("source","—")
		var total := int(m.need)*batch
		var gap := maxi(0,total-int(m.have))
		if gap>0: enough = false
		quantities[j].text = "%d / %d" % [m.have,total]
		gaps[j].text = "缺 %d" % gap if gap else "齐全"
		gaps[j].add_theme_color_override("font_color",RED if gap else MINT)
	make.disabled = state.level<v.level or not enough
	make.text = "Lv.%d 解锁" % v.level if state.level<v.level else ("开始打造" if enough else "材料不足")

func _make() -> void:
	if busy:
		stop_requested = true
		make.disabled = true
		make.text = "本次后停止"
		return
	if make.disabled: return
	completed = 0
	successes = 0
	critical = 0
	stop_requested = false
	var target := batch
	var id := int(state.recipes[selected].id)
	while completed<target:
		busy = true
		for b in [season_tab,job_tab,minus,plus,maximum]: b.disabled = true
		make.disabled = completed+1==target
		make.text = "打造中…" if make.disabled else "停止连造"
		note.text = "炉火升温中…    %d / %d" % [completed+1,target]
		bar.value = 100.0*completed/target
		GameApp.craft_action("make",id)
		var tween := create_tween()
		tween.tween_property(bar,"value",100.0*(completed+1)/target,0.85)
		await tween.finished
		var deadline := Time.get_ticks_msec()+10000
		while pending.is_empty() and Time.get_ticks_msec()<deadline:
			note.text = "等待服务器确认…"
			await get_tree().process_frame
		busy = false
		if pending.is_empty():
			make.disabled = true
			make.text = "确认超时"
			note.text = "已停止，请重新打开工坊核对库存"
			return
		var result := pending
		pending = {}
		var consumed: bool = result.quality in ["fail","normal","critical","masterwork"]
		if consumed:
			completed += 1
			if result.quality!="fail": successes += 1
			if result.quality in ["critical","masterwork"]: critical += 1
		batch = maxi(1,target-completed)
		_reply(result)
		bar.value = 100.0*completed/target
		if not consumed or stop_requested or make.disabled or state.recipes[selected].id!=id: break
	if target>1:
		note.text = "已造 %d/%d · 成功 %d · 暴击 %d   |   %s" % [completed,target,successes,critical,note.text]

func _reply(data: Dictionary) -> void:
	if busy:
		# A late season/info reply must not advance the batch.
		if not data.quality.is_empty() or not data.msg.is_empty(): pending = data
		return
	state = data
	season_tab.disabled = false
	job_tab.disabled = false
	_jobs(data)
	_season(data)
	info.text = "锻造  Lv.%d     %s" % [data.level,"满级" if data.level>=10 else "经验  %d / %d" % [data.progress,data.goal]]
	var ready_count := 0
	for i in rows.size():
		var b := rows[i]
		b.visible = i<data.recipes.size()
		if not b.visible: continue
		var v: Dictionary = data.recipes[i]
		var capacity := _capacity(v)
		if capacity>0 and v.level<=data.level: ready_count += 1
		var status := "可做 %d" % capacity if capacity else "缺料"
		b.text = "%s   Lv.%d   %s" % [v.name,v.level,"未解锁" if v.level>data.level else status]
		b.modulate = Color("a89e91") if v.level>data.level else Color.WHITE
		var path := "res://assets/ui/icons/item_%d.png" % int(v.item)
		b.icon = load(path) if ResourceLoader.exists(path) else null
		b.add_theme_constant_override("icon_max_width",34)
	tracker.text = "可打造   %d / %d   配方" % [ready_count,data.recipes.size()]
	_select(mini(selected,data.recipes.size()-1),true)
	if not data.msg.is_empty():
		note.text = data.msg
		note.add_theme_color_override("font_color",GOLD if data.quality=="critical" else (MINT if data.quality=="normal" else RED))
