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
var siege_entry: Label
var catapult: Button
var ballista: Button
var orders: Label
var tax_buttons: Array[Button] = []
var merc: Button
var repair: Button
var personal: Label
var roster_id := 0
var member_count := 0
var member_order := 0
var request_roster := false
var priority_hint := ""
var flag_preview: Label
var lord: Label
var enter: Button
var season: Button
var ranks: VBoxContainer
var cards: Array[Label] = []
var meters: Array[ProgressBar] = []
var markers: Array[Label3D] = []
var outpost_marker: Label3D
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
	siege_entry = _label(panel, "", Rect2(24,310,318,54), 15, JADE)
	siege_entry.hide()
	catapult = _button(panel, "造投石车", Rect2(365,320,152,44), GameApp.send_war.bind("catapult"))
	ballista = _button(panel, "造弩炮", Rect2(528,320,152,44), GameApp.send_war.bind("ballista"))
	orders = _label(panel, "", Rect2(24,371,337,48), 15, JADE)
	for rate in [0,5,10]:
		tax_buttons.append(_button(panel, "%d%%" % rate, Rect2(365+108*tax_buttons.size(),373,99,44), GameApp.send_war.bind("tax%d" % rate)))
	merc = _button(panel, "雇佣兵 · 10", Rect2(365,373,152,44), GameApp.send_war.bind("merc"))
	repair = _button(panel, "抢修城墙", Rect2(528,373,152,44), GameApp.send_war.bind("repair"))
	personal = _label(panel, "", Rect2(24,340,318,48), 15, JADE)
	flag_preview = _label(panel, "", Rect2(24,310,318,26), 15, GOLD)
	flag_preview.hide()
	GameApp.guild_sync.connect(_roster)
	GameApp.open_war.connect(show_panel)
	GameApp.war_changed.connect(_refresh)
	var target := get_node_or_null("../TargetFrame")
	if target: target.visibility_changed.connect(_layout)
	resized.connect(_layout)
	_layout()
	_refresh()

func _layout() -> void:
	panel.scale = Vector2.ONE * minf(1.0, minf((size.x-12)/704, (size.y-12)/panel.size.y))
	panel.position = ((size-panel.size*panel.scale)*0.5).round()
	# On narrow screens the PK / camera controls occupy the second row.
	var target := get_node_or_null("../TargetFrame") as Control
	var narrow := size.x < 1220
	var compact := narrow and target != null and target.visible
	strip.add_theme_font_size_override("font_size", 12 if compact and int(GameApp.war_state.get("slots", 0)) == 0 else 14)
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
	request_roster = true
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
	var prefix := "距结束 " if s.open else ("距封榜 " if int(s.get("slots", 0)) > 0 else "距开战 ")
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
	var best := -1
	for i in s.flags.size():
		var f: Dictionary = s.flags[i]
		var owner := int(f.owner)
		var challenger := int(f.challenger)
		var ours := owner > 0 and owner == GameApp.guild_id
		if ours: held += 1
		var tint := JADE if ours else (CORAL if owner else GOLD)
		var action := "驻守" if ours else ("夺取" if owner else "抢占")
		var holder := "我盟" if ours else _short(names.get(owner, "敌盟"), 3)
		var detail := holder + " · " + action
		var side := "我" if ours else ("敌" if owner else "空")
		var hint := action
		var priority := 0 if ours else (1 if owner else 2)
		var contested := bool(f.get("contested", false))
		if contested:
			tint = CORAL
			action = "清敌"
			detail = holder + " · 混战归零"
			hint = "混战"
			priority = 3
		elif challenger:
			var pushing := challenger == GameApp.guild_id
			tint = JADE if pushing else CORAL
			action = "坚守" if pushing else ("回防" if ours else "阻截")
			var team := "我盟" if pushing else _short(names.get(challenger, "敌盟"), 2)
			var percent := "%d%%" % (100 * int(f.progress) / int(s.capture))
			detail = "%s → %s %s" % [holder, team, percent]
			hint = action + percent
			priority = 5 if ours else (4 if pushing else 3)
		if priority > best:
			best = priority
			priority_hint = WAR_FLAGS[i].left(1) + (action if contested else hint)
		var name_tag := "%s  %d,%d" % [WAR_FLAGS[i], f.x, f.y]
		if contested:
			name_tag += "  清敌"
		elif challenger:
			name_tag += "  %s剩%d秒" % [action, int(s.capture) - int(f.progress)]
		elif owner:
			name_tag += "  +%d 分/秒" % s.hold
		cards[i].text = name_tag + "\n" + detail
		cards[i].add_theme_color_override("font_color", tint)
		meters[i].add_theme_stylebox_override("fill", _box(tint, tint))
		meters[i].max_value = s.capture
		meters[i].value = 0 if contested else (f.progress if challenger else (s.capture if owner else 0))
		summary.append(WAR_FLAGS[i].left(1) + side + "·" + hint)
		if strip.visible and world.is_inside_tree():
			_flag(i, Vector3(f.x,0,f.y), WAR_FLAGS[i] + " · " + holder + " · " + hint, int(s.radius))
			markers[i].modulate = tint
	return held

# Crown mails the entire roster, distributing remainder coins by ascending account ID.
func _roster(payload: Dictionary) -> void:
	roster_id = int(payload.guildId)
	member_count = payload.members.size()
	member_order = 0
	var found := false
	for member in payload.members:
		var id := int(member.accountId)
		if id == GameApp.my_account_id: found = true
		if id < GameApp.my_account_id: member_order += 1
	if not found: member_count = 0
	if panel.visible and int(GameApp.war_state.get("slots", 0)) == 0: _refresh()

func _rewards(s: Dictionary) -> void:
	var pool := int(s.tax)
	var share := "每人约得奖池 ÷ 结算时全盟人数"
	if GameApp.guild_id <= 0:
		share = "加入战盟后才可分得金币"
	elif roster_id == GameApp.guild_id and member_count > 0:
		var extra := member_order < pool % member_count
		var coins := pool / member_count + (1 if extra else 0)
		share = "当前 %d 人 · 若胜预计 %s 金币%s" % [member_count, _gold(coins), "（含余款 1 金）" if extra else ""]
	reward_preview.text = "胜盟全员平分 %s 金币 · 邮件发放\n%s" % [_gold(pool), share]
	var honor := int(s.get("honorPerKill", 0))
	var credit := "个人击杀计入赛季榜"
	if s.has("myKills"):
		var kills := int(s.myKills)
		credit = "本场击杀 %d · 贡献 %d 盟分" % [kills, kills * int(s.kill)]
		if honor > 0: credit += " · 荣誉 +%d" % (kills * honor)
	personal.text = credit + "\n" + ("每杀荣誉 +%d · " % honor if honor > 0 else "") + "按结算名单分金，与击杀无关"

func _war_standing(scores: Array, place: int, mine: int) -> String:
	var gap := "暂无得分"
	if not scores.is_empty() and int(scores[0].score) > 0:
		var first := int(scores[0].score)
		if place == 1:
			var second := int(scores[1].score) if scores.size() > 1 else 0
			gap = "同分居首" if first == second else "领先 %d 分" % (first - second)
		else:
			gap = "同分落后" if mine == first else "距榜首 %d 分" % (first - mine)
	var rank_text := "第%d" % place if place else "未上榜"
	return "我盟%s · %d 分 · %s" % [rank_text, mine, gap]

func _war_preview(s: Dictionary, held: int) -> void:
	if request_roster and panel.visible:
		request_roster = false
		if GameApp.guild_id > 0 and not GameApp.offline: GameApp.send_guild_query()
	_rewards(s)
	var joined := GameApp.guild_id > 0
	var alive := GameApp.hp > 0
	if not s.open and s.now < s.start:
		_prep(1, "生命状态", "已存活" if alive else "请先复活", alive)
		_prep(2, "普通地图集结", "%s 入场 · 无需竞标" % _hm(s.start), false)
		heading.text = "夺旗路线   ·   三旗可独立占领"
		flag_preview.text = "持旗 1 / 2 / 3 面   ·   每秒 +%d / +%d / +%d 分" % [s.hold, 2 * int(s.hold), 3 * int(s.hold)]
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
		var bonus := 0
		if s.has("outpost") and s.outpost.guarded and int(s.outpost.owner) == GameApp.guild_id:
			bonus = int(s.outpost.rate)
		lord.text = "我盟持旗 %d/3   ·   当前 +%d 分/秒" % [held, held * int(s.hold) + bonus]
	rules.text = "三旗独立 · 进圈 %d 格内独占 %d 秒\n混战或空圈重置进度，原主继续得分\n每旗每分钟 +%d 分 · 击杀 +%d 分\n正分最高者胜 · 同分战盟编号小者优先" % [s.radius, s.capture, 60 * int(s.hold), s.kill]
	if s.open and not strip.visible and not enter.disabled:
		enter.text = "普通地图 · 进入战场"

func _siege_preview(s: Dictionary, bidding: bool, qualified: bool) -> void:
	var date := Time.get_datetime_dict_from_unix_time(int(s.start) + 28800)
	var window := "%02d月%02d日  %s – %s" % [date.month, date.day, _hm(s.start), _hm(s.end)]
	var hint := "请先加入战盟"
	if GameApp.guild_id > 0:
		if bidding:
			hint = "暂入围 · 封榜时仍须在榜" if qualified else "未入围 · 请盟主竞标"
		elif strip.visible:
			hint = "已在战场 · 个人击杀计入赛季榜"
		elif not s.open:
			hint = "本场已结束 · 等待结算" if s.now >= s.end else "封榜中 · 等待资格确认"
		elif not qualified:
			hint = "已封榜 · 本周未入围"
		else:
			hint = "已入围 · 普通地图存活可入场"
			if GameApp.hp <= 0:
				enter.disabled = true
				enter.text = "请先复活"
				hint = "已入围 · 复活后从普通地图入场"
	siege_entry.text = "入场时段   " + window + "\n" + hint
	var rate := int(s.lord.get("rate",0))
	var levy := int(s.tax)*rate/100
	if s.lord.has("rate") and not strip.visible:
		panel.size.y = 429
		orders.show()
		orders.text = "城税 %d%% · 在任盟分得 %s 金币\n封榜锁税 · 税率每 5%% 少 2–3%% 打怪金币" % [rate,_gold(levy)]
		for i in tax_buttons.size():
			var btn := tax_buttons[i]
			btn.show()
			btn.disabled = not bidding or GameApp.guild_id <= 0 or GameApp.guild_id != int(s.lord.id) or GameApp.guild_leader_id != GameApp.my_account_id or rate == i*5
	reward_preview.text = "胜盟全员平分 %s 金币 · 邮件发放\n正分最高夺城 · 获城主称号\n在任盟员打怪：金币 +%d%% · 经验 +%d%%" % [_gold(int(s.tax)-levy), s.gold, s.exp]

func _workshop(s: Dictionary) -> void:
	var r: Dictionary = s.siege
	var target := int(r.target)
	var rally: String = FLAGS[int(r.rally)] if r.rally >= 0 else "大营"
	var wave := int(s.revive) if s.revive > 0 else int(r.wave)
	siege_entry.text = "复活波次   %d 秒  ·  %s集结\n我的战功   %d   ·   MVP 邮件 %s 金币" % [wave,rally,r.merit,_gold(r.gold)]
	heading.text = "战盟积分   ·   MVP %s  %d" % [_short(r.leader,6) if r.leader else "待定",r.best]
	enter.hide()
	season.hide()
	catapult.show()
	ballista.show()
	var own := target >= 0 and int(s.flags[target].owner) == GameApp.guild_id
	var blocked: bool = target < 0 or r.has("engine") or s.revive > 0 or int(s.flags[target].get("hp",0)) == 0
	if r.has("credit"):
		panel.size.y = 429
		orders.show()
		merc.show()
		repair.show()
		var gate: Dictionary = s.flags[target] if target >= 0 else {}
		var unavailable := target < 0 or int(s.revive) > 0 or int(gate.get("hp",0)) <= 0
		merc.disabled = unavailable or r.hired or r.credit < 10 or gate.has("mercTime")
		repair.disabled = unavailable or not own or gate.has("repair") or gate.get("contested",false) or int(gate.get("hp",0)) >= int(gate.get("maxHp",100))
		orders.text = "可用战功 %d · 佣兵 10 秒攻门或减伤 8/秒\n留守 8 格内 · 每 3 秒修 15 / 35，敌入圈中断" % r.credit
	catapult.disabled = blocked or own
	ballista.disabled = blocked
	lord.text = "攻城工坊   ·   " + (FLAGS[target] if target >= 0 else "靠近城门 8 格内")
	if r.has("engine"):
		var m: Dictionary = r.engine
		lord.text = "%s  ·  %s   %s" % [FLAGS[int(m.gate)],"投石车" if m.kind == "catapult" else "弩炮", "建造中 %d 秒" % m.build if m.build > 0 else "余 %d 发" % m.shots]
	rules.text = "每盟限一台，连射 5 发。投石车每发 −20\n弩炮攻门 −10，守己方门每发修复 15\n破门后独占 %d 秒，持门可夺水晶" % s.capture
	reward_preview.text = "城门过半且无争夺，可在门前复活\n战功   夺点 +20   击杀 +%d   炮击 +2\n最高战功获 MVP，同分账号编号小者优先" % s.kill

func _refresh() -> void:
	orders.hide()
	merc.hide()
	repair.hide()
	for btn in tax_buttons: btn.hide()
	catapult.hide()
	ballista.hide()
	enter.show()
	var s := GameApp.war_state
	strip.visible = GameApp.map_id == "loren" and s.get("inside", false)
	result.text = GameApp.war_result
	result.visible = Time.get_ticks_msec() < GameApp.war_result_until
	enter.disabled = not s.get("open",false) or strip.visible or GameApp.guild_id <= 0
	enter.text = "已在战场" if strip.visible else ("请先加入战盟" if GameApp.guild_id <= 0 else ("尚未开战" if enter.disabled else "进入战场"))
	if is_instance_valid(outpost_marker): outpost_marker.hide()
	if s.is_empty(): return
	var siege := int(s.get("slots",0)) > 0
	if s.open: confirm_until = 0
	panel.size.y = 376 if siege else 400
	siege_entry.visible = siege
	ranks.get_parent().size.y = 112 if siege else 142
	# The default progress theme reserves a full text line even without a percentage.
	for meter in meters:
		meter.scale.y = 6.0 / meter.size.y
	if not siege: rules.add_theme_constant_override("line_spacing", 0)
	elif rules.has_theme_constant_override("line_spacing"): rules.remove_theme_constant_override("line_spacing")
	personal.visible = not siege
	flag_preview.visible = not siege and not s.open and s.now < s.start
	rules.size.y = 56 if siege else 88
	reward_preview.position.y = 250 if siege else 282
	reward_preview.size.y = 64 if siege else 52
	enter.position.y = 320 if siege else 340
	season.position.y = enter.position.y
	title.add_theme_font_size_override("font_size", 16 if strip.visible and s.has("outpost") else 26)
	title.text = "罗兰攻城战" if siege else "盟战夺旗"
	season.text = "赛季榜" if siege else "赛季击杀榜"
	season.show()
	enter.size.x = 211
	var bidding: bool = siege and not s.open and s.now < s.start
	schedule.text = ("北京时间 · 周日" if siege else "北京时间 · 每日") + " %s – %s" % [_hm(s.start), _hm(s.end)]
	# Reserve three lines each for siege rules and settlement.
	if siege:
		rules.add_theme_constant_override("line_spacing", -4)
		reward_preview.add_theme_constant_override("line_spacing", -4)
		rules.position.y = 184
	else:
		reward_preview.remove_theme_constant_override("line_spacing")
		rules.position.y = 192
	var winner := str(s.lord.name)
	lord.text = "现任城主   " + (winner if winner else "虚位以待")
	rules.text = "旗旁 %d 格内独占 %d 秒夺旗，阵亡中断\n每旗 +%d 分/秒   ·   击杀 +%d 分\n胜盟平分 %d 金币，获城主称号" % [s.radius,s.capture,s.hold,s.kill,s.tax]
	heading.text = "战盟积分榜"
	var qualified := not siege
	if siege:
		for bid in s.get("bids", []):
			if int(bid.id) == GameApp.guild_id: qualified = true
		if bidding:
			heading.text = "竞标榜   ·   开战锁定前 %d 盟" % s.slots
			rules.text = "盟主用战盟资金加价，落选不退\n同价时战盟编号小者优先\n入围成员须在普通地图存活时入场"
			enter.disabled = GameApp.guild_id <= 0 or GameApp.guild_leader_id != GameApp.my_account_id
			if enter.disabled and GameApp.guild_id > 0: enter.text = "仅盟主可竞标"
			if not enter.disabled:
				enter.text = ("确认扣除 %d 资金" % s.bid) if confirm_until > Time.get_ticks_msec() else (("暂入围" if qualified else "未入围") + "   ·   竞标 +%d" % s.bid)
		else:
			heading.text = "战盟积分榜   ·   已封榜"
			rules.text = "独占 %d 秒夺门，持门方可占水晶\n门 / 晶每秒 +%d / +%d 分，击杀 +%d 分\n普通地图存活可入场 · 每 %d 秒复活" % [s.capture,s.hold,s.crystal,s.kill,s.wave]
			if s.open and not strip.visible and GameApp.guild_id > 0:
				enter.disabled = not qualified
				enter.text = "已入围 · 进入战场" if qualified else "未取得本周资格"
		_siege_preview(s, bidding, qualified)
	var names := {0:"中立"}
	var mine := 0
	var place := 0
	var rates := {}
	if not siege and s.open:
		if s.has("outpost") and s.outpost.guarded:
			rates[int(s.outpost.owner)] = int(s.outpost.rate)
		for flag in s.flags:
			var owner_id := int(flag.owner)
			if owner_id > 0: rates[owner_id] = int(rates.get(owner_id, 0)) + int(s.hold)
	for child in ranks.get_children(): child.free()
	var index := 0
	for row in (s.bids if bidding else s.scores):
		index += 1
		names[int(row.id)] = row.name
		var own := int(row.id) == GameApp.guild_id
		var points := int(row.amount if bidding else row.score)
		if own:
			mine = points
			place = index
		var live: bool = not siege and s.open
		var line := _label(ranks, "%02d     %s" % [index,_short(row.name,7 if live else 10)], Rect2(), 16, JADE if own else CREAM)
		if live:
			_label(line, "+%d 分/秒" % rates.get(int(row.id), 0), Rect2(154,0,82,28), 14, MUTED)
		line.custom_minimum_size.y = 29
		_label(line, str(points), Rect2(220,0,80,28), 16, GOLD).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if index == 0: _label(ranks, "暂无参战战盟", Rect2(), 16, MUTED)
	var summary: Array[String] = []
	var held := 0
	if not siege:
		held = _war_flags(s, names, summary)
		if s.open and GameApp.guild_id > 0: heading.text = _war_standing(s.scores, place, mine)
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
		if f.get("maxHp",0) > 0 and not f.challenger:
			var hp := int(f.get("hp",0))
			var phase := "坚固" if hp > 50 else ("受损" if hp > 0 else "已破")
			if f.get("contested",false): phase = "争夺"
			var tint := JADE if hp > 50 else CORAL
			state = "%s  %s %d/%d" % [_short(owner),phase,hp,f.maxHp]
			var detail := "%d,%d" % [f.x,f.y]
			if f.has("mercTime"):
				detail = ("我佣" if int(f.mercGuild)==GameApp.guild_id else "敌佣") + "%ds" % f.mercTime
			if f.has("repair"):
				detail += (" 支撑" if f.repair > 3 else " 加固") + "%ds" % f.repair
			cards[i].text = "%s  %s\n%s" % [FLAGS[i],detail,state]
			cards[i].add_theme_color_override("font_color",tint)
			meters[i].max_value = f.maxHp
			meters[i].value = hp
			meters[i].add_theme_stylebox_override("fill", _box(tint,tint))
		summary.append(FLAGS[i].left(1)+"·"+(_short(owner,3) if not f.challenger else "%d%%" % (100*f.progress/s.capture)))
		if strip.visible and world.is_inside_tree(): _flag(i, Vector3(f.x,0,f.y), FLAGS[i]+" · "+state, int(s.radius))
	if not s.open and s.now < s.start:
		if not siege: heading.text = "参战清单"
		var joined := GameApp.guild_id > 0
		var leader := joined and GameApp.guild_leader_id == GameApp.my_account_id
		_prep(0, "战盟身份", ("已加入 · 盟主" if leader else "已加入 · 成员") if joined else "请先加入战盟", joined)
		if siege:
			_prep(1, "参战资格", "暂入围 · %d 资金" % mine if qualified else ("请竞标加价" if leader else "等待盟主竞标"), qualified)
			_prep(2, "%s 封榜开战" % _hm(s.start), "已存活 · 请在普通地图" if GameApp.hp > 0 else "入场前请先复活", GameApp.hp > 0)
	if GameApp.map_id == "lorencia" and winner: _flag(0, Vector3(50,0,51), "罗兰城主 · "+winner, 0)
	var timer: String = "%d 秒复活" % s.revive if s.revive > 0 else countdown.text
	if siege:
		if strip.visible and s.open and s.has("siege"): _workshop(s)
		battle_summary = "攻城战    %s    我盟 %d 分\n%s" % [timer,mine,"    ".join(summary)]
		if s.has("siege"):
			battle_summary = "攻城工坊  ·  %s  ·  我盟 %d 分\n%s" % [timer,mine,"    ".join(summary)]
		compact_score = "战报\n%d 分" % mine
	else:
		var rate := int(rates.get(GameApp.guild_id, 0))
		battle_summary = "夺旗  %s  我盟 %d 分  +%d 分/秒\n%s" % [timer,mine,rate,"  ".join(summary)]
		compact_score = "%s\n+%d 分/秒" % [priority_hint,rate]
	if s.open and s.has("outpost"):
		var p: Dictionary = s.outpost
		var side := "北哨" if int(p.y) < 40 else "南哨"
		var status := "待占"
		if p.get("contested", false): status = "混战"
		elif p.challenger: status = ("我占" if int(p.challenger) == GameApp.guild_id else "敌占") + "%d/%d" % [p.progress, s.capture]
		elif p.owner: status = ("我方" if int(p.owner) == GameApp.guild_id else "敌方") + ("+%d/s" % p.rate if p.guarded else "空守")
		schedule.text = "%s (%d,%d) %s · %d秒" % [side,p.x,p.y,status,maxi(0,int(p.until)-int(s.now))]
		if strip.visible:
			title.text = "%d连杀 · 哨站+%d" % [s.get("streak",0),s.get("pointHonor",0)]
			battle_summary = "%s %s  %d分  %d连杀\n%s" % [timer if s.revive > 0 else side + "(%d,%d)" % [p.x,p.y],status,mine,s.get("streak",0),"  ".join(summary)]
			if world.is_inside_tree(): _outpost(p, int(s.radius), side + " · " + status)
	_layout()

func _outpost(p: Dictionary, radius: int, caption: String) -> void:
	if not is_instance_valid(outpost_marker):
		outpost_marker = Label3D.new()
		outpost_marker.font = Mu.title_font()
		outpost_marker.font_size = 42
		outpost_marker.outline_size = 10
		outpost_marker.pixel_size = 0.009
		outpost_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		var ring := TorusMesh.new()
		ring.inner_radius = radius - 0.08
		ring.outer_radius = radius + 0.08
		var zone := MeshInstance3D.new()
		zone.mesh = ring
		zone.position.y = -2.4
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = JADE
		zone.material_override = mat
		outpost_marker.add_child(zone)
		world.add_child.call_deferred(outpost_marker)
	outpost_marker.position = Vector3(p.x, world.height_at(p.x,p.y)+2.5, p.y)
	outpost_marker.text = caption + "\n驻守 +%d分/秒 · 每轮首夺 +%d荣誉" % [p.rate,p.reward]
	outpost_marker.modulate = JADE
	outpost_marker.show()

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
