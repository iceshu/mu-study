extends Control

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const Mu = preload("res://scripts/ui/mu_theme.gd")
const GOLD := Color("f4ca7e")
const CREAM := Color("fff0cd")
const MUTED := Color("bea888")
const JADE := Color("80dfc6")
const FLAGS := ["西门", "水晶", "东门"]
const WAR_FLAGS := ["西旗", "中旗", "东旗"]
const CORAL := Color("ffab88")
var title: Label
var heading: Label
var confirm_until := 0
var world: Node3D
var panel: Panel
var strip: Button
var battle_summary := ""
var compact_score := ""
var result: Label
var schedule: Label
var countdown: Label
var rules: Label
var reward_preview: Label
var lord: Label
var enter: Button
var season: Button
var ranks: VBoxContainer
var cards: Array[Label] = []
var meters: Array[ProgressBar] = []
var markers: Array[Label3D] = []
var elapsed := 0.0

func _box(bg: Color, edge: Color) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = bg
	b.border_color = edge
	b.set_border_width_all(1)
	b.set_corner_radius_all(5)
	return b

func _label(parent: Node, text: String, rect: Rect2, px: int, tint: Color, centered := false) -> Label:
	var l := Label.new()
	l.text = text
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.add_theme_font_override("font", Mu.body_font())
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", tint)
	l.position = rect.position
	l.size = rect.size
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if centered: l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l

func _button(parent: Node, text: String, rect: Rect2, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.position = rect.position
	b.size = rect.size
	b.add_theme_font_override("font", Mu.body_font())
	b.add_theme_font_size_override("font_size", 16)
	PanelSkin.chip(b, true)
	parent.add_child(b)
	b.pressed.connect(cb)
	return b

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	strip = _button(self, "", Rect2(0,0,360,52), show_panel)
	strip.add_theme_stylebox_override("normal", _box(Color("100e0bf2"), Color("977038")))
	strip.add_theme_font_size_override("font_size", 14)
	strip.add_theme_color_override("font_color", GOLD)
	strip.z_index = 4
	result = _label(self, "", Rect2(0,0,380,54), 22, GOLD, true)
	result.add_theme_stylebox_override("normal", _box(Color("1d120bf2"), GOLD))
	result.z_index = 26
	panel = Panel.new()
	panel.size = Vector2(704,354)
	panel.z_index = 25
	panel.add_theme_stylebox_override("panel", _box(Color("100f11fc"), Color("c9964d")))
	add_child(panel)
	panel.hide()
	title = _label(panel, "罗兰攻城战", Rect2(24,10,178,40), 26, GOLD)
	title.add_theme_font_override("font", Mu.title_font())
	schedule = _label(panel, "每日 20:00 – 20:30  北京时间", Rect2(191,14,242,32), 15, MUTED)
	countdown = _label(panel, "等待战报", Rect2(432,12,208,38), 17, JADE, true)
	_button(panel, "×", Rect2(646,8,44,44), panel.hide)
	for i in 3:
		var card := Panel.new()
		card.position = Vector2(24+222*i,63)
		card.size = Vector2(212,88)
		card.add_theme_stylebox_override("panel", _box(Color("241d17"), Color("74532d")))
		panel.add_child(card)
		cards.append(_label(card, "", Rect2(5,4,202,65), 17, CREAM, true))
		var meter := ProgressBar.new()
		meter.position = Vector2(12,74)
		meter.size = Vector2(188,5)
		meter.show_percentage = false
		meter.add_theme_stylebox_override("background", _box(Color("100f11"), Color("100f11")))
		meter.add_theme_stylebox_override("fill", _box(GOLD,GOLD))
		card.add_child(meter)
		meters.append(meter)
	heading = _label(panel, "战盟积分榜", Rect2(24,159,300,30), 17, GOLD)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(24,194)
	scroll.size = Vector2(318,142)
	panel.add_child(scroll)
	ranks = VBoxContainer.new()
	ranks.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(ranks)
	lord = _label(panel, "", Rect2(365,159,316,30), 17, GOLD)
	rules = _label(panel, "", Rect2(365,192,318,56), 15, MUTED)
	reward_preview = _label(panel, "", Rect2(365,248,318,36), 14, GOLD)
	reward_preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	enter = _button(panel, "进入战场", Rect2(365,290,315,44), _act)
	season = _button(panel, "赛季榜", Rect2(586,290,94,44), _open_season)
	season.hide()
	GameApp.open_war.connect(show_panel)
	GameApp.war_changed.connect(_refresh)
	var target := get_node_or_null("../TargetFrame")
	if target: target.visibility_changed.connect(_layout)
	resized.connect(_layout)
	_layout()
	_refresh()

func _layout() -> void:
	panel.scale = Vector2.ONE * minf(1.0, minf((size.x-12)/704, (size.y-12)/354))
	panel.position = ((size-panel.size*panel.scale)*0.5).round()
	# On narrow screens the PK / camera controls occupy the second row.
	var target := get_node_or_null("../TargetFrame") as Control
	var narrow := size.x < 1220
	var compact := narrow and target != null and target.visible
	strip.text = compact_score if compact else battle_summary
	strip.size = Vector2(82, 44) if compact else Vector2(346, 52)
	strip.position = Vector2(maxf(296, (size.x-strip.size.x)*0.5) if narrow else (size.x-strip.size.x)*0.5, 8 if narrow else 78)
	if compact: strip.position = Vector2(296, 72)
	result.position = Vector2((size.x-result.size.x)*0.5, size.y*0.31)

func _act() -> void:
	if GameApp.war_state.get("open", false):
		GameApp.send_war("enter")
	elif confirm_until > Time.get_ticks_msec():
		confirm_until = 0
		GameApp.send_war("bid")
	else:
		confirm_until = Time.get_ticks_msec() + 4000
	_refresh()

func _open_season() -> void:
	if has_node("SiegeBoard") or has_node("WarBoard"): return
	confirm_until = 0
	panel.hide()
	var board := preload("res://scripts/ui/countseason_ui.gd").new()
	board.kind = board.Kind.SIEGE
	board.z_index = 27
	board.tree_exited.connect(show_panel, CONNECT_DEFERRED)
	add_child(board)

func show_panel() -> void:
	if has_node("SiegeBoard") or has_node("WarBoard"): return
	confirm_until = 0
	panel.show()
	GameApp.send_war("query")
	_refresh()

func _process(dt: float) -> void:
	elapsed += dt
	if elapsed < 1.0: return
	elapsed = 0.0
	result.visible = Time.get_ticks_msec() < GameApp.war_result_until
	if panel.visible and not strip.visible: GameApp.send_war("query")
	if confirm_until and Time.get_ticks_msec() >= confirm_until:
		confirm_until = 0
		_refresh()
	elif panel.visible or strip.visible:
		_clock()

func _clock() -> void:
	var s := GameApp.war_state
	if s.is_empty(): return
	var left := maxi(0,int(s.end if s.open else s.start)-int(s.now)-int((Time.get_ticks_msec()-GameApp.war_received)/1000.0))
	var prefix := "距结束 " if s.open else ("封榜开战 " if int(s.get("slots", 0)) > 0 else "距开战 ")
	var days := "%d天 " % (left / 86400) if left >= 86400 else ""
	countdown.text = prefix + days + "%02d:%02d:%02d" % [left/3600%24,left/60%60,left%60]
	countdown.add_theme_color_override("font_color", Color("ffac7a") if left <= 60 else JADE)
	if left == 0:
		countdown.text = "结算中" if s.open or s.now >= s.end else "等待开战确认"
		enter.disabled = true
		enter.text = countdown.text
		confirm_until = 0

func _prep(index: int, task: String, detail: String, done: bool) -> void:
	var tint := JADE if done else GOLD
	cards[index].text = "0%d   %s\n%s" % [index + 1, task, detail]
	cards[index].add_theme_color_override("font_color", tint)
	meters[index].add_theme_stylebox_override("fill", _box(tint, tint))
	meters[index].max_value = 1
	meters[index].value = 1 if done else 0

func _short(text: String, n := 4) -> String:
	return text if text.length() <= n else text.left(n)+"…"

# Ordinary war has three independent circles, not gates or a locked crystal.
func _war_flags(s: Dictionary, names: Dictionary, summary: Array[String]) -> int:
	var held := 0
	for i in s.flags.size():
		var f: Dictionary = s.flags[i]
		var owner := int(f.owner)
		var challenger := int(f.challenger)
		var ours := owner > 0 and owner == GameApp.guild_id
		if ours: held += 1
		var tint := JADE if ours else (CORAL if owner else GOLD)
		var action := "驻守" if ours else ("夺取" if owner else "抢占")
		var holder := "我盟" if ours else _short(names.get(owner, "敌盟"), 3)
		var detail := action + " · " + holder
		var short_state := action if GameApp.guild_id > 0 else holder
		if challenger:
			var pushing := challenger == GameApp.guild_id
			tint = JADE if pushing else CORAL
			action = "坚守" if pushing else ("回防" if ours else "阻截")
			var team := "我盟" if pushing else _short(names.get(challenger, "敌盟"), 2)
			var percent := "%d%%" % (100 * int(f.progress) / int(s.capture))
			detail = "%s → %s %s" % [holder, team, percent]
			short_state = action + percent
		var name_tag := "%s  %d,%d" % [WAR_FLAGS[i], f.x, f.y]
		cards[i].text = name_tag + ("  " + action if challenger else "") + "\n" + detail
		cards[i].add_theme_color_override("font_color", tint)
		meters[i].add_theme_stylebox_override("fill", _box(tint, tint))
		meters[i].max_value = s.capture
		meters[i].value = f.progress if challenger else (s.capture if owner else 0)
		summary.append(WAR_FLAGS[i].left(1) + "·" + _short(short_state, 6))
		if strip.visible and world.is_inside_tree():
			_flag(i, Vector3(f.x,0,f.y), WAR_FLAGS[i] + " · " + holder + " · " + short_state, int(s.radius))
			markers[i].modulate = tint
	return held

func _war_preview(s: Dictionary, held: int) -> void:
	var joined := GameApp.guild_id > 0
	var alive := GameApp.hp > 0
	if not s.open and s.now < s.start:
		_prep(1, "生命状态", "已存活" if alive else "请先复活", alive)
		_prep(2, "普通地图集结", "%s 入场 · 无需竞标" % _hm(s.start), false)
		heading.text = "夺旗路线   ·   三旗可独立占领"
		for child in ranks.get_children(): child.free()
		for i in s.flags.size():
			var f: Dictionary = s.flags[i]
			_label(ranks, "%s     %d, %d      ·      +%d 分/秒" % [WAR_FLAGS[i], f.x, f.y, s.hold], Rect2(), 16, CREAM)
		_label(ranks, "现任城主   ·   " + (_short(s.lord.name, 10) if s.lord.name else "虚位以待"), Rect2(), 15, MUTED)
	elif s.open and joined and not strip.visible and not alive:
		enter.disabled = true
		enter.text = "请先复活"
	lord.text = "贡献预览   ·   每旗 +%d 分/秒" % s.hold
	if s.open and joined:
		lord.text = "我盟持旗 %d/3   ·   当前 +%d 分/秒" % [held, held * int(s.hold)]
	rules.text = "%d 格内独占 %d 秒，混战或空圈重置进度\n持一旗每分钟 +%d 分，击杀 +%d 分\n赛季只计击杀，胜盟平分 %d 金币" % [s.radius, s.capture, 60 * int(s.hold), s.kill, s.tax]
	if s.open and not strip.visible and not enter.disabled:
		enter.text = "普通地图 · 进入战场"

func _refresh() -> void:
	var s := GameApp.war_state
	strip.visible = GameApp.map_id == "loren" and s.get("inside", false)
	result.text = GameApp.war_result
	result.visible = Time.get_ticks_msec() < GameApp.war_result_until
	enter.disabled = not s.get("open",false) or strip.visible or GameApp.guild_id <= 0
	enter.text = "已在战场" if strip.visible else ("请先加入战盟" if GameApp.guild_id <= 0 else ("尚未开战" if enter.disabled else "进入战场"))
	if s.is_empty(): return
	var siege := int(s.get("slots",0)) > 0
	if s.open: confirm_until = 0
	title.text = "罗兰攻城战" if siege else "罗兰盟战"
	season.show()
	enter.size.x = 211
	var bidding: bool = siege and not s.open and s.now < s.start
	schedule.text = ("北京时间 · 周日" if siege else "北京时间 · 每日") + " %s – %s" % [_hm(s.start), _hm(s.end)]
	reward_preview.text = "奖励预览：胜盟平分 %s 金币 · 城主称号 · 金币 +%d%% · 经验 +%d%%" % [_gold(s.tax), s.gold, s.exp] if siege else "奖励预览：胜盟平分 %s 金币 · 战盟荣誉 +15" % _gold(s.tax)
	var winner := str(s.lord.name)
	lord.text = "现任城主   " + (winner if winner else "虚位以待")
	rules.text = "旗旁 %d 格内独占 %d 秒夺旗，阵亡中断\n每旗 +%d 分/秒   ·   击杀 +%d 分\n胜盟平分 %d 金币，获城主称号" % [s.radius,s.capture,s.hold,s.kill,s.tax]
	heading.text = "战盟积分榜"
	var qualified := not siege
	if siege:
		for bid in s.get("bids", []):
			if int(bid.id) == GameApp.guild_id: qualified = true
		var bonus := "税金 %d  ·  金币 +%d%%  经验 +%d%%" % [s.tax,s.gold,s.exp]
		if bidding:
			heading.text = "竞标榜   /   前 %d 盟入围" % s.slots
			rules.text = "盟主以战盟资金加价，落选不退\n同价按战盟编号升序，开战锁榜\n" + bonus
			enter.disabled = GameApp.guild_id <= 0 or GameApp.guild_leader_id != GameApp.my_account_id
			if enter.disabled and GameApp.guild_id > 0: enter.text = "仅盟主可竞标"
			if not enter.disabled:
				enter.text = ("确认扣除 %d 资金" % s.bid) if confirm_until > Time.get_ticks_msec() else (("已入围" if qualified else "未入围") + "   ·   竞标 +%d" % s.bid)
		else:
			rules.text = "独占 %d 秒夺门，持门方可占水晶\n门 / 晶 +%d / %d 每秒   击杀 +%d   %d 秒复活波\n" % [s.capture,s.hold,s.crystal,s.kill,s.wave] + bonus
			if s.open and not strip.visible and GameApp.guild_id > 0 and not qualified:
				enter.disabled = true
				enter.text = "未取得本周资格"
	var names := {0:"中立"}
	var mine := 0
	for child in ranks.get_children(): child.free()
	var index := 0
	for row in (s.bids if bidding else s.scores):
		index += 1
		names[int(row.id)] = row.name
		var own := int(row.id) == GameApp.guild_id
		var points := int(row.amount if bidding else row.score)
		if own: mine = points
		var line := _label(ranks, "%02d     %s" % [index,_short(row.name,10)], Rect2(), 16, JADE if own else CREAM)
		line.custom_minimum_size.y = 29
		_label(line, str(points), Rect2(220,0,80,28), 16, GOLD).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if index == 0: _label(ranks, "暂无参战战盟", Rect2(), 16, MUTED)
	var summary: Array[String] = []
	if not siege:
		var held := _war_flags(s, names, summary)
		if s.open and GameApp.guild_id > 0: heading.text = "战盟积分榜    ·    我盟 %d 分" % mine
		_war_preview(s, held)
	_clock()
	for i in (s.flags.size() if siege else 0):
		var f: Dictionary = s.flags[i]
		var owner := str(names.get(int(f.owner),"中立"))
		var state := owner
		if siege and i == 1 and not f.owner and not f.challenger: state = "持门解锁"
		if f.challenger:
			state = "%s → %s %d%%" % [_short(owner),_short(names.get(int(f.challenger),"")),100*f.progress/s.capture]
		cards[i].add_theme_color_override("font_color", CREAM)
		meters[i].add_theme_stylebox_override("fill", _box(GOLD,GOLD))
		cards[i].text = "%s   %d,%d\n%s" % [FLAGS[i],f.x,f.y,state]
		meters[i].max_value = s.capture
		meters[i].value = f.progress if f.challenger else (s.capture if f.owner else 0)
		summary.append(FLAGS[i].left(1)+"·"+(_short(owner,3) if not f.challenger else "%d%%" % (100*f.progress/s.capture)))
		if strip.visible and world.is_inside_tree(): _flag(i, Vector3(f.x,0,f.y), FLAGS[i]+" · "+state, int(s.radius))
	if not s.open and s.now < s.start:
		heading.text = "报名清单 · 攻城资格" if siege else "参战清单"
		var joined := GameApp.guild_id > 0
		var leader := joined and GameApp.guild_leader_id == GameApp.my_account_id
		_prep(0, "战盟身份", ("已加入 · 盟主" if leader else "已加入 · 成员") if joined else "请先加入战盟", joined)
		if siege:
			_prep(1, "参战资格", "暂入围 · %d 资金" % mine if qualified else ("请竞标加价" if leader else "等待盟主竞标"), qualified)
			_prep(2, "战场集结", ("%s 开放入场" % _hm(s.start)) if qualified and joined else "取得资格后入场", false)
	if GameApp.map_id == "lorencia" and winner: _flag(0, Vector3(50,0,51), "罗兰城主 · "+winner, 0)
	var timer: String = "%d 秒复活" % s.revive if s.revive > 0 else countdown.text
	battle_summary = ("攻城战" if siege else "盟战") + "    %s    我盟 %d 分\n%s" % [timer,mine,"    ".join(summary)]
	compact_score = "战报\n%d 分" % mine
	_layout()

func _gold(value: int) -> String:
	return "%d万" % (value / 10000) if value >= 10000 and value % 10000 == 0 else "%d" % value

func _hm(epoch: int) -> String:
	return Time.get_time_string_from_unix_time(epoch+28800).left(5)

func _flag(i: int, pos: Vector3, text: String, radius: int) -> void:
	if i >= markers.size():
		pos.y = world.height_at(pos.x, pos.z)
		var flag := Label3D.new()
		flag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		flag.font = Mu.title_font()
		flag.font_size = 42
		flag.outline_size = 10
		flag.modulate = GOLD
		flag.pixel_size = 0.009
		flag.position = pos + Vector3.UP*3.7
		world.add_child.call_deferred(flag)
		markers.append(flag)
		if i == 1 and int(GameApp.war_state.get("slots", 0)) > 0:
			for side in [-1,1]:
				var gem := CylinderMesh.new()
				gem.radial_segments = 6
				gem.top_radius = 0.0 if side == 1 else 0.75
				gem.bottom_radius = 0.75 if side == 1 else 0.0
				gem.height = 1.35
				_mesh(gem,pos+Vector3.UP*(1.8+side*0.675),JADE)
		else:
			_banner(pos)
		if radius > 0:
			var ring := TorusMesh.new()
			ring.inner_radius = radius-0.06
			ring.outer_radius = radius+0.06
			_mesh(ring,pos+Vector3.UP*0.08,GOLD)
	markers[i].text = text

func _banner(pos: Vector3) -> void:
	var pole := BoxMesh.new()
	pole.size = Vector3(0.075,3.2,0.075)
	_mesh(pole,pos+Vector3.UP*1.6,GOLD)
	var cloth := BoxMesh.new()
	cloth.size = Vector3(1.45,0.9,0.06)
	_mesh(cloth,pos+Vector3(0.72,2.68,0),Color("a93327"))

func _mesh(mesh: Mesh, pos: Vector3, color: Color) -> void:
	var item := MeshInstance3D.new()
	item.mesh = mesh
	item.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color*0.45
	item.material_override = mat
	world.add_child.call_deferred(item)
