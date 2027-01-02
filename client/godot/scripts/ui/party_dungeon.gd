extends Control
## Autoload overlay: the result survives the immediate transfer back to town.
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")
const Affix = preload("res://scripts/ui/weekly_affix.gd")
var panel := Control.new()
var shade := ColorRect.new()
const Badge = preload("res://scripts/ui/party_badge.gd")
var finder := Button.new()
var roster_ids: Array = []
var check_left := 0
var deadline := 0
var primary := Button.new()
var skip_roll := Button.new()
var mode := Button.new()
var lower := Button.new()
var raise_depth := Button.new()
const SeasonBoard = preload("res://scripts/ui/countseason_ui.gd")
var season := Button.new()
var speed := Button.new()
var speed_open := false
var board: Dictionary = {}
var close := Button.new()
var state: Dictionary = {}
var action := ""
var dismissed := -1
var result_timer := Timer.new()

func _ready() -> void:
	name = "PartyDungeon"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	shade.color = MU.PANEL_SHADE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(panel)
	panel.draw.connect(_paint)
	for b in [primary, mode, speed, season, finder, close, skip_roll, lower, raise_depth]:
		panel.add_child(b)
		PanelSkin.chip(b, b == primary)
		b.add_theme_font_override("font", MU.body_font())
		b.add_theme_font_size_override("font_size", 17)
	for step in [lower, raise_depth]:
		step.size = Vector2(44, 44)
		step.position = Vector2(214 if step == lower else 262, 310)
		step.text = "−" if step == lower else "+"
		step.pressed.connect(_change_depth.bind(-1 if step == lower else 1))
	season.text = "赛季榜"
	season.position = Vector2(224, 288)
	season.size = Vector2(154, 44)
	season.pressed.connect(_open_season)
	speed.position = Vector2(383, 8)
	speed.size = Vector2(112, 44)
	speed.pressed.connect(_open_speed)
	GameApp.dungeonspeed_changed.connect(_show_speed)
	mode.pressed.connect(func() -> void: GameApp.dungeon_action("info", not state.get("raid", false)))
	finder.text = "找队伍"
	finder.size = Vector2(82, 44)
	finder.pressed.connect(_find_party)
	primary.pressed.connect(_act)
	skip_roll.text = "放弃"
	skip_roll.position = Vector2(96, 260)
	skip_roll.size = Vector2(156, 44)
	skip_roll.pressed.connect(func() -> void: GameApp.dungeon_action("pass"))
	close.text = "✕"
	MU.apply_close_button(close)
	close.pressed.connect(_dismiss)
	add_child(result_timer)
	result_timer.one_shot = true
	result_timer.timeout.connect(_dismiss)
	resized.connect(_fit)
	GameApp.dungeon_changed.connect(_update)
	GameApp.party_changed.connect(_roster_changed)
	hide()

func _change_depth(delta: int) -> void:
	GameApp.dungeon_action("info", false, false, int(state.get("depth", 0)) + delta)

func _find_party() -> void:
	hide()
	GameApp.lfg_ui.activity = "团队副本" if state.get("raid", false) else "组队副本"
	GameApp.lfg_ui.reopen()

func _act() -> void:
	if action == "regroup":
		dismissed = -1
		if GameApp.party_members.is_empty() and not state.get("couple", false):
			_find_party()
			GameApp.set_dungeon_state({})
			return
		if GameApp.my_account_id > 0 and GameApp.party_leader_id == GameApp.my_account_id:
			GameApp.dungeon_action("open")
		else:
			GameApp.dungeon_action("info", state.get("raid", false), state.get("couple", false))
		return
	GameApp.dungeon_action(action)

func _process(_delta: float) -> void:
	if not visible or check_left <= 0: return
	var left := maxi(0, ceili((deadline - Time.get_ticks_msec()) / 1000.0))
	if left == check_left: return
	check_left = left
	panel.queue_redraw()
	if not left:
		primary.disabled = true
		GameApp.dungeon_action("info", state.get("raid", false), state.get("couple", false))

func _open_season() -> void:
	var ui := SeasonBoard.new()
	ui.kind = SeasonBoard.Kind.RAID
	panel.hide()
	ui.tree_exited.connect(panel.show, CONNECT_ONE_SHOT)
	add_child(ui)

func _open_speed() -> void:
	speed_open = true
	lower.hide()
	raise_depth.hide()
	finder.hide()
	mode.hide()
	primary.hide()
	speed.text = "刷新榜单"
	_show_speed({"msg":"正在读取榜单…"})
	GameApp.request_dungeonspeed()

func _show_speed(data: Dictionary) -> void:
	if speed_open:
		board = data
		panel.queue_redraw()

func _dismiss() -> void:
	if speed_open:
		_update(state)
		return
	if state.get("phase") == "check":
		dismissed = int(state.check)
		if state.get("ready", false) or state.get("leader", false):
			GameApp.dungeon_action("decline")
	elif state.get("phase") == "result":
		GameApp.set_dungeon_state({})
	hide()

func _roster_changed() -> void:
	# HP updates also emit party_changed. Refresh only on membership changes.
	var ids := GameApp.party_members.map(func(m): return m.get("accountId", 0))
	if ids == roster_ids: return
	roster_ids = ids
	if visible and state.get("phase") == "lobby" and not speed_open and panel.visible:
		GameApp.dungeon_action("info", state.get("raid", false), state.get("couple", false))

func reopen(raid := false) -> void:
	dismissed = -1
	GameApp.dungeon_action("info", raid)

func _fit() -> void:
	panel.position = ((size - panel.size) / 2).round()
	if not shade.visible:
		panel.position.y = 8

func _signed_up(team: Array) -> int:
	return team.filter(func(m): return m.get("leader", false) or m.get("ready", false)).size()

func _update(data: Dictionary) -> void:
	var ui := get_node_or_null("RaidBoard")
	if ui:
		remove_child(ui)
		ui.queue_free()
	speed_open = false
	state = data
	var phase := str(data.get("phase", ""))
	result_timer.stop()
	check_left = int(data.get("checkLeft", 60)) if phase == "check" else 0
	deadline = Time.get_ticks_msec() + check_left * 1000
	visible = phase in ["lobby", "check", "run", "council", "result"] and not (phase == "check" and int(data.check) == dismissed)
	if not visible: return
	shade.visible = phase in ["lobby", "check", "council"]
	close.visible = phase not in ["run", "council"]
	skip_roll.visible = phase == "council" and not data.get("ready", false)
	primary.visible = phase != "result"
	primary.disabled = false
	var raid := bool(data.get("raid", false))
	mode.visible = phase == "lobby" and not data.get("couple", false)
	finder.visible = mode.visible
	finder.position = Vector2(486 if raid else 296, 8)
	season.visible = mode.visible and raid
	speed.visible = mode.visible and not raid
	var depth := int(data.get("depth", 0))
	lower.visible = speed.visible and data.get("leader", false) and int(data.get("maxDepth", 0)) > 0
	raise_depth.visible = lower.visible
	lower.disabled = depth <= 0
	raise_depth.disabled = depth >= mini(int(data.get("maxDepth", 0)), int(data.get("keystone", 0)))
	speed.text = "副本竞速"
	mode.text = "普通副本" if raid else "团队副本 · 4–10 人"
	mode.position = Vector2(24, 288)
	mode.size = Vector2(182, 44)
	if phase == "council":
		panel.size = Vector2(568, 324)
		primary.position = Vector2(316, 260)
		primary.size = Vector2(156, 44)
		primary.disabled = data.get("ready", false)
		primary.text = "已表决" if primary.disabled else "参与掷点"
		action = "roll"
	elif phase == "run":
		panel.size = Vector2(482, 108) if depth > 0 else Vector2(336, 82 if data.has("hazard") or data.get("solo", false) else 58)
		primary.position = Vector2(258, 7)
		primary.size = Vector2(68, 44)
		primary.text = "退出"
		action = "leave"
	elif phase == "result":
		panel.size = Vector2(560, 110 if depth > 0 else 92)
		if data.get("regroup", false):
			action = "regroup"
			primary.show()
			primary.position = Vector2(292, 9)
			primary.size = Vector2(136, 44)
			primary.text = "一键重组"
		else:
			result_timer.start(7)
	else:
		panel.size = Vector2(644, 374) if raid else Vector2(560, 352)
		var ordinary: bool = not raid and not data.get("couple", false)
		if ordinary:
			panel.size.y = 374
		mode.position.y = panel.size.y - 64
		season.position.y = mode.position.y
		primary.position = Vector2(panel.size.x - 248, mode.position.y)
		primary.size = Vector2(224, 44)
		var leader: bool = data.get("leader", false)
		var ready: bool = data.get("ready", false)
		var members: Array = data.get("members", [])
		var fee := int(data.get("fee", 0))
		var cost := "免费" if fee == 0 else "%d 金币" % fee
		if phase == "lobby":
			action = "open"
			primary.text = "发起集结" if leader else "等待队长集结"
			primary.disabled = not leader or members.size() < (4 if raid else 2)
		elif leader:
			action = "start"
			primary.text = "确认出发 · " + cost
			var count := _signed_up(members)
			primary.disabled = count < 4 if raid else (count < 2 or count > 5)
			if ordinary:
				primary.text = "%d 人出发 · %s" % [count, cost]
				if count < 2:
					primary.text = "还差 1 人确认"
				elif count > 5:
					primary.text = "请 %d 人取消确认" % (count - 5)
		else:
			action = "decline" if ready else "confirm"
			primary.text = "取消确认" if ready else "确认参加 · " + cost
		if raid:
			if phase == "lobby" and members.size() < 4:
				primary.text = "还需 %d 人组队" % (4 - members.size()) if not members.is_empty() else "请先找队伍"
			elif phase == "check":
				if leader:
					var signed := _signed_up(members)
					primary.disabled = primary.disabled or not _missing_roles(members, true).is_empty() or _over_cap(members, true)
					primary.text = "%d 人出发 · %s" % [signed, cost] if signed >= 4 else "还差 %d 人确认" % (4 - signed)
				else:
					primary.text = "撤回报名" if ready else "确认报名 · " + cost
		if ordinary and phase == "lobby" and members.size() < 2:
			primary.text = "请先找队伍"
			if data.has("soloSeconds"):
				action = "solo"
				primary.disabled = false
				primary.text = "单人挑战 · " + cost
		if ordinary and phase == "check" and check_left <= 0:
			primary.disabled = true
			primary.text = "集结已过期"
		if ordinary and depth > int(data.get("keystone", depth)) and action != "decline":
			primary.disabled = true
			primary.text = "钥石不足"
		if data.get("locked", false):
			primary.disabled = true
			primary.text = "不可参加"
	close.position = Vector2(panel.size.x - 56, 7)
	_fit()
	panel.queue_redraw()

func _text(x: int, y: int, text: String, px: int, color: Color, width := -1, title := false) -> void:
	panel.draw_string(MU.title_font() if title else MU.body_font(), Vector2(x,y), text, HORIZONTAL_ALIGNMENT_LEFT, width, px, color)

func _paint() -> void:
	var rect := Rect2(Vector2.ZERO, panel.size)
	var secs := int(state.get("seconds", 0))
	var clock := "%02d:%02d" % [secs / 60, secs % 60]
	if state.get("phase") == "council":
		panel.draw_style_box(PanelSkin.frame(), rect)
		_text(24, 38, "战利品议会  ·  " + str(state.loot), 22, MU.GOLD_HI, 430, true)
		_text(480, 38, clock, 18, MU.TEXT_WARN)
		_text(24, 68, "额外掉落 · 最高点获奖，同点按账号顺序，超时放弃。", 16, MU.TEXT_SUB)
		for i: int in state.rolls.size():
			var v: Dictionary = state.rolls[i]
			var x := 24 + (i / 5) * 266
			var y := 98 + (i % 5) * 33
			var choice := str(v.get("choice", ""))
			_text(x, y, str(v.name), 17, MU.TEXT_MAIN, 162)
			_text(x+166, y, "%d 点" % v.roll if choice == "roll" else ("放弃" if choice == "pass" else "待定"), 17, MU.GOLD_HI if choice == "roll" else MU.TEXT_SUB)
		return
	if not shade.visible:
		panel.draw_style_box(PanelSkin.frame(), rect)
		var level := int(state.get("depth", 0))
		if level > 0:
			var result: bool = state.get("phase") == "result"
			var reward := str(state.get("rewardPreview", "未获得宝箱"))
			var label := "已含" if result and state.has("chestTier") else ("" if result else "当前")
			_text(16, 70, "深度 +%d   ·   %s%s" % [level, label, reward], 16, MU.GOLD_HI)
			_text(16, 94, Affix.caption(state), 14, MU.TEXT_SUB, 452)
		if state.get("phase") == "run" and level == 0 and panel.size.y > 58:
			_text(15, 69, ("独行" if state.get("solo", false) else "组队") + "  /  " + str(state.get("affix", {}).get("name", "")) + "  ·  " + str(state.get("hazard", "限时挑战")), 15, MU.TEXT_WARN, 310)
		if state.get("phase") == "result":
			if state.get("solo", false):
				_text(18, 32, "单人挑战   /   " + ("%s 级 · %d 秒 · 评级 +%d 金" % [state.grade, state.get("elapsed", 0), state.get("bonus", 0)] if state.has("grade") else "挑战结束"), 18, MU.GOLD_HI, 455, true)
				_text(18, 63, str(state.msg), 16, MU.TEXT_MAIN, 505)
			elif state.has("rolls"):
				_text(20, 26, "议会胜者 · " + str(state.get("winner", "全员放弃")), 17, MU.GOLD_HI, 410)
				_text(20, 48, str(state.msg), 15, MU.TEXT_MAIN, 410)
			elif state.has("grade"):
				_text(18, 26, "%s 级   ·   %d 秒通关   ·   含评级金币 +%d" % [state.grade, state.get("elapsed", 0), state.get("bonus", 0)], 17, MU.GOLD_HI, 410, true)
				_text(18, 48, str(state.msg), 15, MU.TEXT_MAIN, 410)
			elif state.get("regroup", false):
				_text(20, 27, str(state.msg) + "   ·   回城重整", 18, MU.GOLD_HI, 264, true)
				_text(20, 48, "重新集结，确认出发前不扣费", 15, MU.TEXT_SUB)
			else:
				_text(20, 38, str(state.msg), 18, MU.GOLD_HI, 410, true)
		elif state.get("couple", false):
			_text(15, 25, "同心试炼   ·   %d / %d 波   剩余 %d" % [state.wave, state.waves, state.remaining], 17, MU.GOLD_HI)
			_text(15, 47, clock, 16, MU.TEXT_WARN if secs <= 30 else MU.TEXT_MAIN)
			_text(80, 47, "清波后复活" if state.dead else "退出将结束双方试炼", 14, MU.TEXT_SUB)
		elif state.get("raid", false):
			_text(15, 25, "团队副本   ·   阶段 %d / %d   %s" % [state.wave, state.waves, state.form], 16, MU.GOLD_HI, 236)
			_text(15, 47, clock, 16, MU.TEXT_WARN if secs <= 30 else MU.TEXT_MAIN)
			var rage := int(state.get("enrage", 0))
			var warning := "狂暴 ×%d · 每10秒冲击" % rage if rage else "%d 秒后狂暴" % int(state.get("enrageIn", 0))
			_text(80, 47, "观战 · 转阶段复活" if state.dead else warning, 14, MU.TEXT_WARN if rage else MU.TEXT_SUB)
		elif state.has("stage"):
			var waiting := int(state.get("spawnIn", 0)) > 0
			var wave := int(state.wave) + int(waiting)
			var count: String = "" if waiting else "   余%d" % state.remaining
			_text(15, 24, "%d/%d   %s%s" % [wave, state.waves, state.stage, count], 16, MU.GOLD_HI, 238)
			_text(15, 46, clock, 15, MU.TEXT_WARN if secs <= 30 else MU.TEXT_MAIN)
			var hint := "%s 级  ·  金币 +%d" % [state.get("grade", ""), state.get("bonus", 0)]
			var color := MU.TEXT_SUB
			if waiting:
				hint = "%d 秒后出现" % state.spawnIn
				color = MU.GOLD_HI
			elif state.dead:
				hint = "观战 · 清波后复活"
			elif state.has("strikeIn"):
				hint = "撤离红格！  %d 秒" % state.strikeIn
				color = Color("ff9768")
			_text(82, 46, hint, 15, color, 168)
		else:
			_text(15, 25, "第 %d / %d 波    ·    剩余 %d" % [state.wave, state.waves, state.remaining], 17, MU.GOLD_HI)
			_text(15, 47, clock, 16, MU.TEXT_WARN if secs <= 30 else MU.TEXT_MAIN)
			_text(80, 47, "观战 · 清波后复活" if state.dead else Affix.caption(state, true), 14, MU.TEXT_SUB)
		return
	PanelSkin.draw_window(panel, rect)
	MU.draw_gold_corners(panel, rect.grow(-4), 19)
	if speed_open:
		_draw_speed()
		return
	if state.phase == "check" and state.get("couple", false):
		var team: Array = state.get("members", [])
		var count := _signed_up(team)
		var baseline := int(panel.size.y) - 36
		var tint := MU.TEXT_WARN if check_left <= 10 else MU.GOLD_HI
		_text(25, 30, "准备检查 · 队长和已确认队员将出发", 17, MU.GOLD_HI, -1, true)
		_text(25, baseline, "就绪 %d/%d   ·   %02d 秒后取消" % [count, team.size(), check_left], 16, tint)
		panel.draw_rect(Rect2(25, baseline + 9, 148, 3), Color("453929"))
		panel.draw_rect(Rect2(25, baseline + 9, 148 * check_left / 60.0, 3), tint)
	if state.get("couple", false):
		_couple_lobby(clock)
		return
	if state.get("raid", false):
		_raid_lobby(clock)
		return
	var checking: bool = state.phase == "check"
	var members: Array = state.get("members", [])
	_text(24, 39, "出发确认" if checking else "组队副本", 26, MU.GOLD_HI, -1, true)
	_text(149, 37, "%d 波   /   %s" % [state.waves, clock], 16, MU.TEXT_SUB)
	var depth := int(state.get("depth", 0))
	if checking:
		var tint := MU.TEXT_WARN if check_left <= 10 else MU.GOLD_HI
		_text(302, 34, "就绪 %d/%d   ·   %02d 秒后取消" % [_signed_up(members), members.size(), check_left], 16, tint)
		panel.draw_rect(Rect2(302, 43, 184, 3), Color("453929"))
		panel.draw_rect(Rect2(302, 43, 184 * check_left / 60.0, 3), tint)
	if str(state.get("affix", {}).get("name", "")).is_empty():
		_text(25, 77, "清波后复活   ·   通关后每人获得金币、经验和物品", 16, MU.TEXT_MAIN)
	else:
		_draw_affix_preview(state.affix)
	if action == "solo":
		_draw_solo()
		return
	var compact := members.size() > 5
	for i in (8 if compact else 5):
		var y := 91 + (i % 4) * 39 if compact else 91 + 32*i
		if compact:
			_slot(members, i, 23 + (i / 4) * 260, y, 254)
			continue
		panel.draw_rect(Rect2(23, y, 514, 30), Color("372916") if i == 0 else Color("24201a"))
		if i >= members.size():
			_text(44, y+23, "—    空位", 15, MU.TEXT_MUTED)
			continue
		var m: Dictionary = members[i]
		var leader: bool = m.leader
		var ink := MU.GOLD_HI if leader else MU.TEXT_MAIN
		var job := int(m.get("class", 0))
		Badge.draw(panel, Vector2(43, y+15), job)
		_text(65, y+21, ServerRules.class_name_of(job), 15, ink, 68)
		_text(142, y+22, str(m.name), 17, ink, 151)
		_text(302, y+23, "Lv. %d" % m.level, 15, MU.TEXT_SUB)
		var status := "已确认" if m.ready else ("队长" if leader else ("待确认" if state.phase == "check" else "队员"))
		var tint := Color("9dd6ad") if m.ready else (MU.GOLD_HI if leader else MU.TEXT_SUB)
		panel.draw_circle(Vector2(439, y+17), 4, tint)
		_text(455, y+23, status, 15, tint)
	var fee := int(state.get("fee", 0))
	var cost := "今日免费剩 %d 次" % int(state.get("free", 0)) if fee == 0 else "出发扣 %d 金币" % fee
	_text(25, 270, "同图 2–5 人出发", 16, MU.GOLD_HI)
	_text(174, 270, cost, 16, MU.TEXT_OK if fee == 0 else MU.GOLD_HI)
	if not _score_hint(319, 270, 224):
		_text(357, 270, str(state.get("hazard", "清波复活 · 奖励独享")), 15, MU.TEXT_SUB)
	var hint := str(state.get("msg", ""))
	var guide := "队长发起集结，队员确认后由队长出发。通关一次解锁日常扫荡。"
	if checking:
		guide = "仅队长和已确认队员入场。出发前请复活并结束交易。"
		if _signed_up(members) > 5:
			guide = "已超过 5 人，请部分队员取消确认后再出发。"
	elif members.size() < 2:
		guide = "点击上方「找队伍」加入组队副本，至少需要两人。"
	if depth > 0:
		guide = "深度 +%d · 每人扣 %d 钥石（余 %d） · 最快%s" % [depth, depth, int(state.get("keystone", 0)), state.get("rewardPreview", "")]
		if hint:
			hint = "深度 +%d · %s" % [depth, hint]
	elif lower.visible:
		guide = "普通 · 用 − / + 选择深度 · 今日可用钥石 %d" % int(state.get("keystone", 0))
	_text(25, 296, hint if hint else guide, 15, MU.TEXT_WARN if hint else MU.TEXT_MAIN, 510)

func _draw_solo() -> void:
	var secs := int(state.soloSeconds)
	panel.draw_rect(Rect2(23, 97, 514, 148), Color("211b17"))
	_text(39, 131, "独行试炼   /   %02d:%02d" % [secs / 60, secs % 60], 22, MU.GOLD_HI, -1, true)
	_text(39, 164, "一命清完 %d 波，倒下或超时即失败。" % state.waves, 16, MU.TEXT_MAIN)
	_text(39, 193, "基础金币、经验减半，保留评级奖与物品。", 15, MU.TEXT_MAIN)
	_text(39, 222, "不计组队竞速、连胜或扫荡解锁。", 15, MU.TEXT_SUB)
	var affix := str(state.get("affix", {}).get("name", ""))
	for x in range(-2, 3):
		for y in range(-2, 3):
			var hit := absi(x) + absi(y) <= 1
			match affix:
				"铁壁": hit = maxi(absi(x), absi(y)) <= 1
				"血月": hit = absi(x) == absi(y) and absi(x) <= 1
				"狂怒": hit = x * y == 0
			panel.draw_rect(Rect2(454 + 19*x, 146 + 19*y, 16, 16), Color("ffcd80") if x == 0 and y == 0 else (Color("c85536") if hit else Color("46392b")))
	_text(397, 226, str(state.get("hazard", "避开红格")), 15, MU.TEXT_WARN, 135)
	_text(25, 270, "与组队共享次数及费用   ·   今日免费剩 %d 次" % int(state.get("free", 0)), 16, MU.TEXT_OK)
	_text(25, 295, "想和同伴出发？点击「找队伍」招募或匹配 2–5 人队。", 15, MU.TEXT_SUB)

func score_hint() -> String:
	var target := int(state.get("scoreTarget", 0))
	if target <= 0: return ""
	var score := int(state.get("wornScore", 0))
	return "装评 %d / 建议 %d · %s" % [score, target, "差 %d" % (target-score) if score < target else "达标"]

func _score_hint(x: int, y: int, width: int) -> bool:
	var text := score_hint()
	if text.is_empty(): return false
	_text(x, y, text, 14, MU.TEXT_OK if int(state.get("wornScore", 0)) >= int(state.scoreTarget) else MU.TEXT_WARN, width)
	return true

func _draw_affix_preview(a: Dictionary) -> void:
	var stats := PackedStringArray()
	if int(a.hp) > 0:
		stats.append("生命 +%d%%" % a.hp)
	if int(a.attack) > 0:
		stats.append("攻击 +%d%%" % a.attack)
	panel.draw_rect(Rect2(23, 56, 514, 29), Color("302317"))
	panel.draw_rect(Rect2(23, 56, 3, 29), MU.GOLD_DIM)
	_text(34, 76, "本周 · " + str(a.name), 15, MU.GOLD_HI, 107, true)
	_text(146, 76, "魔物  " + "  ".join(stats), 15, MU.TEXT_WARN, 218)
	_text(370, 76, "通关金币经验 +%d%%" % a.reward, 15, MU.TEXT_OK, 162)

func _speed_time(ms: int) -> String:
	return "%02d:%02d.%03d" % [ms / 60000, ms / 1000 % 60, ms % 1000]

func _draw_speed() -> void:
	_text(24, 39, "副本竞速", 26, MU.GOLD_HI, -1, true)
	_text(162, 37, "周榜   /   " + str(board.get("week", "—")), 16, MU.TEXT_SUB)
	panel.draw_rect(Rect2(24, 57, 512, 1), Color("806336"))
	if board.has("msg"):
		_text(35, 172, str(board.msg), 18, MU.TEXT_MAIN, 489)
		return
	for col in [[36,"名次"], [111,"角色"], [286,"通关用时"], [418,"金币奖励"]]:
		_text(col[0], 84, col[1], 15, MU.TEXT_SUB)
	var top: Array = board.top
	for i in 3:
		var y := 94 + i * 43
		var tint: Color = [MU.GOLD_HI, Color("d0dfef"), Color("e3ac83")][i]
		panel.draw_rect(Rect2(24, y, 512, 39), Color("392a16") if i == 0 else Color("24201a"))
		panel.draw_rect(Rect2(24, y+5, 3, 29), tint)
		_text(42, y+27, "%02d" % (i+1), 20, tint, -1, true)
		_text(111, y+26, str(top[i].name) if i < top.size() else "虚位以待", 17, tint, 165)
		_text(286, y+26, _speed_time(int(top[i].ms)) if i < top.size() else "—", 17, MU.TEXT_MAIN)
		_text(418, y+26, str(int(board.gold[i])), 17, MU.GOLD_HI)
	var rank := int(board.me.rank)
	panel.draw_rect(Rect2(24, 231, 512, 42), Color("69522f"), false, 1)
	_text(38, 259, "我的最佳", 18, MU.GOLD_HI, -1, true)
	_text(154, 259, "第 %d 名" % rank if rank else "本周尚未通关", 17, MU.TEXT_MAIN)
	if rank:
		_text(286, 259, _speed_time(int(board.me.ms)), 18, MU.GOLD_HI)
	_text(25, 300, "普通组队副本从第一波开始计时，每人只取本周最快成绩。", 16, MU.TEXT_MAIN)
	_text(25, 326, "北京时间周一零点结算，前三名通过邮件领取金币。", 15, MU.TEXT_SUB)

func _slot(members: Array, i: int, x: int, y: int, w: int) -> void:
	var m: Dictionary = members[i] if i < members.size() else {}
	var lead := bool(m.get("leader", false))
	var ready := bool(m.get("ready", false))
	var ink := MU.GOLD_HI if lead else (Color("96deba") if ready else MU.TEXT_SUB)
	var row := Rect2(x, y, w, 28 if state.get("raid", false) else 35)
	panel.draw_rect(row, Color("392a16") if lead else Color("211f1b"))
	panel.draw_rect(Rect2(x, y+6, 2, 23), ink if not m.is_empty() else Color("4a4033"))
	if m.is_empty():
		_text(x+10, y+23, "%02d" % (i+1), 14, MU.TEXT_MUTED)
		_text(x+41, y+23, "空位", 15, MU.TEXT_MUTED)
		return
	Badge.draw(panel, Vector2(x+20, y+17), int(m.get("class", 0)))
	var raid := bool(state.get("raid", false))
	if raid:
		_text(x+39, y+23, _raid_role(m), 14, MU.TEXT_SUB)
	_text(x+76 if raid else x+41, y+23, str(m.name), 16, MU.GOLD_HI if lead else MU.TEXT_MAIN, w-210 if raid else w-175)
	_text(x+w-128, y+23, "Lv. %d" % m.level, 14, MU.TEXT_SUB)
	_text(x+w-62, y+23, "队长" if lead else ("已确认" if ready else ("待确认" if state.phase == "check" else "队员")), 15, ink)

func _couple_lobby(clock: String) -> void:
	var members: Array = state.get("members", [])
	_text(25, 40, "夫妻副本", 26, MU.GOLD_HI, -1, true)
	_text(168, 38, "同心试炼    /    %d 波    /    %s" % [state.waves, clock], 17, MU.TEXT_SUB)
	panel.draw_rect(Rect2(24, 57, 512, 1), Color("806336"))
	for i in 2:
		panel.draw_arc(Vector2(56 + i*20, 91), 16, 0, TAU, 48, MU.GOLD_HI if not i else Color("e99486"), 2, true)
	_text(110, 99, str(state.loot), 23, MU.GOLD_HI, 200, true)
	_text(326, 97, "每周一 00:00 重置", 16, MU.TEXT_SUB)
	for i in 2:
		_slot(members, i, 24, 125 + i*42, 512)
	_text(25, 233, "首领   ·   " + str(state.boss), 17, MU.GOLD_HI, 246)
	_score_hint(278, 233, 256)
	var hint := str(state.get("msg", ""))
	_text(25, 268, hint if hint else "双方在线通关共享亲密度。每周一次，失败不扣次数。", 16, MU.TEXT_WARN if hint else MU.TEXT_MAIN, 510)
	if state.phase == "lobby":
		_text(25, 316, "仅限伴侣  ·  双人同图组队", 16, MU.TEXT_SUB)

# Live server roles take precedence over the class fallback for old packets.
func _raid_role(member: Dictionary) -> String:
	if member.has("role"):
		return {"tank":"坦克", "healer":"治疗", "dps":"输出"}.get(member.role, "未知")
	match int(member.get("class", 0)):
		1, 4: return "坦克"
		2, 5, 7, 8: return "输出"
		3, 6: return "治疗"
	return "未知"

func _missing_roles(members: Array, checking: bool) -> Array:
	var needs := ["坦克", "治疗", "输出"]
	for m in members:
		if not checking or m.get("leader", false) or m.get("ready", false):
			needs.erase(_raid_role(m))
	return needs

func _over_cap(members: Array, checking: bool) -> bool:
	var roles := []
	for m in members:
		if not checking or m.get("leader", false) or m.get("ready", false):
			roles.append(_raid_role(m))
	return roles.count("坦克") > 2 or roles.count("治疗") > 2 or "未知" in roles

func _raid_needs(members: Array, checking: bool) -> String:
	if _over_cap(members, checking): return "职责异常 · 坦克、治疗各限 1–2 人"
	var needs := _missing_roles(members, checking)
	return "坦克、治疗、输出齐备" if needs.is_empty() else "缺少：" + "、".join(needs)

func _raid_tip(members: Array, checking: bool) -> String:
	var hint := str(state.get("msg", ""))
	if not hint.is_empty(): return hint
	if state.get("locked", false): return "暂不可报名，请重新查看本周进度。"
	if checking:
		if state.get("leader", false):
			var missing := _missing_roles(members, true)
			for m in members:
				if _raid_role(m) in missing:
					return "可等%s「%s」确认再出发。关闭窗口将取消全队集结。" % [_raid_role(m), str(m.name).left(8)]
			return "仅你和已确认队员出发。关闭窗口将取消全队集结。"
		if state.get("ready", false):
			return "已报名，等待队长出发。关闭窗口将撤回报名。"
		return "请到队长所在地图确认报名，未确认将不会随队出发。"
	if members.size() < 4:
		return "点「找队伍」招募或加入团队，凑齐 4–10 人后到队长所在地图。"
	if state.get("leader", false):
		return "召集队员到同一地图，发起集结后 60 秒内确认出发。坦克、治疗各 1–2 人。"
	return "前往队长所在地图，等队长集结后在 60 秒内确认报名。"

func _raid_lobby(clock: String) -> void:
	var members: Array = state.get("members", [])
	var checking: bool = state.phase == "check"
	var count := _signed_up(members) if checking else members.size()
	_text(24, 39, "团本确认" if checking else "团本报名", 25, MU.GOLD_HI, -1, true)
	_text(150, 37, "%s   /   %d 阶段   /   限时 %s" % [state.boss, int(state.get("waves", 3)), clock], 17, MU.TEXT_MAIN, 316)
	if checking:
		var badge := "你是队长" if state.get("leader", false) else ("已报名" if state.get("ready", false) else "待你确认")
		_text(488, 37, badge, 17, MU.GOLD_HI)
	panel.draw_rect(Rect2(24, 55, 596, 1), Color("806336"))
	panel.draw_rect(Rect2(24, 59, 294, 49), Color("332716"))
	panel.draw_rect(Rect2(326, 59, 294, 49), Color("1b2627"))
	_text(36, 78, "个人邮件   /   另掷点分配一件", 15, MU.TEXT_SUB)
	_text(36, 100, str(state.get("loot", "以通关邮件为准")), 17, MU.GOLD_HI, 270)
	_text(338, 78, "每周通关一次   ·   失败不扣次数", 15, MU.TEXT_SUB)
	var lockouts: Array = state.get("lockouts", [])
	if lockouts.is_empty():
		_text(338, 100, "北京时间   周一 00:00 重置", 17, MU.TEXT_MAIN)
	else:
		var locked_names: Array[String] = []
		for lockout in lockouts:
			locked_names.append(str(lockout.get("boss", "首领")))
		_text(338, 100, "已清：" + ", ".join(locked_names), 16, MU.TEXT_WARN, 274)
	for i in 10:
		_slot(members, i, 24 + (i / 5) * 302, 110 + (i % 5) * 29, 294)
	var ink := MU.TEXT_WARN if count < 4 else MU.TEXT_OK
	for i in 10:
		panel.draw_rect(Rect2(25 + i*12, 265, 9, 9), ink if i < count else Color("514432"))
	var gap := "还差 %d 人" % (4 - count) if count < 4 else "人数达标"
	_text(150, 276, "%s %d/10 · %s" % ["已报名" if checking else "在队", count, gap], 16, ink)
	_text(338, 276, _raid_needs(members, checking), 16, MU.TEXT_MAIN)
	if checking:
		var tint := MU.TEXT_WARN if check_left <= 10 else MU.GOLD_HI
		_text(25, 338, "%02d 秒后取消集结" % check_left, 16, tint)
		panel.draw_rect(Rect2(25, 347, 148, 3), Color("453929"))
		panel.draw_rect(Rect2(25, 347, 148 * check_left / 60.0, 3), tint)
		_text(203, 338, "同图出发 · 转阶段复活", 15, MU.TEXT_SUB)
	var warning := bool(state.get("locked", false)) or not str(state.get("msg", "")).is_empty()
	_text(25, 300, _raid_tip(members, checking), 16, MU.TEXT_WARN if warning else MU.TEXT_SUB, 590)
