extends Button

const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")
const MU = preload("res://scripts/ui/mu_theme.gd")
var overlay: ColorRect
var panel: PanelContainer
var rows: VBoxContainer
var clocks: Array[Label] = []

func _ready() -> void:
	name = "TimedEvents"
	visible = not GameApp.timed_rows.is_empty()
	PanelSkin.chip(self, true)
	add_theme_font_override("font", MU.body_font())
	add_theme_font_size_override("font_size", 14)
	pressed.connect(_open)
	GameApp.timed_changed.connect(_refresh)
	var timer := Timer.new()
	timer.wait_time = 0.25
	timer.timeout.connect(_tick)
	add_child(timer)
	timer.start()
	_tick()

func _open() -> void:
	if is_instance_valid(overlay): return
	overlay = ColorRect.new()
	overlay.name = "TimedPanel"
	overlay.color = MU.PANEL_SHADE
	overlay.z_index = 22
	overlay.theme = Theme.new()
	overlay.theme.default_font = MU.body_font()
	overlay.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	get_parent().add_child(overlay)
	overlay.gui_input.connect(func(event):
		if PanelSkin.outside_press(panel, event): overlay.queue_free()
	)
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", PanelSkin.frame(12))
	overlay.add_child(panel)
	var body := VBoxContainer.new()
	panel.add_child(body)
	var header := HBoxContainer.new()
	body.add_child(header)
	var title := _label("限时活动", MU.TEXT_GOLD, 23)
	title.add_theme_font_override("font", MU.title_font())
	header.add_child(title)
	header.add_child(_label("北京时间   UTC+8     ", MU.TEXT_SUB, 14, false))
	var close := Button.new()
	close.text = "✕"
	PanelSkin.chip(close, false, true)
	close.pressed.connect(overlay.queue_free)
	header.add_child(close)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_child(scroll)
	rows = VBoxContainer.new()
	rows.size_flags_horizontal = SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 6)
	scroll.add_child(rows)
	overlay.resized.connect(_fit)
	_fit()
	_refresh()

func _fit() -> void:
	panel.size = Vector2(minf(590, overlay.size.x - 24), minf(366, overlay.size.y - 20))
	panel.position = ((overlay.size - panel.size) / 2).floor()

func _label(value: String, color: Color, pixels: int, expand := true) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", color)
	if expand: label.size_flags_horizontal = SIZE_EXPAND_FILL
	return label

func _refresh() -> void:
	get_parent()._sync_panel_chrome_visibility()
	clocks.clear()
	if is_instance_valid(rows):
		for child in rows.get_children():
			rows.remove_child(child)
			child.queue_free()
		for row in GameApp.timed_rows:
			var active := int(row.endMs) > 0
			var card := PanelContainer.new()
			card.add_theme_stylebox_override("panel", PanelSkin.face(active))
			card.custom_minimum_size.y = 64
			rows.add_child(card)
			var box := VBoxContainer.new()
			card.add_child(box)
			var line := HBoxContainer.new()
			box.add_child(line)
			line.add_child(_label(row.name, MU.TEXT_GOLD if active else MU.TEXT_MAIN, 17))
			var clock := _label("", Color("95f1c4") if active else MU.TEXT_SUB, 15, false)
			clocks.append(clock)
			line.add_child(clock)
			var detail := HBoxContainer.new()
			box.add_child(detail)
			detail.add_child(_label(row.schedule, MU.TEXT_SUB, 13))
			detail.add_child(_label(row.get("location", ""), MU.TEXT_GOLD, 13, false))
	_tick()

func _duration(ms: int) -> String:
	var s := ceili(maxi(ms, 0) / 1000.0)
	return "%02d:%02d:%02d" % [s / 3600, s / 60 % 60, s % 60]

func _tick() -> void:
	var now := Time.get_ticks_msec() + GameApp.timed_offset_ms
	var nearest := 0
	var upcoming := 0
	for i in GameApp.timed_rows.size():
		var row: Dictionary = GameApp.timed_rows[i]
		var end := int(row.endMs)
		var start := int(row.nextMs)
		if end > now and (nearest == 0 or end < nearest): nearest = end
		if upcoming == 0 or start < upcoming: upcoming = start
		if is_instance_valid(rows) and i < clocks.size():
			clocks[i].text = "进行中   剩余 " + _duration(end - now) if end > now else "下次开启   " + _duration(start - now)
	var caption := ("◆ 活动剩余  " if nearest else "◇ 活动预告  ") + _duration((nearest if nearest else upcoming) - now)
	if text != caption:
		text = caption
		reset_size()
