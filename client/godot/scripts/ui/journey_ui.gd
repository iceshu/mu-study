extends Control

signal travel(step: int)
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const GOLD := Color("ffcf73")
const PAPER := Color("f6ebd5")
const DIM := Color("bca990")
const JADE := Color("92dfbb")
const HINTS := ["寻路到南门，点选蜘蛛击败它", "从背包穿戴装备，初装不计", "在技能页学习非天生技能", "打开战盟查看信息，无需加入", "浏览交易行，无需购买", "挑战万魔塔，击败首层守卫"]
var panel := Control.new()
var tabs: Array[Button] = []
var actions: Array[Button] = []
var daily := false
var handbook := false
var route := false
var shortcuts: Array[Button] = []
var catch_up: Button
var preview: Button
const START := 6
const GEAR := 7
const MENTOR := 8
const DAILY := 9
const WEEK := 10

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 24
	var shade := ColorRect.new()
	shade.color = MuTheme.PANEL_SHADE
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	shade.gui_input.connect(func(event):
		if PanelSkin.outside_press(panel, event): queue_free())
	add_child(panel)
	panel.size = Vector2(792, 370)
	panel.draw.connect(_paint)
	var close := _button(734, 7, 44, "✕")
	MuTheme.apply_close_button(close)
	close.pressed.connect(queue_free)
	tabs.append(_button(20, 10, 132, "回归礼包"))
	tabs.append(_button(158, 10, 132, "新手引导"))
	tabs.append(_button(296, 10, 132, "初行手册"))
	tabs.append(_button(434, 10, 132, "追赶路线"))
	for i in 4: tabs[i].pressed.connect(_select.bind(i))
	for i in 4:
		var shortcut := _button(624, 79 + i * 72, 130, "")
		shortcut.pressed.connect(_shortcut.bind(i))
		shortcuts.append(shortcut)
	catch_up = _button(620, 65, 144, "前往日常")
	catch_up.pressed.connect(_leave.bind(DAILY))
	preview = _button(620, 319, 144, "查看引导")
	preview.pressed.connect(_select.bind(1))
	for i in 7:
		var b := _button(0, 0, 88, "")
		b.pressed.connect(_act.bind(i))
		actions.append(b)
	resized.connect(_fit)
	_fit()
	GameApp.journey_changed.connect(_refresh)
	GameApp.sevenday_changed.connect(_refresh)
	_select(0 if int(GameApp.journey.get("day", 0)) > 0 else (2 if GameApp.level <= 5 else 1))
	GameApp.quest_state.changed.connect(_refresh)
	GameApp.journey_action()

func _fit() -> void:
	var fit := minf(1.0, minf((size.x - 16) / panel.size.x, (size.y - 12) / panel.size.y))
	panel.scale = Vector2.ONE * fit
	panel.position = ((size - panel.size * fit) * 0.5).floor()

func _button(x: int, y: int, w: int, title: String) -> Button:
	var b := Button.new()
	panel.add_child(b)
	PanelSkin.chip(b)
	b.add_theme_font_override("font", MuTheme.body_font())
	b.add_theme_font_size_override("font_size", 16)
	b.text = title
	b.position = Vector2(x, y)
	b.size = Vector2(w, 44)
	return b

func show_handbook() -> void:
	_select(2)

func _select(index: int) -> void:
	daily = index == 0
	handbook = index == 2
	route = index == 3
	_refresh()
	if route: GameApp.sevenday_action()

func _refresh() -> void:
	var s := GameApp.journey
	var rows: Array = s.get("daily" if daily else "guide", [])
	PanelSkin.chip(tabs[0], daily)
	PanelSkin.chip(tabs[1], not daily and not handbook and not route)
	PanelSkin.chip(tabs[2], handbook)
	PanelSkin.chip(tabs[3], route)
	catch_up.visible = daily and int(s.get("day", 0)) > 0
	preview.visible = catch_up.visible
	var labels := ["查看装备", "查看奖励" if GameApp.quest_state.is_finished(1) else "任务寻路", "打开背包", "前往师徒堂"]
	if route: labels = ["查看礼包", "查看引导", "七日目标", "打开日常"]
	for i in shortcuts.size():
		shortcuts[i].visible = handbook or route
		shortcuts[i].text = labels[i]
	for i in actions.size():
		var b := actions[i]
		b.visible = not handbook and not route and i < rows.size()
		if not b.visible: continue
		var r: Dictionary = rows[i]
		b.position = Vector2(25 + i * 109, 264) if daily else Vector2(656, 66 + i * 48)
		b.size = Vector2(88 if daily else 106, 44)
		PanelSkin.chip(b, r.ready)
		b.disabled = r.claimed or (not r.ready and (daily or s.level < r.level))
		b.add_theme_color_override("font_disabled_color", JADE if r.claimed else DIM)
		if r.claimed: b.text = "已领取"
		elif r.ready: b.text = "领取"
		elif daily: b.text = "已错过" if s.day > i + 1 else ("明日开放" if s.day and s.day == i else "未开放")
		elif b.disabled: b.text = "差 %d 级" % (int(r.level) - int(s.level))
		else: b.text = "自动寻路" if i == 0 else "前往"
	panel.queue_redraw()

func _leave(destination: int) -> void:
	queue_free()
	travel.emit(destination)

func _shortcut(i: int) -> void:
	if route:
		if i < 2: _select(i)
		else: _leave(WEEK if i == 2 else DAILY)
	elif i == 1 and GameApp.quest_state.is_finished(1):
		_select(1)
	else:
		_leave([GEAR, START, 1, MENTOR][i])

func _act(i: int) -> void:
	if actions[i].disabled: return
	if not daily and not GameApp.journey.guide[i].ready:
		_leave(i)
	else:
		GameApp.journey_action("daily" if daily else "guide", i + 1)

func _text(x: int, y: int, value: String, color := PAPER, px := 16) -> void:
	panel.draw_string(MuTheme.body_font(), Vector2(x, y), value, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)

func _paint_handbook() -> void:
	var quests: QuestState = GameApp.quest_state
	var pack := quests.rewards_text(100).replace("\n", "  ·  ")
	var hunt := "先找酒吧老板接任务，再去南门打蜘蛛；完成后回酒吧交付。"
	if quests.is_finished(1):
		hunt = "蜘蛛任务已交付。切到新手引导，领取已达成的目标奖励。"
	elif quests.quests.has(1):
		var kills := quests.total(1)
		hunt = "蜘蛛 %d / %d  ·  %s" % [kills.x, kills.y, "回酒吧交任务" if quests.complete_reason(1).is_empty() else "到南门点选蜘蛛攻击"]
	var titles := ["启程补给", "南门的蜘蛛", "穿戴练习", "寻找师父"]
	var supply := "已完成移动补给：" if quests.is_finished(100) else "首次移动自动获得："
	var tips := [
		"初装已穿戴。" + supply + (pack if pack else "等待同步"),
		hunt,
		"短剑不合职业或属性？可在装备页卸下原装备，再从背包穿回。",
		"在师徒堂匹配在线师父，确认后发送邀请。同图组队享经验加成。"
	]
	_text(583, 39, "勇者大陆", GOLD, 17)
	for i in 4:
		var y := 68 + i * 72
		_card(Rect2(19, y, 753, 66), i == 1 and not quests.is_finished(1))
		_text(34, y + 26, "0%d    %s" % [i + 1, titles[i]], GOLD, 18)
		_text(34, y + 51, tips[i], PAPER, 16)

func _gift_preview(s: Dictionary) -> String:
	var day := int(s.day)
	if not day: return "礼包未开启，可直接从新手引导开始。"
	var today: Dictionary = s.daily[day - 1]
	var status := "已领" if today.claimed else ("可领" if today.ready else "待更新")
	var next: String = "最后一天" if day == s.daily.size() else "明日 %d 金币" % s.daily[day].gold
	return "今日%s %d 金币   ·   %s" % [status, today.gold, next]

func _gift_progress(s: Dictionary) -> String:
	var claimed := 0
	var missed := 0
	for i in int(s.day):
		if s.daily[i].claimed: claimed += 1
		elif i + 1 < s.day: missed += 1
	return "已领 %d / 7   ·   错过 %d 天" % [claimed, missed]

func _guide_tip() -> String:
	var s := GameApp.journey
	var goals: Array = s.get("guide", [])
	if goals.is_empty(): return "等待引导同步"
	for goal in goals:
		if goal.ready: return "%s已达成，领取 %d 金币。" % [goal.name, goal.gold]
	for i in goals.size():
		var goal: Dictionary = goals[i]
		if goal.claimed: continue
		if s.level < goal.level: return "先做日常升级，Lv.%d 解锁「%s」。" % [goal.level, goal.name]
		return "%s：%s。" % [goal.name, HINTS[i]]
	return "引导奖励已领完，继续完成七日目标。"

func _paint_route() -> void:
	var s := GameApp.journey
	var gift := "等待礼包同步" if s.is_empty() else _gift_preview(s)
	var gift_ready := int(s.get("day", 0)) > 0 and bool(s.daily[int(s.day) - 1].ready)
	if s.get("day", 0): gift += "   ·   过期不补"
	var guide_gold := 0
	for goal in s.get("guide", []):
		if goal.ready: guide_gold += int(goal.gold)
	var ready_gold := guide_gold
	if gift_ready: ready_gold += int(s.daily[int(s.day) - 1].gold)
	if ready_gold:
		_text(574, 29, "礼包与引导可领", DIM, 13)
		_text(574, 49, "%d 金币" % ready_gold, GOLD, 16)
	var week := "领齐当天四项目标再领当日奖，往日奖励可补领。"
	var rows: Array = GameApp.sevenday.get("rows", [])
	for r in rows:
		if not r.claimed and int(r.id) <= 28 and int(r.day) <= int(GameApp.sevenday.day):
			week = "第 %d 天 · %s（%d / %d），往日奖励可补领。" % [r.day, r.name, r.count, r.goal]
			break
	for r in rows:
		if r.ready:
			week = "第 %d 天有奖励可领，往日奖励也能补领。" % r.day
			break
	if rows.size() == 36 and rows.back().claimed: week = "七日大奖已领取！继续做日常积累资源。"
	var tips := [gift, _guide_tip(), week, "查看日常任务，优先完成接近达标的项目。"]
	var titles := ["确认回归奖励", "补齐成长目标", "检查首周进度", "继续今日冒险"]
	for i in 4:
		var y := 68 + i * 72
		_card(Rect2(19, y, 753, 66), (i == 0 and gift_ready) or (i == 1 and guide_gold > 0))
		_text(34, y + 26, "0%d    %s" % [i + 1, titles[i]], GOLD, 18)
		_text(34, y + 51, tips[i])

func _paint() -> void:
	PanelSkin.draw_window(panel, Rect2(Vector2.ZERO, panel.size))
	MuTheme.draw_gold_corners(panel, Rect2(Vector2(5, 5), panel.size - Vector2(10, 10)))
	var s := GameApp.journey
	if route:
		_paint_route()
		return
	if handbook:
		_paint_handbook()
		return
	if s.is_empty():
		_text(320, 190, "等待服务器同步", DIM)
		return
	var msg := str(s.get("msg", ""))
	if not daily:
		var count := 0
		for i in s.guide.size():
			var r: Dictionary = s.guide[i]
			if r.claimed: count += 1
			var y: int = 66 + i * 48
			_card(Rect2(19, y, 753, 44), r.ready)
			_text(31, y + 28, "Lv.%02d" % r.level, GOLD)
			_text(99, y + 28, r.name, JADE if r.claimed else PAPER, 17)
			var hint: String = HINTS[i]
			if r.ready: hint = "已达成 · 点击领取奖励"
			elif r.claimed: hint = "奖励已领取"
			elif s.level < r.level: hint = "Lv.%d 可领 · %s" % [r.level, HINTS[i]]
			_text(228, y + 28, hint, JADE if r.ready else DIM, 15)
			_text(540, y + 28, "%d 金币" % r.gold, GOLD)
		_text(574, 38, msg if msg else "已领取 %d / 6" % count, GOLD, 14)
		return
	_text(574, 38, msg if msg else ("欢迎归来，勇士！" if s.day else "回归活动未开启"), GOLD, 14)
	if s.day:
		_text(24, 82, "成长经验 +%d%%" % s.expPct, JADE, 18)
		_text(24, 106, _gift_progress(s), DIM, 14)
		_text(202, 82, _gift_preview(s), GOLD, 18)
		_text(26, 345, "追赶预览", GOLD)
		_text(116, 345, _guide_tip(), PAPER)
		var end := Time.get_datetime_dict_from_unix_time(int(s.start) + int(s.day) * 86400 + 8 * 3600)
		var cutoff := "%02d/%02d %02d:%02d" % [end.month, end.day, end.hour, end.minute]
		_text(202, 106, "北京时间 %s %s · 逾期不补领" % [cutoff, "活动结束" if s.day == 7 else "更新"], DIM, 15)
	else:
		_text(24, 95, "离线满 %d 天后登录开启七日礼包，每 %d 天可开启一次。" % [s.offlineDays, s.cooldownDays], DIM)
	for i in s.daily.size():
		var r: Dictionary = s.daily[i]
		var x: int = 69 + i * 109
		_card(Rect2(x - 51, 120, 102, 196), i + 1 == s.day)
		_text(x - 31, 149, "第 %d 天" % (i + 1), GOLD if i + 1 == s.day else PAPER, 18)
		_coins(x, 198, 5 if i == 6 else 3)
		_text(x - 36, 248, "%d 金币" % r.gold, JADE if r.claimed else GOLD, 15)

func _card(rect: Rect2, active: bool) -> void:
	panel.draw_rect(rect, Color("392c19") if active else Color("201c18"))
	panel.draw_rect(rect, GOLD if active else Color("58432a"), false, 1)

func _coins(x: int, y: int, count: int) -> void:
	for i in count:
		panel.draw_set_transform(Vector2(x - 5, y + 12 - i * 6), 0, Vector2(1, 0.43))
		panel.draw_circle(Vector2(0, 9), 22, Color("aa621d"))
		panel.draw_circle(Vector2.ZERO, 22, GOLD)
		panel.draw_circle(Vector2.ZERO, 18, Color("e29a31"))
	panel.draw_set_transform(Vector2(x + 12, y), 0.25)
	panel.draw_circle(Vector2.ZERO, 20, Color("ffdc83"))
	panel.draw_circle(Vector2.ZERO, 17, Color("bc721a"))
	panel.draw_circle(Vector2.ZERO, 15, Color("edaa36"))
	panel.draw_colored_polygon(PackedVector2Array([Vector2(0,-12),Vector2(7,0),Vector2(0,12),Vector2(-7,0)]), Color("fff1ac"))
	panel.draw_set_transform(Vector2.ZERO)
