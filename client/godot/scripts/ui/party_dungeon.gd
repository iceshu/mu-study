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
var mode := Button.new()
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
	for b in [primary, mode, speed, season, finder, close]:
		panel.add_child(b)
		PanelSkin.chip(b, b == primary)
		b.add_theme_font_override("font", MU.body_font())
		b.add_theme_font_size_override("font_size", 17)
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
	visible = phase in ["lobby", "check", "run", "result"] and not (phase == "check" and int(data.check) == dismissed)
	if not visible: return
	shade.visible = phase in ["lobby", "check"]
	close.visible = phase != "run"
	primary.visible = phase != "result"
	primary.disabled = false
	var raid := bool(data.get("raid", false))
	mode.visible = phase == "lobby" and not data.get("couple", false)
	finder.visible = mode.visible
	finder.position = Vector2(486 if raid else 296, 8)
	season.visible = mode.visible and raid
	speed.visible = mode.visible and not raid
	speed.text = "副本竞速"
	mode.text = "普通副本" if raid else "团队副本 · 4–8 人"
	mode.position = Vector2(24, 288)
	mode.size = Vector2(182, 44)
	if phase == "run":
		panel.size = Vector2(336, 58)
		primary.position = Vector2(258, 7)
		primary.size = Vector2(68, 44)
		primary.text = "退出"
		action = "leave"
	elif phase == "result":
		panel.size = Vector2(492, 62)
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
			var count := _signed_up(members) if raid else members.filter(func(m): return m.get("ready", false)).size() + 1
			primary.disabled = count < 4 if raid else (count < 2 or count > 5)
		else:
			action = "decline" if ready else "confirm"
			primary.text = "取消确认" if ready else "确认参加 · " + cost
		if raid:
			if phase == "lobby" and members.size() < 4:
				primary.text = "还需 %d 人组队" % (4 - members.size()) if not members.is_empty() else "请先找队伍"
			elif phase == "check":
				if leader:
					var signed := _signed_up(members)
					primary.text = "%d 人出发 · %s" % [signed, cost] if signed >= 4 else "还差 %d 人确认" % (4 - signed)
				else:
					primary.text = "撤回报名" if ready else "确认报名 · " + cost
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
	if not shade.visible:
		panel.draw_style_box(PanelSkin.frame(), rect)
		if state.get("phase") == "result":
			if state.get("regroup", false):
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
			_text(80, 47, "观战 · 转阶段复活" if state.dead else "击败首领的所有形态", 14, MU.TEXT_SUB)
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
	if state.phase == "check" and not state.get("raid", false):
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
	_text(24, 39, "组队副本", 26, MU.GOLD_HI, -1, true)
	_text(153, 37, "%d 波   /   %s" % [state.waves, clock], 16, MU.TEXT_SUB)
	var loot := str(state.get("loot", ""))
	_text(365, 37, "战利品 · " + loot if not loot.is_empty() else "战利品 · 每人一份", 15, MU.GOLD_HI, 168)
	Affix.draw_strip(panel, state, 57)
	var members: Array = state.get("members", [])
	# Make the ordinary entry decision explicit: players should not have to infer
	# readiness from the member rows or from a disabled button alone.
	if state.get("phase") == "lobby":
		_draw_entry_checklist(members)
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
	var hint := str(state.get("msg", ""))
	_text(25, 271, hint if hint else "2–5 人出发 · 清波复活 · 通关经验、金币和物品每人一份", 16, MU.TEXT_WARN if hint else MU.TEXT_SUB, 510)
	_text(25, 300, "战利品预览：" + (loot if not loot.is_empty() else "通关后按队伍规则结算"), 15, MU.TEXT_MAIN, 510)
	_text(212, 316, "免费 %d 次" % state.free, 15, MU.GOLD_HI)

func _draw_entry_checklist(members: Array) -> void:
	var count := members.size()
	var enough := count >= 2 and count <= 5
	var level := int(GameApp.level)
	var min_level := int(state.get("minLevel", 30))
	var level_ok := level >= min_level
	var fee := int(state.get("fee", 0))
	var free := int(state.get("free", 0))
	var paid := fee == 0 or free > 0
	var checks := [
		["队伍", "%d/2–5 人" % count, enough],
		["等级", "Lv.%d / %d" % [level, min_level], level_ok],
		["费用", "免费次数" if free > 0 else ("免费" if fee == 0 else "%d 金币" % fee), paid]
	]
	panel.draw_rect(Rect2(22, 238, 516, 35), Color("211b16"))
	panel.draw_rect(Rect2(22, 238, 516, 35), MU.GOLD_DIM, false, 1)
	_text(32, 260, "入场清单", 15, MU.GOLD_HI, -1, true)
	for i in checks.size():
		var x := 130 + i * 136
		var ok: bool = checks[i][2]
		panel.draw_circle(Vector2(x, 254), 6, MU.TEXT_OK if ok else MU.TEXT_WARN)
		_text(x + 12, 251, str(checks[i][0]), 13, MU.TEXT_SUB)
		_text(x + 12, 266, str(checks[i][1]), 13, MU.TEXT_OK if ok else MU.TEXT_WARN)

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
	var row := Rect2(x, y, w, 35)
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
	_text(25, 233, "首领   ·   " + str(state.boss), 17, MU.GOLD_HI, 500)
	var hint := str(state.get("msg", ""))
	_text(25, 268, hint if hint else "双方在线通关共享亲密度。每周一次，失败不扣次数。", 16, MU.TEXT_WARN if hint else MU.TEXT_MAIN, 510)
	if state.phase == "lobby":
		_text(25, 316, "仅限伴侣  ·  双人同图组队", 16, MU.TEXT_SUB)

# Suggested coverage only: the server checks headcount, not professions.
func _raid_role(member: Dictionary) -> String:
	match int(member.get("class", 0)):
		1, 4, 7, 8: return "前排"
		2, 5: return "法攻"
		3, 6: return "治疗"
	return "未知"

func _raid_needs(members: Array, checking: bool) -> String:
	var needs := ["前排", "治疗", "法攻"]
	for m in members:
		if not checking or m.get("leader", false) or m.get("ready", false):
			needs.erase(_raid_role(m))
	return "前排、治疗、法攻齐备" if needs.is_empty() else "建议补充：" + "、".join(needs)

func _raid_lobby(clock: String) -> void:
	var members: Array = state.get("members", [])
	var checking: bool = state.phase == "check"
	var count := _signed_up(members) if checking else members.size()
	_text(24, 39, "团本确认" if checking else "团本报名", 25, MU.GOLD_HI, -1, true)
	_text(150, 37, "%s   /   %d 阶段   /   %s" % [state.boss, int(state.get("waves", 3)), clock], 17, MU.TEXT_MAIN, 316)
	if checking:
		var badge := "你是队长" if state.get("leader", false) else ("已报名" if state.get("ready", false) else "待你确认")
		_text(488, 37, badge, 17, MU.GOLD_HI)
	panel.draw_rect(Rect2(24, 55, 596, 1), Color("806336"))
	_text(25, 79, "通关邮件 / 每人   ·   " + str(state.loot), 16, MU.GOLD_HI, 388)
	_text(419, 79, "每周一次 · 周一 00:00 重置", 15, MU.TEXT_SUB)
	for i in 8:
		_slot(members, i, 24 + (i / 4) * 302, 91 + (i % 4) * 40, 294)
	var ink := MU.TEXT_WARN if count < 4 else MU.TEXT_OK
	for i in 8:
		panel.draw_rect(Rect2(25 + i*14, 259, 11, 9), ink if i < count else Color("514432"))
	_text(150, 270, "%s %d/8 · 至少 4 人" % ["已报名" if checking else "在队", count], 16, ink)
	_text(365, 270, _raid_needs(members, checking), 16, MU.TEXT_MAIN)
	var hint := str(state.get("msg", ""))
	var tip := "4–8 人同图 · 队长集结后，队员确认报名 · 失败不扣次数"
	if checking:
		if state.get("leader", false):
			tip = "仅你和已确认队员出发。关闭窗口将取消全队集结。"
		elif state.get("ready", false):
			tip = "已报名，等待队长出发。关闭窗口将撤回报名。"
		else:
			tip = "请到队长所在地图确认报名，未确认将不会随队出发。"
		var tint := MU.TEXT_WARN if check_left <= 10 else MU.GOLD_HI
		_text(25, 338, "%02d 秒后取消集结" % check_left, 16, tint)
		panel.draw_rect(Rect2(25, 347, 148, 3), Color("453929"))
		panel.draw_rect(Rect2(25, 347, 148 * check_left / 60.0, 3), tint)
		_text(203, 338, "同图出发 · 转阶段复活", 15, MU.TEXT_SUB)
	_text(25, 296, hint if hint else tip, 16, MU.TEXT_WARN if hint else MU.TEXT_SUB, 590)
