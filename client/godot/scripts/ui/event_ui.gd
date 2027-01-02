# res://scripts/ui/event_ui.gd
extends Control

## G1: 菜单「活动」页。列出 1055 日程，每秒刷新开门倒计时。
const MuTheme = preload("res://scripts/ui/mu_theme.gd")
const GameAppScript = preload("res://autoload/game_app.gd")

var title := Label.new()
var world_heading := Label.new()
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
	title.clip_text = true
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
	stack.add_theme_constant_override("separation", 8)
	rows = VBoxContainer.new()
	stack.add_child(rows)
	world_heading.add_theme_color_override("font_color", MuTheme.GOLD_HI)
	stack.add_child(world_heading)
	stack.add_child(agenda)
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
	world_heading.visible = not entries.is_empty()
	var live := 0
	while agenda.get_child_count() > entries.size():
		var extra := agenda.get_child(-1)
		agenda.remove_child(extra)
		extra.queue_free()
	for i in entries.size():
		var entry: Array = entries[i]
		var now := Time.get_ticks_msec() + int(entry[5])
		var active := int(entry[3]) > now
		if active:
			live += 1
		var left := int(entry[3] if active else entry[4]) - now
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
		clock.text = ("进行中 · 距结束 " if active else "距开启 ") + GameAppScript.format_countdown(left) if left > 0 else "等待更新"
	world_heading.text = "世界活动   /   %d 项进行中" % live

const BEIJING_OFFSET := 8 * 3600

static func _beijing(ms: int) -> String:
	return Time.get_time_string_from_unix_time(ms / 1000 + BEIJING_OFFSET)

static func _window(slot: Dictionary, now_ms: int) -> String:
	var parts := PackedStringArray()
	var today := (now_ms / 1000 + BEIJING_OFFSET) / 86400
	var phases := {"opensAt":"开门", "startsAt":"关门并开始", "endsAt":"结束"}
	for key in phases:
		var stamp := int(slot.get(key, 0))
		if stamp > 0:
			var local_seconds := stamp / 1000 + BEIJING_OFFSET
			var day := local_seconds / 86400 - today
			var prefix: String = {-1:"昨日", 0:"", 1:"明日"}.get(day, "")
			if absi(day) > 1:
				prefix = Time.get_date_string_from_unix_time(local_seconds) + " "
			parts.append(phases[key] + " " + prefix + _beijing(stamp))
	return "   ·   ".join(parts)

static func _rewards(slot: Dictionary) -> String:
	var preview := str(slot.get("preview", "")).strip_edges()
	if preview.is_empty():
		return "奖励预览    暂无预览"
	return "奖励预览    " + preview.replace("｜", "\n额外奖励    ")

## Rebuilt each second; returns the row texts so tests can read them.
func refresh() -> PackedStringArray:
	var texts := PackedStringArray()
	_agenda()
	var now_ms := int(Time.get_unix_time_from_system() * 1000.0)
	if not GameApp.offline:
		if not GameApp.boss_schedule.is_empty():
			now_ms = Time.get_ticks_msec() + GameApp.boss_clock_offset_ms
		elif not GameApp.timed_rows.is_empty():
			now_ms = Time.get_ticks_msec() + GameApp.timed_offset_ms
	title.text = "活动日程   /   北京时间  " + _beijing(now_ms)
	var slots: Array[Dictionary] = []
	for row in GameApp.event_schedule:
		if row is Dictionary:
			slots.append(row)
			texts.append(GameAppScript.event_slot_text(row, now_ms))
	if texts.is_empty():
		texts.append("暂无副本日程")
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
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			var heading := Label.new()
			heading.name = "Heading"
			label.add_child(heading)
			heading.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
			heading.offset_left = 14
			heading.offset_right = -150
			heading.offset_top = 6
			heading.clip_text = true
			heading.add_theme_color_override("font_color", MuTheme.GOLD_HI)
			var timer := Label.new()
			timer.name = "Countdown"
			label.add_child(timer)
			timer.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
			timer.offset_left = -144
			timer.offset_right = -6
			timer.offset_top = 8
			timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			timer.add_theme_font_size_override("font_size", 14)
			var enter := Button.new()
			enter.name = "Enter"
			label.add_child(enter)
			PanelSkin.chip(enter, true, false)
			enter.set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT)
			enter.offset_left = -136
			enter.offset_right = -14
			enter.offset_top = -54
			enter.offset_bottom = -10
			enter.pressed.connect(func() -> void:
				var slot: Dictionary = enter.get_meta("slot")
				GameApp.request_event_enter(slot.id, int(slot.npcId))
				queue_free())
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			label.add_theme_font_override("font", MuTheme.body_font())
			label.add_theme_font_size_override("font_size", 14)
			label.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
			rows.add_child(label)
		var button := label.get_node("Enter") as Button
		var timer := label.get_node("Countdown") as Label
		var heading := label.get_node("Heading") as Label
		heading.visible = not slots.is_empty()
		if slots.is_empty():
			label.text = texts[i]
			label.custom_minimum_size.y = 40
			label.add_theme_stylebox_override("normal", PanelSkin.face(false))
			button.hide()
			timer.hide()
			continue
		var slot := slots[i]
		var state := str(slot.get("state", "closed"))
		var deadline: String = {"open":"startsAt", "running":"endsAt"}.get(state, "opensAt")
		var left := int(slot.get(deadline, 0)) - now_ms
		var open := state == "open" and left > 0
		var face := PanelSkin.face(open)
		face.content_margin_right = 150
		face.content_margin_left = 14
		face.content_margin_top = 30
		face.content_margin_bottom = 7
		label.add_theme_stylebox_override("normal", face)
		label.custom_minimum_size.y = 118
		timer.show()
		timer.add_theme_color_override("font_color", Color("85e6ad") if open else Color("ffb575"))
		var action := "距关门" if open else ("距结束" if state == "running" else "距开门")
		timer.text = action + "  " + GameAppScript.format_countdown(left) if left > 0 else "等待更新"
		var phase := "入口开放" if open else ("进行中" if state == "running" else "未开放")
		heading.text = "%s   /   Lv%d   ·   %s" % [
			slot.get("name", slot.get("id", "")), slot.get("minLevel", 0), phase if left > 0 else "同步中"]
		label.text = _window(slot, now_ms) + "\n" + _rewards(slot)
		button.visible = int(slot.get("npcId", 0)) > 0
		if not button.visible:
			label.text += "\n暂未提供使者位置"
		else:
			button.set_meta("slot", slot)
			var delta_tile := (GameApp.my_pos - Vector2i(slot.x, slot.y)).abs()
			var distance := maxi(delta_tile.x, delta_tile.y)
			var same_map: bool = GameApp.map_id == slot.map
			var near := same_map and distance <= int(slot.range)
			var missing := maxi(0, int(slot.minLevel) - GameApp.level)
			var place := "勇者大陆" if slot.map == "lorencia" else str(slot.map)
			var hint := "已到达" if near else "请先前往该地图"
			if same_map and not near:
				hint = "相距 %d 格，靠近至 %d 格内" % [distance, slot.range]
			if missing > 0:
				hint += "   ·   还差 %d 级" % missing
			elif near and not open and left > 0:
				hint += "   ·   本场已关门" if state == "running" else "   ·   等待开门"
			label.text += "\n使者    %s (%d, %d)   ·   %s" % [place, slot.x, slot.y, hint]
			button.disabled = not open or not near or missing > 0
			button.text = "已关门" if state == "running" else "未开放"
			if left <= 0:
				button.text = "同步中"
			if open:
				button.text = "等级不足" if missing else ("立即进入" if near else "靠近使者")
	return texts
