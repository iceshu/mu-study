# res://scripts/ui/event_ui.gd
extends Control

## G1: 菜单「活动」页。列出 1055 日程，每秒刷新开门倒计时。
const MuTheme = preload("res://scripts/ui/mu_theme.gd")
const GameAppScript = preload("res://autoload/game_app.gd")

var panel: Control
var rows: VBoxContainer
var _elapsed := 0.0
const PanelSkin = preload("res://scripts/ui/hud_panel_style.gd")

func _ready() -> void:
	name = "EventUI"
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
	title.text = "限时活动  /  奖励预览"
	MuTheme.style_title(title)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", MuTheme.FS_H2)
	title.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(title)
	var close := Button.new()
	close.text = "✕"
	close.custom_minimum_size = Vector2(44, 44)
	MuTheme.apply_close_button(close)
	close.pressed.connect(queue_free)
	header.add_child(close)
	rows = VBoxContainer.new()
	rows.size_flags_vertical = SIZE_EXPAND_FILL
	layout.add_child(rows)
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
	panel.size = Vector2(minf(size.x - 24, 560), minf(size.y - 24, 300))
	panel.position = (size - panel.size) / 2
	panel.queue_redraw()

## Rebuilt each second; returns the row texts so tests can read them.
func refresh() -> PackedStringArray:
	var texts := PackedStringArray()
	var now_ms := int(Time.get_unix_time_from_system() * 1000.0)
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
			label.custom_minimum_size.y = 102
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
