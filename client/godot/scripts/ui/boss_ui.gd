extends Control

signal navigate(goal: Dictionary)
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")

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
	body.add_theme_constant_override("separation", 10)
	panel.add_child(body)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 18)
	body.add_child(header)
	var title := _label("Boss 刷新表", MU.TEXT_GOLD, 23)
	title.add_theme_font_override("font", MU.title_font())
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(title)
	summary.add_theme_color_override("font_color", MU.TEXT_SUB)
	header.add_child(summary)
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
	GameApp.boss_alerts_changed.connect(_refresh)
	GameApp.request_boss_alert()
	_refresh()

func _fit() -> void:
	panel.size = Vector2(minf(750, size.x - 24), minf(560, size.y - 24))
	panel.position = ((size - panel.size) / 2).floor()

func _label(text: String, color: Color, pixels: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", color)
	return label

func _refresh() -> void:
	var sec := GameApp.boss_warning_sec
	hint.visible = sec > 0
	var lead := "%d 分钟" % (sec / 60) if sec % 60 == 0 else "%d 秒" % sec
	hint.text = "刷新订阅   ·   提前 %s 提醒，离线发邮件   ·   已订阅 %d" % [lead, GameApp.boss_alert_ids.size()]
	clocks.clear()
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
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
	card.add_child(line)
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
	if not row.alive:
		status.set_meta("deadline", int(row.nextMs) - GameApp.boss_clock_offset_ms)
		clocks.append(status)
	if GameApp.boss_warning_sec > 0:
		var subscribed := GameApp.boss_alert_ids.has(row.id)
		var alert := Button.new()
		alert.name = "Subscribe"
		alert.text = "取消订阅" if subscribed else "订阅"
		alert.custom_minimum_size.x = 96
		alert.size_flags_vertical = SIZE_SHRINK_CENTER
		PanelSkin.chip(alert, subscribed)
		alert.pressed.connect(GameApp.request_boss_alert.bind(str(row.id), not subscribed))
		line.add_child(alert)
	if row.id == GameApp.boss_contest.get("id", ""):
		var ranks := Button.new()
		ranks.text = "战榜"
		PanelSkin.chip(ranks)
		ranks.pressed.connect(func():
			get_parent()._contest.open()
			queue_free()
		)
		line.add_child(ranks)
	var go := Button.new()
	go.text = "前往"
	go.custom_minimum_size.x = 84
	go.size_flags_vertical = SIZE_SHRINK_CENTER
	PanelSkin.chip(go, true)
	go.pressed.connect(func() -> void:
		navigate.emit({"map": row.map, "tile": Vector2i(int(row.x), int(row.y))})
	)
	line.add_child(go)

func _tick() -> void:
	var now := Time.get_ticks_msec()
	for label in clocks:
		var left := maxi(0, ceili((int(label.get_meta("deadline")) - now) / 1000.0))
		# Never promote to live until the server actually spawns the entity.
		label.text = "倒计时 %02d:%02d" % [left / 60, left % 60]
