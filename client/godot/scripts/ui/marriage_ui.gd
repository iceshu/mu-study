extends Control

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")
const SAND := Color("d8c5a3")
const JADE := Color("8cdbbe")
const ROSE := Color("e99486")
var panel := Control.new()
var state: Dictionary
var picker := OptionButton.new()
var friend_points := {}
var primary: Button
var secondary: Button
signal trial_requested
var trial: Button
var claim: Button
var bond: Button
var invite: Button
var refresh: Button
var close: Button
var confirm := false
var received := 0
var now := 0
var spouse := ""
var proposal := ""

func _ready() -> void:
	z_index = 2
	get_viewport().size_changed.connect(_fit)
	var shade := ColorRect.new()
	shade.color = Color("0a0807ee")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(panel)
	panel.size = Vector2(744, 354)
	panel.draw.connect(_paint)
	_fit()
	close = _button("✕", 684, 8, 44, queue_free)
	MU.apply_close_button(close)
	primary = _button("同心传送", 264, 274, 204, _primary, true)
	secondary = _button("解除姻缘", 480, 274, 222, _secondary)
	trial = _button("夫妻副本", 46, 291, 162, func() -> void: trial_requested.emit(), true)
	claim = _button("领取礼金", 563, 201, 139, GameApp.marriage_action.bind("claim"), true)
	bond = _button("领取", 630, 102, 146, func() -> void: GameApp.marriage_action("bond", spouse), true)
	invite = _button("邀请组队", 328, 196, 210, func() -> void: GameApp.friend_action("invite", spouse))
	refresh = _button("刷新", 210, 294, 76, GameApp.marriage_action.bind("info"))
	panel.add_child(picker)
	picker.position = Vector2(264, 132)
	picker.size = Vector2(438, 46)
	picker.fit_to_longest_item = false
	picker.item_selected.connect(func(_index: int) -> void: _refresh())
	PanelSkin.chip(picker, false)
	picker.add_theme_font_override("font", MU.body_font())
	picker.add_theme_font_size_override("font_size", 17)
	GameApp.marriage_changed.connect(_update)
	GameApp.friends_changed.connect(_friends)
	_friends(GameApp.friend_state)
	_update(GameApp.marriage_state)
	GameApp.marriage_action("info")

func _fit() -> void:
	size = get_viewport_rect().size
	var k := minf(1.0, minf((size.x-8)/panel.size.x, (size.y-8)/panel.size.y))
	panel.scale = Vector2.ONE * k
	panel.position = ((size-panel.size*k)*0.5).round()

func _button(caption: String, x: int, y: int, width: int, callback: Callable, active := false) -> Button:
	var b := Button.new()
	panel.add_child(b)
	PanelSkin.chip(b, active)
	b.text = caption
	b.position = Vector2(x, y)
	b.size = Vector2(width, 46)
	b.add_theme_font_override("font", MU.body_font())
	b.add_theme_font_size_override("font_size", 17)
	b.pressed.connect(callback)
	return b

func _friends(data: Dictionary) -> void:
	var selected := str(picker.get_selected_metadata()) if picker.selected > 0 else ""
	friend_points.clear()
	picker.clear()
	picker.add_item("选择在线好友")
	for row in data.get("rows", []):
		if row.kind == "friend" and row.online:
			picker.add_item("%s    ·    亲密度 %d" % [row.name, row.points])
			friend_points[row.name] = row.points
			picker.set_item_metadata(picker.item_count-1, row.name)
			if row.name == selected: picker.select(picker.item_count-1)
	if picker.visible: _refresh()

func _proposal_gap() -> int:
	var points := int(friend_points.get(picker.get_selected_metadata(),0))
	return maxi(0, int(state.get("minIntimacy",0)) - points)

func _bond_step() -> int:
	return maxi(1, int(state.get("bondStep",10)))

func _bond_remainder() -> int:
	return int(state.get("bondProgress",0)) % _bond_step()

func _trial_preview() -> String:
	if not state.has_all(["trialSeconds", "trialGuards", "trialBoss"]):
		return "双方在线通关 · 失败不扣次数"
	return "%d 秒内击败 %d 名守卫和%s" % [state.trialSeconds,state.trialGuards,state.trialBoss]

func _update(data: Dictionary) -> void:
	state = data
	spouse = str(data.get("spouse", ""))
	proposal = str(data.get("proposal", ""))
	received = Time.get_ticks_msec()
	now = int(data.get("now", 0))
	confirm = false
	_refresh()

func _process(_delta: float) -> void:
	var t := int(state.get("now", 0)) + int((Time.get_ticks_msec()-received)/1000.0)
	if t != now:
		now = t
		_refresh()

func _remaining(key: String) -> String:
	var secs := int(state.get(key, 0)) - now
	if secs <= 0: return ""
	if secs >= 86400: return "%d 天" % ceili(secs/86400.0)
	if secs >= 3600: return "%d 小时" % ceili(secs/3600.0)
	return "%02d:%02d" % [int(secs/60.0), secs%60]

func _refresh() -> void:
	if _remaining("expires").is_empty(): proposal = ""
	picker.visible = not spouse and not proposal
	var paired := not spouse.is_empty() and not confirm
	panel.size = Vector2(806,378) if paired else Vector2(744,354)
	_fit()
	close.position.x = panel.size.x - 60
	primary.position = Vector2(28,294) if paired else Vector2(264,274)
	primary.size.x = 174 if paired else 204
	secondary.position = Vector2(626,312) if paired else Vector2(480,274)
	secondary.size.x = 150 if paired else 222
	bond.position = Vector2(610,101)
	bond.size.x = 166
	invite.position = Vector2(328,232)
	trial.position = Vector2(550,232)
	trial.size.x = 226
	claim.position = Vector2(328,314)
	claim.size.x = 230
	claim.text = "领取 %d 金币" % state.get("reward",0)
	trial.visible = paired
	bond.visible = paired
	invite.visible = paired
	refresh.visible = paired
	claim.visible = not spouse.is_empty() and not confirm and _remaining("claimAt").is_empty()
	primary.disabled = state.is_empty()
	secondary.disabled = false
	if confirm:
		primary.text = "取消"
		secondary.text = "确认解除"
	elif spouse:
		var cd := _remaining("jumpAt")
		primary.text = "同心传送" if not cd else "传送  ·  "+cd
		primary.disabled = not state.get("online", false) or not cd.is_empty() or not str(state.get("jumpBlock", "")).is_empty()
		invite.disabled = not state.get("sameMap",false)
		invite.text = "邀请伴侣组队" if not invite.disabled else "同图可邀请组队"
		var count := int(float(state.get("bondProgress",0)) / _bond_step())
		bond.disabled = count == 0
		bond.text = "领取 %d 金币" % (count*int(state.get("bondGold",5000))) if count else "还差 %d 点" % (_bond_step()-_bond_remainder())
		trial.disabled = int(state.get("trialPoints",50)) <= 0
		trial.text = "夫妻副本未开放" if trial.disabled else "夫妻副本 · 查看队伍"
		var wait := _remaining("divorceAt")
		secondary.text = "解除姻缘" if not wait else "解除  ·  "+wait
		secondary.disabled = not wait.is_empty()
	elif proposal:
		primary.text = "接受求婚"
		secondary.text = "婉拒"
	else:
		primary.text = "发起求婚"
		primary.disabled = picker.selected <= 0 or _proposal_gap() > 0 or not state.has("weddingGold") or not _remaining("remarryAt").is_empty()
		secondary.text = "返回好友录"
	panel.queue_redraw()

func _primary() -> void:
	if confirm:
		confirm = false
		_refresh()
	elif spouse: GameApp.marriage_action("teleport")
	elif proposal: GameApp.marriage_action("accept", proposal)
	elif picker.selected > 0: GameApp.marriage_action("propose", str(picker.get_selected_metadata()))
	else: GameApp.toast.emit("请选择在线好友")

func _secondary() -> void:
	if confirm: GameApp.marriage_action("divorce", spouse)
	elif spouse:
		confirm = true
		_refresh()
	elif proposal: GameApp.marriage_action("decline", proposal)
	else: queue_free()

func _text(s: String, x: int, y: int, px := 17, color := SAND, w := 440, centered := false) -> void:
	panel.draw_string(MU.title_font() if px >= 22 else MU.body_font(), Vector2(x,y), s, HORIZONTAL_ALIGNMENT_CENTER if centered else HORIZONTAL_ALIGNMENT_LEFT, w, px, color)

func _paint_bond() -> void:
	var line := Color("77562f")
	panel.draw_line(Vector2(26,60),Vector2(780,60),line)
	panel.draw_line(Vector2(306,76),Vector2(306,350),line)
	for y in [158,288]: panel.draw_line(Vector2(328,y),Vector2(776,y),line)
	for i in 2:
		var p := Vector2(144+26*i,98)
		var hue := MU.GOLD_HI if i == 0 else ROSE
		for r in [18,22]: panel.draw_arc(p,r,0,TAU,64,hue,2,true)
		panel.draw_polyline(PackedVector2Array([p+Vector2(-5,-25),p+Vector2(0,-31),p+Vector2(5,-25),p+Vector2(0,-19),p+Vector2(-5,-25)]),hue,2,true)
	_text(spouse,27,152,24,MU.GOLD_HI,260,true)
	_text("相伴 %d 天   ·   亲密度 %d" % [1+int((now-state.since)/86400.0),state.points],27,180,17,SAND,260,true)
	_text("同图组队经验 +%d%%" % state.bonus,27,206,16,JADE,260,true)
	panel.draw_line(Vector2(42,220),Vector2(272,220),line)
	var online := bool(state.get("online",false))
	var dest := str(state.get("destination",""))
	if dest.is_empty(): dest = str(state.get("map","地图未知"))
	var reason := str(state.get("jumpBlock","")) if online else "无法传送，请等待上线"
	_text("Lv.%d  ·  %s" % [state.level,dest] if online else "伴侣离线",27,248,18,JADE if online else ROSE,260,true)
	_text(reason if reason else "前往伴侣身边  ·  冷却 %d 秒" % state.get("jumpSeconds",600),27,277,16,ROSE if reason else SAND,260,true)
	var step := _bond_step()
	var rest := _bond_remainder()
	var points := int(state.get("bondProgress",0))
	_text("同心任务",328,89,21,MU.GOLD_HI,105)
	_text("婚后亲密度每 +%d，双方各领 %d 金币" % [step,state.get("bondGold",5000)],435,88,16,SAND,345)
	_text("待领 %d 档  ·  下一档 %d / %d" % [int(float(points)/step),rest,step],328,119,17,JADE,275)
	panel.draw_rect(Rect2(328,133,256,8),Color("382820"))
	panel.draw_rect(Rect2(328,133,256*float(rest)/step,8),JADE)
	_text("同图组队每 %d 秒 +%d" % [state.get("partySeconds",60),state.get("partyPoints",1)],328,185,17,JADE,215)
	if not trial.disabled:
		_text("每周通关 +%d  ·  周一重置" % state.get("trialPoints",50),550,185,17,MU.GOLD_HI,226)
		_text("伴侣双人同图组队  ·  "+_trial_preview(),328,216,16,SAND,448)
	_text("纪念日礼金  ·  每 %d 天" % state.get("days",365),328,310,16,MU.GOLD_HI,285)
	var wait := _remaining("claimAt")
	if wait:
		_text("%d 金币  ·  %s 后可领" % [state.reward,wait],328,341,16,JADE,285)

func _paint() -> void:
	var rect := Rect2(Vector2.ZERO, panel.size)
	PanelSkin.draw_window(panel, rect)
	MU.draw_gold_corners(panel, rect.grow(-5), 22)
	_text("姻 缘  ·  同 心 契", 0, 42, 25, MU.GOLD_HI, int(panel.size.x), true)
	if spouse and not confirm:
		_paint_bond()
		return
	panel.draw_line(Vector2(26,61),Vector2(718,61), Color("77562f"))
	panel.draw_line(Vector2(232,81),Vector2(232,320), Color("77562f"))
	for i in 2:
		var p := Vector2(107+42*i,154)
		var hue := MU.GOLD_HI if not i else ROSE
		for r in [32,37]: panel.draw_arc(p,r,0,TAU,80,hue,2,true)
		panel.draw_polyline(PackedVector2Array([p+Vector2(-8,-44),p+Vector2(0,-53),p+Vector2(8,-44),p+Vector2(0,-35),p+Vector2(-8,-44)]),hue,2,true)
	_text("永 结 同 心" if spouse else "良 缘 天 定", 20, 242, 23, MU.GOLD_HI, 212, true)
	_text("同图组队经验 +%d%%" % state.get("bonus",0),20,274,16,JADE,212,true)
	if confirm:
		_text("确定与 %s 解除姻缘？" % spouse,264,119,23,ROSE)
		_text("单方解除将扣除 %d 金币。" % state.divorceGold,264,169)
		_text("双方进入再婚冷却，伴侣特权立即失效。",264,211)
	elif proposal:
		_text(proposal+" 向你求婚",264,113,24,MU.GOLD_HI)
		_text("接受后由你支付 %d 金币。" % state.weddingGold,264,160)
		_text("请在 %s 内答复" % _remaining("expires"),264,212,17,ROSE)
	else:
		_text("双方达到 50 级  ·  好友亲密度 ≥ %d" % state.get("minIntimacy",0),264,108,18,MU.GOLD_HI)
		_text("婚礼费用  %d 金币，由接受方支付" % state.get("weddingGold",0),264,214)
		var wait := _remaining("remarryAt")
		var gap := _proposal_gap() if picker.selected > 0 else 0
		var hint := "亲密度还差 %d 点，同图组队可提升。" % gap if gap else "求婚有效期两分钟，结婚后全服公告。"
		_text("再婚冷却  "+wait if wait else hint,264,246,16,ROSE if wait or gap else SAND)
