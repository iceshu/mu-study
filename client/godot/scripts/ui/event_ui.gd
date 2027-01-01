# res://scripts/ui/event_ui.gd
extends Control

## G1: 菜单「活动」页。列出 1055 日程，每秒刷新开门倒计时。
const MuTheme = preload("res://scripts/ui/mu_theme.gd")
const GameAppScript = preload("res://autoload/game_app.gd")

var panel: Control
var rows: VBoxContainer
var agenda := VBoxContainer.new()
var _elapsed := 0.0
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")

func _ready() -> void:
	name = "EventUI"
	theme = Theme.new()
	theme.default_font = MuTheme.body_font()
	theme.default_font_size = 16
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 20
	var shade := ColorRect.new()
	shade.color = MuTheme.PANEL_SHADE
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	shade.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed: queue_free()
	)
	panel = Control.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)
	panel.draw.connect(func() -> void: MuTheme.draw_panel(panel, Rect2(Vector2.ZERO, panel.size)))
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	panel.add_child(margin)
	var layout := VBoxContainer.new()
	margin.add_child(layout)
	var header := HBoxContainer.new()
	layout.add_child(header)
	var title := Label.new()
	title.text = "活动日程   /   北京时间"
	MuTheme.style_title(title)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", MuTheme.FS_H2)
	title.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(title)
	var bosses := Button.new()
	bosses.text = "首领日历"
	PanelSkin.chip(bosses, true)
	bosses.pressed.connect(func():
		get_parent().open_bosses()
		queue_free()
	)
	header.add_child(bosses)
	var close := Button.new()
	close.text = "✕"
	close.custom_minimum_size = Vector2(44, 44)
	MuTheme.apply_close_button(close)
	close.pressed.connect(queue_free)
	header.add_child(close)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	layout.add_child(scroll)
	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(stack)
	stack.add_child(agenda)
	rows = VBoxContainer.new()
	stack.add_child(rows)
	GameApp.timed_changed.connect(refresh)
	GameApp.boss_schedule_changed.connect(refresh)
	GameApp.event_schedule_changed.connect(_on_schedule)
	resized.connect(_fit)
	_fit()
	refresh()

func _exit_tree() -> void:
	if GameApp.event_schedule_changed.is_connected(_on_schedule):
		GameApp.event_schedule_changed.disconnect(_on_schedule)

func _on_schedule(_events: Array) -> void:
	refresh()

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= 1.0:
		_elapsed = 0.0
		refresh()

func _fit() -> void:
	panel.size = Vector2(minf(size.x - 24, 740), minf(size.y - 24, 540))
	panel.position = (size - panel.size) / 2
	panel.queue_redraw()

func _agenda() -> void:
	var entries := []
	for boss in GameApp.boss_schedule:
		if boss.has("calendar"):
			entries.append([boss.name, "每日  " + "   ".join(boss.calendar.windows), boss.mapName, boss.calendar.endMs, boss.nextMs, GameApp.boss_clock_offset_ms])
	for row in GameApp.timed_rows:
		entries.append([row.name, row.schedule, row.get("location", ""), row.endMs, row.nextMs, GameApp.timed_offset_ms])
	while agenda.get_child_count() > entries.size():
		var extra := agenda.get_child(-1)
		agenda.remove_child(extra)
		extra.queue_free()
	for i in entries.size():
		var entry: Array = entries[i]
		var now := Time.get_ticks_msec() + int(entry[5])
		var active := int(entry[3]) > now
		var left := maxi(0, ceili((int(entry[3] if active else entry[4]) - now) / 1000.0))
		if i == agenda.get_child_count():
			var card := PanelContainer.new()
			card.custom_minimum_size.y = 60
			agenda.add_child(card)
			var fields := HBoxContainer.new()
			card.add_child(fields)
			for j in 3:
				var label := Label.new()
				label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				if j == 1:
					label.size_flags_horizontal = SIZE_EXPAND_FILL
					label.add_theme_font_size_override("font_size", 14)
					label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				elif j == 0:
					label.custom_minimum_size.x = 130
					label.add_theme_color_override("font_color", MuTheme.GOLD_HI)
				fields.add_child(label)
		var panel_row := agenda.get_child(i)
		panel_row.add_theme_stylebox_override("panel", PanelSkin.face(active))
		var line := panel_row.get_child(0)
		line.get_child(0).text = entry[0]
		line.get_child(1).text = (str(entry[1]) + "\n" + str(entry[2])).strip_edges()
		var clock := line.get_child(2)
		clock.add_theme_color_override("font_color", Color("85e6ad") if active else Color("ffb575"))
		clock.text = "%02d:%02d:%02d 后%s" % [left / 3600, left / 60 % 60, left % 60, "结束" if active else "开启"]

## Rebuilt each second; returns the row texts so tests can read them.
func refresh() -> PackedStringArray:
	var texts := PackedStringArray()
	_agenda()
	var now_ms := Time.get_ticks_msec() + GameApp.boss_clock_offset_ms if not GameApp.offline and not GameApp.boss_schedule.is_empty() else int(Time.get_unix_time_from_system() * 1000.0)
	var slots: Array[Dictionary] = []
	for row in GameApp.event_schedule:
		if row is Dictionary:
			slots.append(row)
			texts.append(GameAppScript.event_slot_text(row, now_ms))
	if texts.is_empty():
		texts.append("暂无活动日程（连接服务器后显示）")
	if rows == null:
		return texts
	while rows.get_child_count() > texts.size():
		var extra := rows.get_child(rows.get_child_count() - 1)
		rows.remove_child(extra)
		extra.queue_free()
	for i in range(texts.size()):
		var label: Label
		if i < rows.get_child_count():
			label = rows.get_child(i)
		else:
			label = Label.new()
			label.custom_minimum_size.y = 88
			label.add_theme_stylebox_override("normal", PanelSkin.face(false))
			var enter := Button.new()
			enter.name = "Enter"
			label.add_child(enter)
			PanelSkin.chip(enter, true, false)
			enter.text = "再次进入"
			enter.set_anchors_and_offsets_preset(PRESET_CENTER_RIGHT)
			enter.offset_left = -105
			enter.offset_right = -2
			enter.offset_top = -22
			enter.offset_bottom = 22
			enter.pressed.connect(func() -> void:
				var slot: Dictionary = enter.get_meta("slot")
				GameApp.request_event_enter(slot.id, int(slot.npcId))
				queue_free())
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			label.add_theme_font_override("font", MuTheme.body_font())
			label.add_theme_font_size_override("font_size", 14)
			label.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
			rows.add_child(label)
		label.text = texts[i]
		var button := label.get_node("Enter") as Button
		button.visible = i < slots.size() and slots[i].has("npcId")
		if button.visible:
			var slot := slots[i]
			button.set_meta("slot", slot)
			var delta_tile := (GameApp.my_pos - Vector2i(slot.x, slot.y)).abs()
			var near: bool = GameApp.map_id == slot.map and maxi(delta_tile.x, delta_tile.y) <= int(slot.range)
			var open: bool = slot.state == "open" and now_ms < int(slot.startsAt)
			button.disabled = not near or not open or GameApp.level < int(slot.minLevel)
			button.text = "未开放" if not open else ("靠近使者" if not near else "再次进入")
			if open and GameApp.level < int(slot.minLevel):
				button.text = "等级不足"
			label.text += "\n%s\n使者坐标  %d, %d" % [slot.preview, slot.x, slot.y]
	return texts
