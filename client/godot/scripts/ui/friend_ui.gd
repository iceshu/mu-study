extends Control

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")
const JADE := Color("8cdbbe")
const SAND := Color("c7b490")
var panel := Control.new()
var target := LineEdit.new()
var message := LineEdit.new()
var summary: Label
var help_hint: Label
var scroll := ScrollContainer.new()
var list := VBoxContainer.new()
var tabs: Array[Button] = []
var add: Button
var block: Button
var back: Button
var marriage: Button
var wall: Button
var send: Button
var tab := "friend"
var peer := ""
var state: Dictionary = {}
var pending := ""
var maps: Dictionary = {}

func _ready() -> void:
	# The HUD can be a zero-size drawing root; size against its viewport.
	get_viewport().size_changed.connect(_fit)
	z_index = 22
	var shade := ColorRect.new()
	shade.color = MU.PANEL_SHADE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(panel)
	panel.size = Vector2(788, 366)
	panel.draw.connect(_paint)
	_fit()
	maps = StaticGameData.table("res://assets/map_data.json").get("maps", {})
	var close := _button(panel,"✕",726,7,44,queue_free)
	MU.apply_close_button(close)
	for i in 3:
		tabs.append(_button(panel,"",147+i*119,10,115,_switch.bind(["friend","request","block"][i])))
	marriage = _button(panel,"姻缘",504,10,83,_marriage,true)
	wall = _button(panel,"世界留言墙",591,10,129,_wall,true)
	back = _button(panel,"‹  好友",22,10,112,_switch.bind("friend"))
	summary = _label(panel,"",30,62,290,JADE)
	help_hint = _label(panel,"家园 → 点「帮浇」赚友情点 · 离线也可拜访",322,62,438,SAND)
	help_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	panel.add_child(scroll)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(list)
	scroll.get_v_scroll_bar().changed.connect(_bottom, CONNECT_DEFERRED)
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation",4)
	_field(target, 470, "输入角色名 · 可离线申请")
	target.max_length = 32
	_field(message, 600, "输入私聊消息…")
	message.text_submitted.connect(func(_s): _send())
	add = _button(panel,"添加好友",502,301,134,_act.bind("request"),true)
	block = _button(panel,"屏蔽 / 举报",644,301,122,_act.bind("block"))
	send = _button(panel,"发送",632,301,134,_send,true)
	GameApp.friends_changed.connect(_update)
	_update(GameApp.friend_state)
	GameApp.friend_action("info")

func _farm(who: String) -> void:
	if not panel.visible: return
	var farm := preload("res://scripts/ui/farm_ui.gd").new()
	farm.initial_peer = who
	panel.hide()
	farm.tree_exiting.connect(panel.show)
	add_child(farm)

func _wall() -> void:
	var ui := preload("res://scripts/ui/wall_ui.gd").new()
	panel.hide()
	ui.tree_exiting.connect(panel.show)
	add_child(ui)

func _marriage() -> void:
	if not has_node("MarriageUI"):
		var ui := preload("res://scripts/ui/marriage_ui.gd").new()
		ui.name = "MarriageUI"
		ui.trial_requested.connect(func() -> void:
			GameApp.dungeon_action("info", false, true)
			queue_free()
		)
		add_child(ui)

func _fit() -> void:
	size = get_viewport_rect().size
	var k := minf(1.0, minf((size.x-8)/panel.size.x, (size.y-8)/panel.size.y))
	panel.scale = Vector2.ONE * k
	panel.position = ((size-panel.size*k)*0.5).round()

func _paint() -> void:
	var rect := Rect2(Vector2.ZERO,panel.size)
	PanelSkin.draw_window(panel,rect)
	MU.draw_gold_corners(panel,rect.grow(-4),20)
	if peer.is_empty():
		panel.draw_string(MU.title_font(),Vector2(32,41),"好 友 录",0,-1,26,MU.GOLD_HI)
	else:
		panel.draw_string(MU.title_font(),Vector2(158,41),"私聊  ·  "+peer,0,370,23,MU.GOLD_HI)
		panel.draw_string(MU.body_font(),Vector2(574,38),"最近 50 条消息",0,-1,16,SAND)
	for y in [60,293]: panel.draw_line(Vector2(23,y),Vector2(765,y),Color("71512c"))

func _field(field: LineEdit,w: int,hint: String) -> void:
	panel.add_child(field)
	field.position = Vector2(22,301)
	field.size = Vector2(w,44)
	field.placeholder_text = hint
	field.add_theme_font_override("font",MU.body_font())
	field.add_theme_font_size_override("font_size",17)
	field.add_theme_stylebox_override("normal",PanelSkin.face(false))

func _button(parent: Control,caption: String,x: int,y: int,w: int,fn: Callable,active := false) -> Button:
	var b := Button.new()
	parent.add_child(b)
	PanelSkin.chip(b,active)
	b.text = caption
	b.position = Vector2(x,y)
	b.size = Vector2(w,44)
	b.add_theme_font_override("font",MU.body_font())
	b.add_theme_font_size_override("font_size",17)
	b.pressed.connect(fn)
	return b

func _label(parent: Control,s: String,x: int,y: int,w: int,color: Color,px := 16) -> Label:
	var l := Label.new()
	parent.add_child(l)
	l.clip_text = true
	l.text = s
	l.add_theme_font_override("font",MU.body_font())
	l.add_theme_font_size_override("font_size",px)
	l.add_theme_color_override("font_color",color)
	l.position = Vector2(x,y)
	l.size = Vector2(w,24)
	return l

func _act(action: String,who := "") -> void:
	var player := target.text.strip_edges() if who.is_empty() else who
	if action != "block":
		GameApp.friend_action(action, player)
		return
	if player.is_empty() or player == GameApp.my_name:
		GameApp.toast.emit("请输入其他玩家的角色名")
		return
	if panel.has_node("Safety"): return
	target.release_focus()
	var shade := ColorRect.new()
	shade.name = "Safety"
	shade.color = Color("060810e8")
	panel.add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var card := Panel.new()
	shade.add_child(card)
	card.position = Vector2(106, 59)
	card.size = Vector2(576, 248)
	card.add_theme_stylebox_override("panel", PanelSkin.strip())
	_label(card, "屏蔽 / 举报  ·  " + player, 26, 18, 524, MU.GOLD_HI, 20)
	_label(card, "屏蔽将解除好友关系、清空亲密度，并阻止私聊和邀请。", 26, 58, 524, MU.TEXT_MAIN)
	_label(card, "可在黑名单解除屏蔽，但不会恢复好友关系或亲密度。", 26, 85, 524, SAND)
	_label(card, "举报请将角色名、时间和聊天截图交给管理员。", 26, 124, 524, MU.TEXT_MAIN)
	var status := _label(card, "复制资料不会自动提交举报，也不会屏蔽对方。", 26, 150, 524, SAND)
	_button(card, "取消", 26, 188, 112, shade.queue_free)
	_button(card, "复制举报资料", 152, 188, 194, func():
		var info := "被举报角色：%s\n记录时间（本地）：%s" % [player, Time.get_datetime_string_from_system(false, true)]
		DisplayServer.clipboard_set(info)
		status.text = "已复制，请附截图交给管理员（未提交）" if DisplayServer.clipboard_get() == info else "复制失败，请手动记录角色名和时间。")
	var confirm := _button(card, "确认屏蔽", 360, 188, 190, func():
		GameApp.friend_action("block", player)
		shade.queue_free())
	PanelSkin.chip(confirm, true, true)

func _send() -> void:
	if peer.is_empty() or message.text.strip_edges().is_empty(): return
	pending = message.text
	GameApp.friend_action("send",peer,pending)

func _switch(kind: String) -> void:
	tab = kind
	peer = ""
	pending = ""
	message.clear()
	scroll.scroll_vertical = 0
	_update(state)

func _chat(who: String) -> void:
	peer = who
	_clear()
	_update(state)
	GameApp.friend_action("history",peer)
	message.grab_focus()

func _clear() -> void:
	for item in list.get_children():
		list.remove_child(item)
		item.queue_free()

func _update(data: Dictionary) -> void:
	state = GameApp.friend_state
	var counts := {"friend":0,"request":0,"block":0}
	var online := 0
	var nearby := 0
	var current: Dictionary = {}
	for r in state.get("rows",[]):
		counts[r.kind] += 1
		if r.kind != "friend": continue
		if r.name == peer: current = r
		if r.get("online",false):
			online += 1
			if _same_map(r): nearby += 1
	if current.is_empty(): peer = ""
	var chat := not peer.is_empty()
	var roster := not chat and tab == "friend"
	summary.visible = roster
	help_hint.visible = roster
	summary.text = "在线 %d    同图 %d    离线 %d" % [online,nearby,counts.friend-online]
	scroll.position = Vector2(22,90 if roster else 66)
	scroll.size = Vector2(744,288-scroll.position.y)
	for b in [back,message,send]: b.visible = chat
	for b in [target,add,block,marriage,wall]: b.visible = not chat
	for i in 3:
		tabs[i].visible = not chat
		tabs[i].text = ["好友  %d/50" % counts.friend,"申请  %d" % counts.request,"黑名单  %d" % counts.block][i]
		PanelSkin.chip(tabs[i],tab == ["friend","request","block"][i])
	panel.queue_redraw()
	if chat:
		message.max_length = int(state.get("limit",120))
		if data.get("peer","") == peer:
			_history(data.history)
			if pending != "" and not data.history.is_empty() and data.history.back().mine and data.history.back().text == pending:
				if message.text == pending: message.clear()
				pending = ""
		elif int(current.get("unread",0)) > 0 and data != state:
			GameApp.friend_action("history",peer)
		return
	_clear()
	var visible_rows: Array = []
	for r in state.get("rows",[]):
		if r.kind == tab: visible_rows.append(r)
	# Keep the useful ordering even when an older server or an offline fixture
	# sends rows in database order: online friends first, then name.
	if tab == "friend":
		visible_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if a.has("summon") != b.has("summon"): return a.has("summon")
			if bool(a.get("online", false)) != bool(b.get("online", false)):
				return bool(a.get("online", false))
			return str(a.get("name", "")) < str(b.get("name", "")))
	for r in visible_rows: _row(r)
	if counts[tab] == 0:
		var empty := _label(list,{"friend":"输入角色名，邀请战友同行","request":"暂无好友申请","block":"暂无屏蔽角色"}[tab],0,0,720,SAND,18)
		empty.custom_minimum_size.y = 180
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

func _same_map(r: Dictionary) -> bool:
	return not GameApp.map_id.is_empty() and r.get("map","") == GameApp.map_id

func _row(r: Dictionary) -> void:
	var box := Panel.new()
	list.add_child(box)
	box.custom_minimum_size.y = 52
	box.add_theme_stylebox_override("panel",PanelSkin.face(false))
	var title := _label(box,r.name,14,13,152,MU.GOLD_HI,18)
	title.tooltip_text = r.name
	if tab == "friend":
		box.custom_minimum_size.y = 62
		title.position.y = 6
		var last := int(r.get("last",0))
		var elapsed := maxi(0,int(Time.get_unix_time_from_system())-last)
		var ago := "%d 分钟前" % maxi(1,elapsed/60) if elapsed < 3600 else ("%d 小时前" % (elapsed/3600) if elapsed < 86400 else "%d 天前" % (elapsed/86400))
		var zone_id := str(r.get("map",""))
		var zone := str(maps.get(zone_id,{}).get("name",zone_id))
		var online := bool(r.get("online",false))
		var same := online and _same_map(r)
		var presence := "在线 · 同图" if same else ("在线" if online else "离线")
		_label(box,presence,137,6,96,JADE if online else SAND)
		_label(box,"亲密 %d" % int(r.get("points",0)),14,32,152,SAND,15)
		if same: _button(box,"邀组队",304,9,84,_act.bind("invite",r.name),true)
		elif online: _label(box,"同图可邀",306,19,82,SAND,15)
		_label(box,zone if online else (ago if last else "—"),137,32,96,SAND,15)
		title.size.x = 118
		var token := str(r.get("summon", ""))
		if online and token != "":
			box.custom_minimum_size.y = 114
			_label(box,"召唤邀请  ·  前往对方身边？",14,71,296,JADE)
			_button(box,"前往",310,62,100,GameApp.friend_action.bind("travel",r.name,token),true)
			_button(box,"婉拒",418,62,100,GameApp.friend_action.bind("refuse",r.name,token))
		elif online:
			_button(box,"召唤",234,9,66,_act.bind("summon",r.name)).tooltip_text = "邀请好友传送到身边 · 30 秒有效 · 冷却 60 秒"
		var n := int(r.get("unread",0))
		_button(box,"私聊 %s" % (str(n) if n < 100 else "99+") if n else "私聊",394,9,96,_chat.bind(r.name),n>0)
		_button(box,"家园",496,9,68,_farm.bind(r.name))
		_button(box,"移除",570,9,68,_act.bind("remove",r.name))
	elif tab == "request":
		_label(box,"希望与你成为好友",174,14,268,SAND)
		_button(box,"接受",451,4,108,_act.bind("accept",r.name),true)
		_button(box,"婉拒",566,4,74,_act.bind("decline",r.name))
	else:
		_label(box,"已屏蔽私聊和邀请",174,14,300,SAND)
		_button(box,"解除屏蔽",587,4,134,_act.bind("unblock",r.name))
		return
	_button(box,"屏蔽…",644,9 if tab == "friend" else 4,80,_act.bind("block",r.name))

func _bottom() -> void:
	if not peer.is_empty(): scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)

func _history(lines: Array) -> void:
	_clear()
	for m in lines:
		var row := HBoxContainer.new()
		list.add_child(row)
		row.alignment = BoxContainer.ALIGNMENT_END if m.mine else BoxContainer.ALIGNMENT_BEGIN
		var bubble := PanelContainer.new()
		row.add_child(bubble)
		var style := PanelSkin.face(m.mine)
		style.set_content_margin_all(9)
		bubble.add_theme_stylebox_override("panel",style)
		var s := str(m.text)
		var body := _label(bubble,s,0,0,520,MU.TEXT_MAIN,17)
		body.clip_text = false
		body.custom_minimum_size = Vector2(minf(520,MU.body_font().get_string_size(s,0,-1,17).x+6),24)
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var stamp := Time.get_time_string_from_unix_time(int(m.sent)+int(Time.get_time_zone_from_system().bias)*60).left(5)
		var clock := _label(row,stamp,0,0,54,SAND,14)
		clock.custom_minimum_size.x = 54
		clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if m.mine: row.move_child(clock,0)
	scroll.set_deferred("scroll_vertical",100000)
