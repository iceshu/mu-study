extends Control

const MuTheme = preload("res://scripts/ui/mu_theme.gd")
const Style = preload("res://scripts/ui/hud_panel_style.gd")
const DESIGN := Vector2(800, 368)
const GOLD := MuTheme.TEXT_GOLD
const MAIN := MuTheme.TEXT_MAIN
const OK_COLOR := MuTheme.TEXT_OK
const MUTED := MuTheme.TEXT_MUTED
const SHORTCUTS := [
	["Chain", "任务链", preload("res://scripts/ui/chain_ui.gd")],
	["Bounty", "悬赏", preload("res://scripts/ui/bounty_ui.gd")],
	["Sweep", "扫荡", preload("res://scripts/ui/sweep_ui.gd")],
	["Quiz", "答题", preload("res://scripts/ui/quiz_ui.gd")],
	["WeeklyAct", "宴席", preload("res://scripts/ui/weeklyact_ui.gd")],
	["Contest", "周赛", preload("res://scripts/ui/contest_ui.gd")],
	["WorldRaid", "团本", preload("res://scripts/ui/worldraid_ui.gd")],
	["SeasonBoss", "首领", preload("res://scripts/ui/seasonboss_ui.gd")],
	["DuelSeason", "切磋", preload("res://scripts/ui/countseason_ui.gd")],
	["TreasureSeason", "寻宝", preload("res://scripts/ui/countseason_ui.gd")],
	["Caravan", "商队", preload("res://scripts/ui/caravan_ui.gd")],
	["Heist", "金库", preload("res://scripts/ui/heist_ui.gd")],
	["Farm", "种植", preload("res://scripts/ui/farm_ui.gd")],
	["Fishing", "钓鱼", preload("res://scripts/ui/fishing_ui.gd")],
	["Mining", "挖矿", preload("res://scripts/ui/mining_ui.gd")],
	["Craft", "锻造", preload("res://scripts/ui/craft_ui.gd")],
	["Dice", "骰子", preload("res://scripts/ui/dice_ui.gd")],
	["Wheel", "转盘", preload("res://scripts/ui/wheel_ui.gd")],
	["Blessing", "祝福", preload("res://scripts/ui/blessing_ui.gd")],
	["Totem", "图腾", preload("res://scripts/ui/totem_ui.gd")],
	["Runeword", "符语", preload("res://scripts/ui/runeword_ui.gd")],
	["Artifact", "神器", preload("res://scripts/ui/artifact_ui.gd")],
]
var panel := Control.new()
var activities := false
var circuit := false
var clock: Label
var last_second := -1

func _ready() -> void:
	name = "DailyUI"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = MuTheme.PANEL_SHADE
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	shade.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			queue_free())
	panel.mouse_filter = MOUSE_FILTER_STOP
	panel.size = DESIGN
	panel.draw.connect(_draw_panel)
	add_child(panel)
	resized.connect(_fit)
	GameApp.daily_changed.connect(refresh)
	_fit()
	refresh()

func _fit() -> void:
	var factor := minf(1.38, minf((size.x - 16) / DESIGN.x, (size.y - 16) / DESIGN.y))
	panel.scale = Vector2.ONE * factor
	panel.position = (size - DESIGN * factor) * 0.5

func _draw_panel() -> void:
	MuTheme.draw_panel(panel, Rect2(Vector2.ZERO, DESIGN))
	MuTheme.draw_title(panel, Vector2(28, 34), "活动大厅" if activities else ("轮值挑战" if circuit else "每日清单"), 130, 23)
	var s: Dictionary = GameApp.daily_state
	if activities or s.is_empty(): return
	panel.draw_rect(Rect2(13, 49, 774, 307), Color("101928ed"))
	if circuit:
		for i in 3:
			var stage: Dictionary = s.circuit.rush[i]
			var tint := OK_COLOR if stage.claimed else (GOLD if stage.done or i == 0 or s.circuit.rush[i-1].done else MUTED)
			var x := 24 + i * 253
			panel.draw_rect(Rect2(x, 184, 245, 154), Color(tint, 0.09))
			panel.draw_rect(Rect2(x, 184, 245, 3), tint)
		panel.draw_rect(Rect2(24, 60, 751, 76), Color(GOLD, 0.09))
		return
	for i in range(s.tasks.size()):
		var t: Dictionary = s.tasks[i]
		var y := 50 + i * 46
		var tint := OK_COLOR if t.claimed else (GOLD if t.count >= t.target else MUTED)
		panel.draw_rect(Rect2(20, y, 439, 44), Color(tint, 0.085))
		panel.draw_rect(Rect2(20, y + 4, 3, 36), tint)
		MuTheme.draw_bar(panel, Rect2(240, y + 29, 61, 7), float(t.count) / t.target, "xp")
	panel.draw_line(Vector2(468, 54), Vector2(468, 275), Color(GOLD, 0.35))
	panel.draw_line(Vector2(20, 282), Vector2(780, 282), Color(GOLD, 0.35))
	MuTheme.draw_bar(panel, Rect2(602, 55, 174, 12), float(s.points) / 100.0, "xp")

func _label(text: String, rect: Rect2, color: Color, px := 15) -> Label:
	var label := Label.new()
	label.text = text
	label.position = rect.position
	label.size = rect.size
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = MOUSE_FILTER_IGNORE
	panel.add_child(label)
	return label

func _button(kind: String, id: int, text: String, rect: Rect2, ready_now: bool, done: bool) -> void:
	var b := Button.new()
	b.name = "%s_%d" % [kind, id]
	b.text = text
	b.disabled = not ready_now
	b.focus_mode = FOCUS_NONE
	b.add_theme_font_size_override("font_size", 16 if kind == "all" else 14)
	b.add_theme_color_override("font_disabled_color", OK_COLOR if done else MUTED)
	b.add_theme_color_override("font_color", GOLD)
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(5)
	box.set_border_width_all(1)
	box.bg_color = Color("84391a") if ready_now else Color("153331" if done else "172239")
	box.border_color = Color("e2b262") if ready_now else Color("496561" if done else "414967")
	for state in ["disabled", "normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(state, box)
	b.position = rect.position
	b.size = rect.size
	b.pressed.connect(func():
		b.disabled = true
		GameApp.claim_daily(kind, id))
	panel.add_child(b)

func _chip(key: String, title: String, rect: Rect2, action: Callable) -> Button:
	var b := Button.new()
	b.name = key
	b.text = title
	Style.chip(b, true)
	b.position = rect.position
	b.size = rect.size
	b.pressed.connect(action)
	panel.add_child(b)
	return b

func _open(script: Script, key: String) -> void:
	var ui = script.new()
	if key == "DuelSeason": ui.kind = ui.Kind.DUEL
	panel.hide()
	ui.tree_exiting.connect(panel.show)
	add_child(ui)

func open_chain() -> void:
	_open(preload("res://scripts/ui/chain_ui.gd"), "Chain")

func _switch_page() -> void:
	circuit = false
	activities = not activities
	refresh()

func _process(_delta: float) -> void:
	if not clock: return
	var seconds := maxi(0, ceili((GameApp.daily_reset_ms - Time.get_ticks_msec()) / 1000.0))
	if seconds == last_second: return
	last_second = seconds
	clock.text = "距北京零点刷新  %02d:%02d:%02d" % [seconds / 3600, seconds / 60 % 60, seconds % 60] if seconds else "等待服务器刷新…"

func refresh() -> void:
	clock = null
	for child in panel.get_children():
		panel.remove_child(child)
		child.queue_free()
	panel.queue_redraw()
	_chip("Close", "✕", Rect2(744, 5, 44, 44), queue_free)
	_chip("Activities", "返回清单" if activities else "更多活动", Rect2(618, 5, 118, 44), _switch_page)
	for i in SHORTCUTS.size():
		var entry: Array = SHORTCUTS[i]
		var rect := Rect2(28 + i % 6 * 125, 68 + i / 6 * 70, 117, 58)
		_chip(entry[0], entry[1], rect, _open.bind(entry[2], entry[0])).visible = activities
	var s: Dictionary = GameApp.daily_state
	if s.is_empty():
		if not activities: _label("连接服务器后查看日常任务", Rect2(302, 158, 240, 44), MAIN, 17)
		return
	clock = _label("", Rect2(367, 6, 242, 40), MAIN, 16)
	clock.name = "ResetClock"
	last_second = -1
	_process(0)
	if activities:
		if s.has("festival"):
			_chip("Festival", "连登 · 节日商店" + (" ◆" if not s.festival.claimed else ""), Rect2(528, 278, 242, 58), _open.bind(preload("res://scripts/ui/festival_ui.gd"), "Festival"))
		return
	if s.has("circuit"):
		_chip("Circuit", "返回清单" if circuit else "轮值副本 · 首领连战", Rect2(168, 5, 184, 44), func():
			circuit = not circuit
			refresh())
		if circuit:
			_challenges(s.circuit)
			return
	else:
		circuit = false
	var completed := 0
	var rewards := 0
	var projected := int(s.points)
	var preview_gold := 0
	var preview_exp := 0
	for i in range(s.tasks.size()):
		var t: Dictionary = s.tasks[i]
		var y := 50 + i * 46
		var complete: bool = t.count >= t.target
		if complete:
			completed += 1
			if not t.claimed:
				rewards += 1
				projected += int(t.points)
				preview_gold += int(t.gold)
				preview_exp += int(t.exp)
		_label(t.name, Rect2(32, y, 202, 23), MAIN, 12 if t.name.length() > 12 else 16)
		_label("金币 +%d    经验 +%d" % [t.gold, t.exp], Rect2(32, y + 22, 205, 20), MUTED, 13)
		_label("%d / %d" % [t.count, t.target], Rect2(234, y, 72, 26), OK_COLOR if complete else MAIN).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_label("+%d 活跃" % t.points, Rect2(310, y, 67, 44), MuTheme.TEXT_SUB, 14)
		var missing := maxi(0, int(t.target) - int(t.count))
		var task_text := "已领取" if t.claimed else ("领取" if complete else "还差 %d" % missing)
		_button("task", t.id, task_text, Rect2(378, y, 80, 44), complete and not t.claimed, t.claimed)
	if not s.has("circuit"):
		_label("任务完成  %d / %d" % [completed, s.tasks.size()], Rect2(166, 6, 170, 40), GOLD, 16)
	_label("活跃  %d / 100" % s.points, Rect2(481, 48, 120, 24), GOLD, 16)
	for i in range(s.chests.size()):
		var c: Dictionary = s.chests[i]
		var y := 74 + i * 45
		var unlocked: bool = s.points >= c.points
		var projected_unlocked: bool = projected >= c.points
		_label("%d 活跃宝箱   +%d 金币" % [c.points, c.gold], Rect2(481, y, 212, 22), MAIN)
		_label("%d%% 概率获得祝福宝石" % c.chance, Rect2(481, y + 22, 208, 22), MUTED, 13)
		if projected_unlocked and not c.claimed:
			rewards += 1
			preview_gold += int(c.gold)
		_button("chest", c.points, "已领取" if c.claimed else ("开宝箱" if unlocked else "差 %d 点" % (c.points - s.points)), Rect2(696, y, 82, 44), unlocked and not c.claimed, c.claimed)
	var full := s.has("circuit")
	var loot := 0
	if full:
		if not s.signed:
			rewards += 1
			preview_gold += int(s.signin[maxi(s.day, s.circuit.recover)-1])
		if s.has("monthsignin"):
			for tier in s.monthsignin.milestones:
				if not tier.claimed and tier.days <= s.monthsignin.days + int(not s.signed):
					rewards += 1
					preview_gold += int(tier.gold)
		for stage in s.circuit.rush:
			if stage.done and not stage.claimed:
				rewards += 1
				preview_gold += int(stage.gold)
		if s.circuit["clear"] and not s.circuit.claimed:
			rewards += 1
			loot = int(s.circuit.loot)
	var preview := "金币 +%d    经验 +%d" % [preview_gold, preview_exp]
	if loot: preview += "    祝福宝石 +%d" % loot
	_label(preview, Rect2(481, 209, 298, 23), OK_COLOR if rewards else MUTED, 13)
	var title := "一键领取全部" if full else "领取任务与宝箱"
	_button("collect" if full else "all", 0, title + "（%d）" % rewards if rewards else "暂无可领取奖励", Rect2(480, 234, 298, 44), rewards > 0, false)
	_calendar(s)

func _challenges(c: Dictionary) -> void:
	_label("今日首通   /   " + c.dungeon, Rect2(40, 65, 245, 33), GOLD, 20)
	_label("明日轮值   " + c.tomorrow, Rect2(40, 98, 240, 28), MAIN)
	_label("祝福宝石 ×%d   ·   周日双倍" % c.loot, Rect2(294, 68, 300, 30), OK_COLOR, 17)
	_label("恶魔广场需获得积分，其余副本需通关", Rect2(294, 99, 300, 24), MUTED, 14)
	_button("featured", 1, "已领取" if c.claimed else ("领取首通" if c.clear else "待挑战"), Rect2(625, 76, 132, 44), c.clear and not c.claimed, c.claimed)
	_label("每周首领连战", Rect2(25, 140, 180, 40), GOLD, 19)
	_label("按顺序在野外完成最后一击    ·    每周一 00:00 重置", Rect2(385, 140, 395, 40), MAIN, 15)
	for i in 3:
		var stage: Dictionary = c.rush[i]
		var x := 40 + i * 253
		var active: bool = i == 0 or c.rush[i-1].done
		_label("0%d    %s" % [i+1, stage.name], Rect2(x, 194, 200, 30), GOLD if active else MUTED, 19)
		_label(stage.site, Rect2(x, 225, 200, 25), MAIN, 16)
		_label("金币 +%d" % stage.gold, Rect2(x, 251, 200, 25), OK_COLOR)
		var title := "已领取" if stage.claimed else ("领取赏金" if stage.done else ("追猎中" if active else "等待前置击杀"))
		_button("rush", i+1, title, Rect2(x, 282, 212, 44), stage.done and not stage.claimed, stage.claimed)

func _calendar(s: Dictionary) -> void:
	var recover := int(s.get("circuit", {}).get("recover", 0))
	var streak := int(s.day) if s.signed else maxi(recover, s.day) - 1
	_label("七日签到   ·   已连签 %d 天" % streak, Rect2(22, 282, 225, 26), GOLD, 16).name = "Streak"
	var hint := "每周可续签一次 · 满七天重置" if s.has("circuit") else "断签或满七天后重新开始"
	if recover: hint = "昨日漏签 · 一键领取将使用免费续签"
	elif s.get("circuit", {}).get("freezeUsed", false): hint = "本周续签已用 · 周一恢复"
	_label(hint, Rect2(252, 282, 330, 26), OK_COLOR if recover else MUTED, 13)
	_label("%s    北京时间" % s.date, Rect2(598, 282, 183, 26), MUTED, 13)

	var step := 109
	if s.has("monthsignin"):
		step = 95
		_chip("MonthSignin", "月度签到", Rect2(687, 308, 91, 44), _open.bind(preload("res://scripts/ui/monthsignin_ui.gd"), "MonthSignin"))
	for i in range(7):
		var day := i + 1
		if day == recover:
			_button("recover", day, "免费续签\n+%d 金币" % s.signin[i], Rect2(22 + i * step, 308, step - 7, 44), true, false)
			continue
		var today: bool = day == s.day and not s.signed and not recover
		var title := "今日签到" if today else ("已签 %d" % day if day <= streak else "第 %d 天" % day)
		_button("signin", day, "%s\n+%d 金币" % [title, s.signin[i]], Rect2(22 + i * step, 308, step - 7, 44), today, day <= streak)
