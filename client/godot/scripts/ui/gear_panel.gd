## Shared MU chrome. Scrollable body keeps all controls reachable on phones.
extends Control
const MuTheme = preload("res://scripts/ui/mu_theme.gd")
var panel: PanelContainer
var rows: VBoxContainer
var summary: Label
var message: Label
var confirm: Button
var result_icon: TextureRect
var pending := false
var waiting_sync := false

func build(title: String) -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 30
	var shade := ColorRect.new()
	shade.color = MuTheme.PANEL_SHADE
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	shade.gui_input.connect(func(e: InputEvent) -> void:
		if (e is InputEventMouseButton or e is InputEventScreenTouch) and e.pressed:
			queue_free())
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", MuTheme.panel_style())
	add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	var header := HBoxContainer.new()
	box.add_child(header)
	var heading := label(title)
	heading.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(heading)
	var close_btn := button(header, "✕", queue_free)
	MuTheme.apply_close_button(close_btn)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	rows = VBoxContainer.new()
	rows.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(rows)
	summary = label("")
	box.add_child(summary)
	message = label("")
	box.add_child(message)
	result_icon = TextureRect.new()
	result_icon.custom_minimum_size = Vector2(44,44)
	result_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	result_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	box.add_child(result_icon)
	result_icon.hide()
	confirm = button(box, "确认", submit, "primary")
	resized.connect(fit)
	GameApp.inventory.changed.connect(synced)
	fit()

func fit() -> void:
	if panel:
		panel.size = Vector2(minf(size.x-24,760), minf(size.y-24,620))
		panel.position = (size-panel.size)/2

func label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", MuTheme.FS_BODY)
	l.add_theme_color_override("font_color",MuTheme.TEXT_MAIN)
	return l

func button(parent: Node, text: String, callback: Callable, kind: String = "secondary") -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 44
	b.add_theme_color_override("font_color",MuTheme.TEXT_GOLD)
	b.add_theme_stylebox_override("normal", MuTheme.button_box(kind))
	b.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
	b.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func clear_rows() -> void:
	for c in rows.get_children():
		rows.remove_child(c)
		c.queue_free()

func item_text(it: Dictionary) -> String:
	# B4: same compact line as bag / trade (强化/追加/镶嵌/卓越短名).
	return ItemAttrView.bag_line(it)

func feedback(text: String, success: bool) -> void:
	pending = false
	message.text = text
	if success:
		panel.modulate = MuTheme.GOLD_HI
		create_tween().tween_property(panel,"modulate",Color.WHITE,0.8)

func synced() -> void:
	waiting_sync = false
	rebuild()

func rebuild() -> void:
	pass

func submit() -> void:
	pass
