extends Control

const MuTheme = preload("res://scripts/ui/mu_theme.gd")
const DESIGN := Vector2(800, 368)
const GOLD := MuTheme.TEXT_GOLD
const SOFT := MuTheme.TEXT_SUB
const MUTED := MuTheme.TEXT_MUTED
var panel := Control.new()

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
	if GameApp.daily_state.is_empty():
		return
	for i in range(5):
		panel.draw_rect(Rect2(18, 50 + i * 46, 442, 44), Color(0.05, 0.09, 0.16, 0.65 if i % 2 == 0 else 0.32))
	panel.draw_line(Vector2(469, 55), Vector2(469, 275), Color(SOFT, 0.4))
	panel.draw_line(Vector2(20, 282), Vector2(780, 282), Color(SOFT, 0.4))
	MuTheme.draw_bar(panel, Rect2(457, 290, 120, 11), minf(1.0, float(GameApp.daily_state.points) / 100.0), "xp")

func _label(text: String, rect: Rect2, color: Color, px: int = 15) -> void:
	var label := Label.new()
	label.text = text
	label.position = rect.position
	label.size = rect.size
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = MOUSE_FILTER_IGNORE
	panel.add_child(label)

func _button(kind: String, id: int, text: String, rect: Rect2, ready_now: bool, done: bool) -> void:
	var b := Button.new()
	b.name = "%s_%d" % [kind, id]
	b.text = text
	b.disabled = not ready_now
	b.focus_mode = FOCUS_NONE
	b.add_theme_font_size_override("font_size", 14)
	b.add_theme_color_override("font_disabled_color", MuTheme.TEXT_OK if done else MUTED)
	b.add_theme_color_override("font_color", GOLD)
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(5)
	box.set_border_width_all(1)
	box.bg_color = Color("713722") if ready_now else Color("172239")
	box.border_color = Color("e2b262") if ready_now else Color("496561" if done else "414967")
	for state in ["disabled", "normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(state, box)
	b.position = rect.position
	b.size = rect.size
	b.pressed.connect(func():
		if kind == "all": b.disabled = true
		GameApp.claim_daily(kind, id))
	panel.add_child(b)

func open_chain() -> void:
	var ui := preload("res://scripts/ui/chain_ui.gd").new()
	panel.hide()
	ui.tree_exiting.connect(panel.show)
	add_child(ui)

func open_bounty() -> void:
	var ui := preload("res://scripts/ui/bounty_ui.gd").new()
	panel.hide()
	ui.tree_exiting.connect(panel.show)
	add_child(ui)

func open_contest() -> void:
	var ui := preload("res://scripts/ui/contest_ui.gd").new()
	panel.hide()
	ui.tree_exiting.connect(panel.show)
	add_child(ui)

func open_craft() -> void:
	var ui := preload("res://scripts/ui/craft_ui.gd").new()
	panel.hide()
	ui.tree_exiting.connect(panel.show)
	add_child(ui)

func open_mining() -> void:
	var ui := preload("res://scripts/ui/mining_ui.gd").new()
	panel.hide()
	ui.tree_exiting.connect(panel.show)
	add_child(ui)

func open_fishing() -> void:
	var ui := preload("res://scripts/ui/fishing_ui.gd").new()
	panel.hide()
	ui.tree_exiting.connect(panel.show)
	add_child(ui)

func open_farm() -> void:
	var ui := preload("res://scripts/ui/farm_ui.gd").new()
	panel.hide()
	ui.tree_exiting.connect(panel.show)
	add_child(ui)

func open_seasonboss() -> void:
	var ui := preload("res://scripts/ui/seasonboss_ui.gd").new()
	panel.hide()
	ui.tree_exiting.connect(panel.show)
	add_child(ui)

func open_worldraid() -> void:
	var ui := preload("res://scripts/ui/worldraid_ui.gd").new()
	panel.hide()
	ui.tree_exiting.connect(panel.show)
	add_child(ui)

func open_blessing() -> void:
	var ui := preload("res://scripts/ui/blessing_ui.gd").new()
	panel.hide()
	ui.tree_exiting.connect(panel.show)
	add_child(ui)

func open_totem() -> void:
	var ui := preload("res://scripts/ui/totem_ui.gd").new()
	panel.hide()
	ui.tree_exiting.connect(panel.show)
	add_child(ui)

func open_runeword() -> void:
	var ui := preload("res://scripts/ui/runeword_ui.gd").new()
	panel.hide()
	ui.tree_exiting.connect(panel.show)
	add_child(ui)

func open_artifact() -> void:
	var ui := preload("res://scripts/ui/artifact_ui.gd").new()
	panel.hide()
	ui.tree_exiting.connect(panel.show)
	add_child(ui)

func open_caravan() -> void:
	var ui := preload("res://scripts/ui/caravan_ui.gd").new()
	panel.hide()
	ui.tree_exiting.connect(panel.show)
	add_child(ui)

func open_heist() -> void:
	var ui := preload("res://scripts/ui/heist_ui.gd").new()
	panel.hide()
	ui.tree_exiting.connect(panel.show)
	add_child(ui)

func open_dice() -> void:
	var ui := preload("res://scripts/ui/dice_ui.gd").new()
	panel.hide()
	ui.tree_exiting.connect(panel.show)
	add_child(ui)

func open_quiz() -> Control:
	var ui := preload("res://scripts/ui/quiz_ui.gd").new()
	panel.hide()
	ui.tree_exiting.connect(panel.show)
	add_child(ui)
	return ui

func open_wheel() -> Control:
	var ui := preload("res://scripts/ui/wheel_ui.gd").new()
	panel.hide()
	ui.tree_exiting.connect(panel.show)
	add_child(ui)
	return ui

func open_monthsignin() -> void:
	var ui := preload("res://scripts/ui/monthsignin_ui.gd").new()
	panel.hide()
	ui.tree_exiting.connect(panel.show)
	add_child(ui)

func open_weeklyact() -> Control:
	var ui := preload("res://scripts/ui/weeklyact_ui.gd").new()
	panel.hide()
	ui.tree_exiting.connect(panel.show)
	add_child(ui)
	return ui

func open_countseason(duel: bool) -> void:
	var ui := preload("res://scripts/ui/countseason_ui.gd").new()
	if duel:
		ui.kind = ui.Kind.DUEL
	panel.hide()
	ui.tree_exiting.connect(panel.show)
	add_child(ui)

func open_sweep() -> Control:
	var ui := preload("res://scripts/ui/sweep_ui.gd").new()
	panel.hide()
	ui.tree_exiting.connect(panel.show)
	add_child(ui)
	return ui

func refresh() -> void:
	for child in panel.get_children():
		panel.remove_child(child)
		child.queue_free()
	panel.queue_redraw()
	var duel := Button.new()
	duel.name = "DuelSeason"
	duel.text = "切磋"
	preload("res://scripts/ui/hud_panel_style.gd").chip(duel, true)
	duel.pressed.connect(open_countseason.bind(true))
	panel.add_child(duel)
	var quiz := Button.new()
	quiz.name = "Quiz"
	quiz.text = "答题"
	preload("res://scripts/ui/hud_panel_style.gd").chip(quiz, true)
	quiz.pressed.connect(open_quiz)
	panel.add_child(quiz)
	var bounty := Button.new()
	bounty.name = "Bounty"
	bounty.text = "悬赏"
	preload("res://scripts/ui/hud_panel_style.gd").chip(bounty, true)
	bounty.pressed.connect(open_bounty)
	panel.add_child(bounty)
	var sweep := Button.new()
	sweep.name = "Sweep"
	sweep.text = "扫荡"
	preload("res://scripts/ui/hud_panel_style.gd").chip(sweep, true)
	sweep.pressed.connect(open_sweep)
	panel.add_child(sweep)
	var farm := Button.new()
	farm.name = "Farm"
	farm.text = "种植"
	preload("res://scripts/ui/hud_panel_style.gd").chip(farm, true)
	farm.pressed.connect(open_farm)
	panel.add_child(farm)
	var wheel := Button.new()
	wheel.name = "Wheel"
	wheel.text = "转盘"
	preload("res://scripts/ui/hud_panel_style.gd").chip(wheel, true)
	wheel.pressed.connect(open_wheel)
	panel.add_child(wheel)
	var fishing := Button.new()
	fishing.name = "Fishing"
	fishing.text = "钓鱼"
	preload("res://scripts/ui/hud_panel_style.gd").chip(fishing, true)
	fishing.pressed.connect(open_fishing)
	panel.add_child(fishing)
	var mining := Button.new()
	mining.name = "Mining"
	mining.text = "挖矿"
	preload("res://scripts/ui/hud_panel_style.gd").chip(mining, true)
	mining.pressed.connect(open_mining)
	panel.add_child(mining)
	var craft := Button.new()
	craft.name = "Craft"
	craft.text = "锻造"
	preload("res://scripts/ui/hud_panel_style.gd").chip(craft, true)
	craft.pressed.connect(open_craft)
	panel.add_child(craft)
	var contest := Button.new()
	contest.name = "Contest"
	contest.text = "周赛"
	preload("res://scripts/ui/hud_panel_style.gd").chip(contest, true)
	contest.pressed.connect(open_contest)
	panel.add_child(contest)
	var chain := Button.new()
	chain.name = "Chain"
	chain.text = "任务链"
	preload("res://scripts/ui/hud_panel_style.gd").chip(chain, true)
	chain.pressed.connect(open_chain)
	panel.add_child(chain)
	var raid := Button.new()
	raid.name = "WorldRaid"
	raid.text = "团本"
	preload("res://scripts/ui/hud_panel_style.gd").chip(raid, true)
	raid.pressed.connect(open_worldraid)
	panel.add_child(raid)
	var boss := Button.new()
	boss.name = "SeasonBoss"
	boss.text = "首领"
	preload("res://scripts/ui/hud_panel_style.gd").chip(boss, true)
	boss.pressed.connect(open_seasonboss)
	panel.add_child(boss)
	var feast := Button.new()
	feast.name = "WeeklyAct"
	feast.text = "宴席"
	preload("res://scripts/ui/hud_panel_style.gd").chip(feast, true)
	feast.pressed.connect(open_weeklyact)
	panel.add_child(feast)
	var treasure := Button.new()
	treasure.name = "TreasureSeason"
	treasure.text = "寻宝"
	preload("res://scripts/ui/hud_panel_style.gd").chip(treasure, true)
	treasure.pressed.connect(open_countseason.bind(false))
	panel.add_child(treasure)
	var x := 15
	for b in [duel, quiz, sweep, farm, wheel, bounty, fishing, mining, craft, contest, chain, raid, boss, feast, treasure]:
		b.position = Vector2(x, 4)
		b.size = Vector2(44 + 16 * (b.text.length() - 2), 44)
		x += int(b.size.x) + 3
	var close := Button.new()
	close.text = "✕"
	MuTheme.apply_close_button(close)
	close.position = Vector2(744, 5)
	close.size = Vector2(44, 44)
	close.pressed.connect(queue_free)
	panel.add_child(close)
	var blessing := Button.new()
	blessing.name = "Blessing"
	blessing.text = "祝福"
	preload("res://scripts/ui/hud_panel_style.gd").chip(blessing, true)
	blessing.pressed.connect(open_blessing)
	panel.add_child(blessing)
	var totem := Button.new()
	totem.name = "Totem"
	totem.text = "图腾"
	preload("res://scripts/ui/hud_panel_style.gd").chip(totem, true)
	totem.pressed.connect(open_totem)
	panel.add_child(totem)
	var word := Button.new()
	word.name = "Runeword"
	word.text = "符语"
	preload("res://scripts/ui/hud_panel_style.gd").chip(word, true)
	word.pressed.connect(open_runeword)
	panel.add_child(word)
	var artifact := Button.new()
	artifact.name = "Artifact"
	artifact.text = "神器"
	preload("res://scripts/ui/hud_panel_style.gd").chip(artifact, true)
	artifact.pressed.connect(open_artifact)
	panel.add_child(artifact)
	var heist := Button.new()
	heist.name = "Heist"
	heist.text = "金库"
	preload("res://scripts/ui/hud_panel_style.gd").chip(heist, true)
	heist.pressed.connect(open_heist)
	panel.add_child(heist)
	var dice := Button.new()
	dice.name = "Dice"
	dice.text = "骰子"
	preload("res://scripts/ui/hud_panel_style.gd").chip(dice, true)
	dice.pressed.connect(open_dice)
	panel.add_child(dice)
	var caravan := Button.new()
	caravan.name = "Caravan"
	caravan.text = "商队"
	preload("res://scripts/ui/hud_panel_style.gd").chip(caravan, true)
	caravan.pressed.connect(open_caravan)
	panel.add_child(caravan)
	var shortcuts := [blessing, totem, word, artifact, heist, dice, caravan]
	for i in shortcuts.size():
		shortcuts[i].position = Vector2(474 + 45 * i, 53)
		shortcuts[i].size = Vector2(44, 44)
	var s: Dictionary = GameApp.daily_state
	if s.is_empty():
		_label("连接服务器后查看日常任务", Rect2(302, 158, 240, 44), SOFT, 17)
		return
	var ready_all := false
	_label("%s   北京 0点刷新" % s.date, Rect2(479, 251, 175, 25), MuTheme.TEXT_MAIN, 13)
	for i in range(s.tasks.size()):
		var t: Dictionary = s.tasks[i]
		var y := 50 + i * 46
		var complete: bool = t.count >= t.target
		ready_all = ready_all or (complete and not t.claimed)
		_label(t.name, Rect2(26, y, 202, 23), MuTheme.TEXT_MAIN, 12 if t.name.length() > 12 else 16)
		_label("金币 +%d    经验 +%d" % [t.gold, t.exp], Rect2(26, y + 22, 205, 20), MUTED, 13)
		_label("%d / %d" % [t.count, t.target], Rect2(232, y, 70, 44), MuTheme.TEXT_OK if complete else MUTED)
		_label("+%d 活跃" % t.points, Rect2(299, y, 78, 44), SOFT, 14)
		_button("task", t.id, "已领取" if t.claimed else ("领取" if complete else "进行中"), Rect2(378, y, 80, 44), complete and not t.claimed, t.claimed)
	_label("活跃宝箱 %d/100" % s.points, Rect2(322, 283, 135, 25), GOLD, 14)
	for i in range(s.chests.size()):
		var c: Dictionary = s.chests[i]
		var y := 99 + i * 46
		var unlocked: bool = s.points >= c.points
		ready_all = ready_all or (unlocked and not c.claimed)
		_label("%d 活跃   ·   金币 +%d" % [c.points, c.gold], Rect2(483, y, 212, 22), MuTheme.TEXT_MAIN)
		_label("%d%% 概率获得祝福宝石" % c.chance, Rect2(483, y + 22, 208, 22), SOFT, 13)
		_button("chest", c.points, "已领取" if c.claimed else ("开宝箱" if unlocked else "未解锁"), Rect2(696, y, 82, 44), unlocked and not c.claimed, c.claimed)
	_button("all", 0, "一键领取日常", Rect2(650, 238, 128, 44), ready_all, false)
	_label("七日签到", Rect2(22, 283, 100, 25), GOLD, 16)
	_label("断签或满七天后重新开始", Rect2(115, 283, 201, 25), MUTED, 13)
	var step := 109
	if s.has("monthsignin"):
		step = 95
		var month := Button.new()
		month.name = "MonthSignin"
		month.text = "月度签到"
		preload("res://scripts/ui/hud_panel_style.gd").chip(month, true)
		month.position = Vector2(687, 308)
		month.size = Vector2(91, 44)
		month.pressed.connect(open_monthsignin)
		panel.add_child(month)
	for i in range(7):
		var day := i + 1
		var done: bool = day < s.day or (day == s.day and s.signed)
		var today: bool = day == s.day and not s.signed
		var title := "已签到" if done else ("今日签到" if today else "第 %d 天" % day)
		_button("signin", day, "%s\n+%d" % [title, s.signin[i]], Rect2(22 + i * step, 308, step - 7, 44), today, done)
