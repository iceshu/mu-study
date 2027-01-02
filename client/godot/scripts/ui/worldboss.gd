extends Button

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")
const Progress = preload("res://scripts/ui/boss_progress.gd")
var chrome := true
var hp := ProgressBar.new()
var overlay: ColorRect
var panel: PanelContainer
var status: Label
var banner: Label
var personal: Label
var portrait: TextureRect
var title: Label
var columns: HBoxContainer
var go: Button
var boss: Dictionary = {}

func _ready() -> void:
	name = "WorldBoss"
	z_index = 4
	theme = Theme.new()
	theme.default_font = MU.body_font()
	theme.default_font_size = 15
	PanelSkin.chip(self, true)
	var box := PanelSkin.strip(4)
	box.content_margin_bottom = 14
	for state in ["normal", "hover", "pressed"]:
		add_theme_stylebox_override(state, box)
	add_child(hp)
	hp.mouse_filter = MOUSE_FILTER_IGNORE
	hp.show_percentage = false
	hp.add_theme_stylebox_override("background", MU._flat_box(Color("381914"), MU.GOLD_DIM, 1, 3, 0, 0))
	hp.add_theme_stylebox_override("fill", MU._flat_box(Color("c03923"), Color("ff9552"), 1, 3, 0, 0))
	pressed.connect(open)
	get_parent().resized.connect(_fit)
	GameApp.boss_schedule_changed.connect(refresh)
	GameApp.boss_contest_changed.connect(refresh)
	_fit()
	refresh()

func _fit() -> void:
	var bounds: Vector2 = get_parent().size
	size = Vector2(312 if bounds.x < 960 else 380, 44)
	position = Vector2(floor((bounds.x - size.x) / 2), 7)
	hp.position = Vector2(10, 29)
	hp.size = Vector2(size.x - 20, 9)
	if is_instance_valid(panel):
		panel.size = Vector2(minf(638, bounds.x - 24), minf(484, bounds.y - 20))
		panel.position = ((bounds - panel.size) / 2).floor()

func _label(value: String, color: Color, pixels := 15) -> Label:
	var l := Label.new()
	l.text = value
	l.add_theme_font_size_override("font_size", pixels)
	l.add_theme_color_override("font_color", color)
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return l

func open() -> void:
	if is_instance_valid(overlay) or boss.is_empty(): return
	overlay = ColorRect.new()
	overlay.name = "WorldBossRanks"
	overlay.theme = theme
	overlay.color = MU.PANEL_SHADE
	overlay.z_index = 23
	overlay.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	get_parent().add_child(overlay)
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", PanelSkin.frame(14))
	overlay.add_child(panel)
	overlay.gui_input.connect(func(event):
		if PanelSkin.outside_press(panel, event): overlay.queue_free()
	)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 7)
	panel.add_child(body)
	var header := HBoxContainer.new()
	body.add_child(header)
	portrait = TextureRect.new()
	portrait.custom_minimum_size = Vector2(52, 52)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	header.add_child(portrait)
	title = _label("", MU.GOLD_HI, 22)
	title.add_theme_font_override("font", MU.title_font())
	header.add_child(title)
	status = _label("", MU.TEXT_MAIN, 16)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_child(status)
	var close := Button.new()
	PanelSkin.chip(close, false, true)
	close.text = "✕"
	close.pressed.connect(overlay.queue_free)
	header.add_child(close)
	var timer := Timer.new()
	timer.wait_time = 0.25
	timer.timeout.connect(_clock)
	panel.add_child(timer)
	timer.start()
	banner = _label("", MU.GOLD_HI, 17)
	banner.add_theme_stylebox_override("normal", PanelSkin.face(true))
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(banner)
	var titles := HBoxContainer.new()
	body.add_child(titles)
	for value in ["个人伤害榜", "战盟伤害榜"]:
		titles.add_child(_label(value, MU.TEXT_GOLD, 17))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_child(scroll)
	columns = HBoxContainer.new()
	columns.size_flags_horizontal = SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 14)
	scroll.add_child(columns)
	var footer := HBoxContainer.new()
	body.add_child(footer)
	personal = _label("", MU.TEXT_MAIN)
	footer.add_child(personal)
	go = Button.new()
	go.text = "前往  ·  " + str(boss.mapName)
	PanelSkin.chip(go, true)
	go.pressed.connect(func():
		if boss.has("calendar") and boss.alive and GameApp.boss_contest.get("live", false):
			GameApp.request_boss_teleport(boss)
			overlay.queue_free()
			return
		var world = get_parent()._map_world()
		if world and world._adventure.navigate_boss({"map": boss.map, "tile": Vector2i(boss.x, boss.y)}):
			overlay.queue_free()
		else:
			GameApp.toast.emit("当前无法前往该刷新点")
	)
	footer.add_child(go)
	_fit()
	refresh()

func _clock() -> void:
	if boss.is_empty() or not is_instance_valid(banner): return
	var d := GameApp.boss_contest
	banner.text = "屠魔战盟   ◆   " + (d.champion if not d.champion.is_empty() else "虚位以待")
	if boss.has("calendar"):
		var clock := Progress.countdown(boss.calendar.endMs, "距撤离") if boss.alive else Progress.countdown(boss.nextMs, "距刷新")
		banner.text = clock + "      /      " + banner.text

func refresh() -> void:
	var d := GameApp.boss_contest
	boss = {}
	for row in GameApp.boss_schedule:
		if row.id == d.get("id", ""):
			boss = row
			break
	get_parent()._sync_contest_lane()
	if boss.is_empty():
		if is_instance_valid(overlay): overlay.queue_free()
		return
	hp.max_value = d.maxHp
	hp.value = d.hp
	text = "%s   %d / %d    ·    战榜  ›" % [boss.name, d.hp, d.maxHp]
	if not is_instance_valid(panel): return
	var encounter: Dictionary = d.get("encounter", boss)
	title.text = ("世界首领  ·  " if d.live else "上轮  ·  ") + str(encounter.name)
	var path := "res://assets/ui/portraits/boss_%d.png" % int(encounter.tplId)
	portrait.texture = load(path) if ResourceLoader.exists(path) else null
	status.text = "生命  %d / %d" % [d.hp, d.maxHp] if d.live else ("最后一击 · " + d.killer if not d.killer.is_empty() else "已撤离")
	_clock()
	var warp: bool = boss.has("calendar") and boss.alive and d.live
	go.text = ("传送" if warp else "前往") + "  ·  " + str(boss.mapName)
	if warp and boss.map != GameApp.map_id and int(boss.calendar.fee) > 0:
		go.text += "\n%d 金币" % boss.calendar.fee
	var rank: String = "第 %d 名" % d.me.rank if d.me.rank else "未上榜"
	var progress := Progress.contribution(d, boss.get("calendar", {}).get("rewards", []))
	personal.text = "我的伤害   %d   ·   %s   /   满 %d 入围，击败后邮寄\n%s" % [d.me.damage, rank, d.minDamage, progress]
	if d.has("encounter"):
		personal.text += "\n贡献额外奖励  ·  " + Progress.spoils(d)
	for child in columns.get_children():
		columns.remove_child(child)
		child.queue_free()
	for scores in [d.players, d.guilds]:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = SIZE_EXPAND_FILL
		columns.add_child(col)
		if scores.is_empty(): col.add_child(_label("暂无伤害", MU.TEXT_SUB))
		for s in scores:
			var line := HBoxContainer.new()
			col.add_child(line)
			var color := MU.GOLD_HI if s.rank <= 3 else MU.TEXT_MAIN
			var who := _label("%02d    %s" % [s.rank, s.name], color)
			who.add_theme_stylebox_override("normal", PanelSkin.face(s.rank == 1))
			line.add_child(who)
			var damage := _label(str(s.damage), color)
			damage.size_flags_horizontal = SIZE_SHRINK_END
			damage.custom_minimum_size.x = 75
			damage.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			line.add_child(damage)
