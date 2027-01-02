extends Control

signal navigate(goal: Dictionary)
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")

const Progress = preload("res://scripts/ui/boss_progress.gd")
var tiers: Array[Label] = []
var projection: Label
var spawn_notes: Array[Label] = []
var prizes: Array = []
var board_id := ""
var board_live := false
var preview := false
var selected_opening := 0
var spoils: Label
var rushing := false
var rush := Button.new()
var reload_board := Button.new()
var title: Label
var panel := PanelContainer.new()
var list := VBoxContainer.new()
var summary := Label.new()
var hint := Label.new()
var clocks: Array[Label] = []

func _ready() -> void:
	name = "BossUI"
	z_index = 22
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = Theme.new()
	theme.default_font = MU.body_font()
	theme.default_font_size = MU.FS_BODY
	var shade := ColorRect.new()
	shade.color = MU.PANEL_SHADE
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	shade.gui_input.connect(func(event: InputEvent) -> void:
		if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed:
			queue_free()
	)
	panel.add_theme_stylebox_override("panel", PanelSkin.frame(14))
	add_child(panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	panel.add_child(body)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 18)
	body.add_child(header)
	title = _label("Boss 刷新表", MU.TEXT_GOLD, 23)
	title.add_theme_font_override("font", MU.title_font())
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(title)
	summary.add_theme_color_override("font_color", MU.TEXT_SUB)
	header.add_child(summary)
	var events := Button.new()
	events.text = "活动日程"
	PanelSkin.chip(events)
	events.pressed.connect(func():
		get_parent().open_events()
		queue_free()
	)
	header.add_child(events)
	reload_board.text = "刷新"
	reload_board.hide()
	PanelSkin.chip(reload_board)
	reload_board.pressed.connect(GameApp.request_bossrush)
	header.add_child(reload_board)
	rush.text = "首领竞速"
	PanelSkin.chip(rush, true)
	rush.pressed.connect(_toggle_rush)
	header.add_child(rush)
	GameApp.bossrush_changed.connect(_show_rush)
	var close := Button.new()
	close.text = "✕"
	PanelSkin.chip(close, false, true)
	close.pressed.connect(queue_free)
	header.add_child(close)
	hint.add_theme_color_override("font_color", MU.TEXT_GOLD)
	hint.add_theme_font_size_override("font_size", 15)
	body.add_child(hint)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_child(scroll)
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	resized.connect(_fit)
	_fit()
	var timer := Timer.new()
	timer.wait_time = 0.25
	timer.timeout.connect(_tick)
	add_child(timer)
	timer.start()
	GameApp.boss_schedule_changed.connect(_refresh)
	GameApp.boss_contest_changed.connect(func():
		# First contest packet can arrive after the spawn snapshot. Do not
		# rebuild buttons on every subsequent damage push.
		if board_id != GameApp.boss_contest.get("id", "") or board_live != GameApp.boss_contest.get("live", false):
			_refresh()
		else:
			_mark_tier()
	)
	GameApp.boss_alerts_changed.connect(_refresh)
	GameApp.request_boss_alert()
	_refresh()

func _fit() -> void:
	panel.size = Vector2(minf(800, size.x - 24), minf(560, size.y - 24))
	panel.position = ((size - panel.size) / 2).floor()

func _label(text: String, color: Color, pixels: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", color)
	return label

func _clear_rows() -> void:
	clocks.clear()
	spawn_notes.clear()
	projection = null
	spoils = null
	tiers.clear()
	prizes = []
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()

func _toggle_rush() -> void:
	rushing = not rushing
	rush.text = "刷新表" if rushing else "首领竞速"
	title.text = "首领竞速" if rushing else "Boss 刷新表"
	reload_board.visible = rushing
	if rushing:
		_show_rush({"msg":"正在读取本周排名…"})
		GameApp.request_bossrush()
	else:
		_refresh()

func _time(ms: int) -> String:
	return "%d.%03d 秒" % [ms / 1000, ms % 1000]

func _show_rush(data: Dictionary) -> void:
	if not rushing: return
	_clear_rows()
	hint.show()
	summary.text = ""
	if data.get("gold", []).size() != 3:
		hint.text = data.get("msg", "榜单暂不可用")
		return
	summary.text = "%s 起   ·   周榜" % data.week
	hint.text = "满血单人击杀   ·   首次伤害起计时   ·   北京时间周一零点结算，前三名邮件领奖"
	var hero := HBoxContainer.new()
	hero.add_theme_constant_override("separation", 14)
	list.add_child(hero)
	var path := "res://assets/ui/portraits/boss_%d.png" % int(data.tplId)
	if ResourceLoader.exists(path):
		var portrait := TextureRect.new()
		portrait.custom_minimum_size = Vector2(54, 54)
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.texture = load(path)
		hero.add_child(portrait)
	var target := _label("本周目标   ·   " + str(data.boss), MU.GOLD_HI, 20)
	target.size_flags_horizontal = SIZE_EXPAND_FILL
	target.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hero.add_child(target)
	var rank := int(data.me.rank)
	var best := "尚无成绩" if rank == 0 else "第 %d 名    %s" % [rank, _time(data.me.ms)]
	hero.add_child(_label("我的最佳    " + best, MU.TEXT_MAIN, 17))
	for i in 3:
		var row: Dictionary = data.top[i] if i < data.top.size() else {}
		var card := PanelContainer.new()
		card.custom_minimum_size.y = 52
		card.add_theme_stylebox_override("panel", PanelSkin.face(i == 0))
		list.add_child(card)
		var line := HBoxContainer.new()
		card.add_child(line)
		var fields := ["第 %d 名" % (i + 1), row.get("name", "虚位以待"), "—" if row.is_empty() else _time(row.ms), "%d 金币" % data.gold[i]]
		for j in 4:
			var cell := _label(fields[j], MU.GOLD_HI if j == 0 or j == 3 else MU.TEXT_MAIN, 17)
			cell.size_flags_horizontal = SIZE_EXPAND_FILL
			cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			cell.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			line.add_child(cell)

func _refresh() -> void:
	if rushing: return
	board_id = GameApp.boss_contest.get("id", "")
	board_live = GameApp.boss_contest.get("live", false)
	var sec := GameApp.boss_warning_sec
	hint.visible = sec > 0
	var lead := "%d 分钟" % (sec / 60) if sec % 60 == 0 else "%d 秒" % sec
	hint.text = "订阅后提前 %s 提醒   ·   在线通知 / 离线邮件   ·   已订阅 %d   ·   点击已订阅可取消" % [lead, GameApp.boss_alert_ids.size()]
	_clear_rows()
	var live := 0
	for row in GameApp.boss_schedule:
		_add_row(row)
		if row.alive:
			live += 1
	summary.text = "已刷新   %d / %d" % [live, GameApp.boss_schedule.size()]
	if GameApp.boss_schedule.is_empty():
		list.add_child(_label("暂无刷新信息", MU.TEXT_SUB, 16))
	_tick()

func _add_row(row: Dictionary) -> void:
	var card := PanelContainer.new()
	var style := PanelSkin.face(row.world)
	style.content_margin_left = 10
	style.content_margin_right = 10
	card.add_theme_stylebox_override("panel", style)
	list.add_child(card)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	var calendar: Dictionary = row.get("calendar", {})
	if calendar.is_empty():
		card.add_child(line)
	else:
		var stack := VBoxContainer.new()
		stack.add_theme_constant_override("separation", 0)
		card.add_child(stack)
		stack.add_child(line)
		_calendar(stack, row, calendar)
		line.add_theme_constant_override("separation", 8)
	var portrait := TextureRect.new()
	portrait.custom_minimum_size = Vector2(54, 54)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var path := "res://assets/ui/portraits/boss_%d.png" % int(row.tplId)
	if ResourceLoader.exists(path):
		portrait.texture = load(path)
	line.add_child(portrait)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 0)
	line.add_child(info)
	var prefix := "世界首领  ·  " if row.world else ""
	info.add_child(_label(prefix + str(row.name), MU.GOLD_HI if row.world else MU.TEXT_MAIN, 18))
	info.add_child(_label("%s   (%d, %d)" % [row.mapName, row.x, row.y], Color("cfb995"), 14))
	var status := _label("已刷新", Color("85e6ad") if row.alive else Color("ffb575"), 17)
	status.custom_minimum_size.x = 116
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.add_child(status)
	if not row.alive and not calendar.is_empty():
		status.name = "LastRound"
		status.text = "待刷新"
		if row.id == board_id and not board_live:
			status.text = "上轮已撤离" if GameApp.boss_contest.killer.is_empty() else "上轮已击败"
	elif not row.alive:
		status.set_meta("deadline", int(row.nextMs) - GameApp.boss_clock_offset_ms)
		clocks.append(status)
	if GameApp.boss_warning_sec > 0:
		var subscribed := GameApp.boss_alert_ids.has(row.id)
		var alert := Button.new()
		alert.name = "Subscribe"
		alert.text = "已订阅 · 取消" if subscribed else "订阅提醒"
		alert.custom_minimum_size.x = 96
		alert.size_flags_vertical = SIZE_SHRINK_CENTER
		PanelSkin.chip(alert, subscribed)
		alert.pressed.connect(GameApp.request_boss_alert.bind(str(row.id), not subscribed))
		line.add_child(alert)
	if not calendar.is_empty():
		var loot := Button.new()
		loot.name = "Loot"
		loot.text = "收起" if preview else "奖励预览"
		PanelSkin.chip(loot, preview)
		loot.pressed.connect(func():
			preview = not preview
			_refresh()
		)
		line.add_child(loot)
	if row.id == board_id:
		var ranks := Button.new()
		ranks.name = "Contribution"
		ranks.text = "实时榜" if row.alive else "上轮榜"
		PanelSkin.chip(ranks)
		ranks.pressed.connect(func():
			get_parent()._contest.open()
			queue_free()
		)
		line.add_child(ranks)
	var go := Button.new()
	var warp := bool(row.alive) and not calendar.is_empty()
	go.name = "Travel"
	go.text = "传送" if warp else "前往"
	if warp and row.map != GameApp.map_id and int(calendar.fee) > 0:
		go.text += "\n%d 金币" % calendar.fee
	go.custom_minimum_size.x = 84
	go.size_flags_vertical = SIZE_SHRINK_CENTER
	PanelSkin.chip(go, true)
	go.pressed.connect(func() -> void:
		if warp:
			GameApp.request_boss_teleport(row)
			queue_free()
		else:
			navigate.emit({"map": row.map, "tile": Vector2i(int(row.x), int(row.y))})
	)
	line.add_child(go)

func _rotation(stack: VBoxContainer, slots: Array, live: bool) -> void:
	var chosen: Dictionary = slots[0]
	for slot in slots:
		if slot.startMs == selected_opening: chosen = slot
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 6)
	stack.add_child(strip)
	for slot in slots:
		var tab := Button.new()
		tab.size_flags_horizontal = SIZE_EXPAND_FILL
		tab.add_theme_font_size_override("font_size", 14)
		var prefix := ""
		if slot == slots[0]: prefix = "当前 · " if live else "下场 · "
		tab.text = Progress.beijing(slot.startMs) + "\n" + prefix + str(slot.name)
		PanelSkin.chip(tab, slot == chosen)
		tab.pressed.connect(func():
			selected_opening = int(slot.startMs)
			_refresh()
		)
		strip.add_child(tab)
	var drops := PackedStringArray()
	for tier in chosen.loot:
		drops.append("%d  %s" % [tier.damage, tier.item])
	var detail := _label("%s  ·  伤害取最高档      %s" % [chosen.name, "     /     ".join(drops)], Color("85e6ad"), 16)
	detail.name = "RotationLoot"
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(detail)

func _calendar(stack: VBoxContainer, row: Dictionary, cal: Dictionary) -> void:
	var times := HBoxContainer.new()
	stack.add_child(times)
	var daily := _label("每日  ·  北京时间     " + "     /     ".join(cal.windows), MU.TEXT_GOLD, 16)
	daily.size_flags_horizontal = SIZE_EXPAND_FILL
	times.add_child(daily)
	var next := _label("", Color("85e6ad") if row.alive else Color("ffb575"), 17)
	times.add_child(next)
	next.set_meta("deadline", int(cal.endMs if row.alive else row.nextMs))
	next.set_meta("phase", "距撤离" if row.alive else "距刷新")
	clocks.append(next)
	var note := _label("", MU.TEXT_MAIN, 15)
	note.set_meta("boss", row)
	spawn_notes.append(note)
	stack.add_child(note)
	if not cal.get("rotation", []).is_empty(): _rotation(stack, cal.rotation, row.alive)
	if not preview: return
	stack.add_child(_label("击败后邮寄，撤离无奖   ·   伤害满 %d 入围   ·   最后一击另奖 %d 金币（不限伤害）" % [cal.minDamage, cal.lastHitGold], MU.TEXT_SUB, 15))
	if row.id == board_id:
		projection = _label("", MU.GOLD_HI, 16)
		stack.add_child(projection)
		spoils = _label("", Color("85e6ad"), 15)
		stack.add_child(spoils)
	var low := 1
	for reward in cal.rewards:
		var high := int(reward.rank)
		var band := Progress.band(low, high)
		var line := HBoxContainer.new()
		stack.add_child(line)
		var rank := _label(band, MU.GOLD_HI, 16)
		rank.custom_minimum_size.x = 112
		line.add_child(rank)
		var gold := _label("%d 金币" % reward.gold, MU.TEXT_MAIN, 16)
		gold.custom_minimum_size.x = 130
		line.add_child(gold)
		var items: Array = reward.get("items", [])
		line.add_child(_label("仅金币" if items.is_empty() else "   ·   ".join(items), MU.TEXT_SUB if items.is_empty() else Color("85e6ad"), 16))
		if row.id == board_id:
			var marker := _label("", MU.GOLD_HI, 16)
			marker.size_flags_horizontal = SIZE_EXPAND_FILL
			marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			line.add_child(marker)
			tiers.append(marker)
		low = high + 1
	if row.id == board_id:
		prizes = cal.rewards
		_mark_tier()

func _mark_tier() -> void:
	if tiers.is_empty(): return
	var data := GameApp.boss_contest
	var index := Progress.tier(data, prizes)
	spoils.visible = data.has("encounter")
	if spoils.visible:
		spoils.text = "%s %s  ·  贡献额外奖励：%s" % ["本场预计" if data.live else "上轮", data.encounter.name, Progress.spoils(data)]
	projection.text = "我的伤害  %d    /    %s" % [data.me.damage, Progress.contribution(data, prizes)]
	for i in tiers.size():
		tiers[i].text = ("◆ 当前档" if data.live else "◆ 上轮档") if i == index else ""

func _tick() -> void:
	var now := Time.get_ticks_msec()
	for note in spawn_notes:
		var row: Dictionary = note.get_meta("boss")
		note.text = Progress.spawn_hint(row.nextMs, now + GameApp.boss_clock_offset_ms, GameApp.boss_warning_sec, GameApp.boss_alert_ids.has(row.id), row.alive)
	for label in clocks:
		if label.has_meta("phase"):
			label.text = Progress.countdown(label.get_meta("deadline"), label.get_meta("phase"))
		else:
			var left := maxi(0, ceili((int(label.get_meta("deadline")) - now) / 1000.0))
			label.text = "倒计时 %02d:%02d" % [left / 60, left % 60] if left else "等待刷新"
