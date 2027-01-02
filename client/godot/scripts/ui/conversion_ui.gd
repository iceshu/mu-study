extends Control

var npc_id: int
var recipes: Array
var pending := -1
var panel := PanelContainer.new()
var quantity := SpinBox.new()
var message: Label
var rows: Array = []

func _ready() -> void:
	z_index = 22
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = Theme.new()
	MuTheme.apply_widget_theme(theme)
	var shade := ColorRect.new()
	shade.color = MuTheme.PANEL_SHADE
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	var frame := MuTheme.panel_style()
	frame.modulate_color = Color("49342f")
	panel.add_theme_stylebox_override("panel", frame)
	add_child(panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	panel.add_child(body)
	var header := HBoxContainer.new()
	body.add_child(header)
	var title := _label(header, "材料转换  /  炼金坊", MuTheme.TEXT_GOLD)
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.clip_text = true
	title.add_theme_font_size_override("font_size", MuTheme.FS_H1)
	var close := _button(header, "✕", queue_free)
	MuTheme.apply_close_button(close)
	var controls := HBoxContainer.new()
	body.add_child(controls)
	_label(controls, "转换组数", MuTheme.TEXT_MAIN).autowrap_mode = TextServer.AUTOWRAP_OFF
	_button(controls, "−", func(): quantity.value -= 1)
	quantity.min_value = 1
	quantity.max_value = 99
	quantity.custom_minimum_size = Vector2(80, 44)
	controls.add_child(quantity)
	_button(controls, "+", func(): quantity.value += 1)
	quantity.value_changed.connect(func(_n): _refresh())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)
	for recipe in recipes:
		var card := PanelContainer.new()
		var box := StyleBoxFlat.new()
		box.bg_color = Color("170f12de")
		box.border_color = MuTheme.GOLD_DIM
		box.set_border_width_all(1)
		box.set_content_margin_all(10)
		card.add_theme_stylebox_override("panel", box)
		list.add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)
		var icon := TextureRect.new()
		var path := "res://assets/ui/icons/item_%d.png" % int(recipe.output)
		if ResourceLoader.exists(path):
			icon.texture = load(path)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.custom_minimum_size.x = 52
			row.add_child(icon)
		var lines := VBoxContainer.new()
		lines.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(lines)
		var product := _label(lines, "", MuTheme.TEXT_GOLD)
		var cost := _label(lines, "", MuTheme.TEXT_MAIN)
		var action := _button(row, "转换", _submit.bind(int(recipe.id)))
		action.custom_minimum_size.x = 80
		rows.append({"recipe": recipe, "product": product, "cost": cost, "action": action, "icon": icon})
	message = _label(body, "按所选组数消耗背包材料，转换后不可撤销", MuTheme.TEXT_GOLD)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.autowrap_mode = TextServer.AUTOWRAP_OFF
	message.clip_text = true
	GameApp.inventory.changed.connect(_refresh)
	if GameApp.client != null:
		GameApp.client.frame_received.connect(_reply)
	resized.connect(_fit)
	_fit()
	_refresh()
	call_deferred("_fit")

func _fit() -> void:
	panel.size = Vector2(minf(size.x - 20, 578), minf(size.y - 16, 482))
	panel.position = (size - panel.size) / 2
	for row in rows:
		row.icon.visible = panel.size.x >= 430

func _label(parent: Node, text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func _button(parent: Node, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(48, 44)
	button.pressed.connect(callback)
	MuTheme.apply_chrome_button(button, "primary")
	parent.add_child(button)
	return button

func _refresh() -> void:
	for row in rows:
		var r: Dictionary = row.recipe
		var have := 0
		for it in GameApp.inventory.bag.values():
			if int(it.tplId) == int(r.input):
				have += int(it.count)
		var need := int(r.need) * int(quantity.value)
		row.product.text = "获得  %s ×%d" % [ServerRules.item_name(int(r.output)), int(r["yield"]) * int(quantity.value)]
		row.cost.text = "消耗  %s ×%d  ·  持有 %d" % [ServerRules.item_name(int(r.input)), need, have]
		row.cost.modulate = Color.WHITE if have >= need else Color("ff947d")
		row.action.disabled = pending >= 0 or have < need

func _submit(id: int) -> void:
	if pending >= 0:
		return
	if GameApp.offline or GameApp.client == null or not GameApp.client.is_open():
		message.text = "未连接服务器"
		return
	pending = GameApp.client.send_cmd(Proto.C2S_CONVERT_MATERIAL, {"npcId": npc_id, "id": id, "count": int(quantity.value)})
	message.text = "正在转换…" if pending >= 0 else "发送失败"
	_refresh()
	var seq := pending
	await get_tree().create_timer(8).timeout
	if pending >= 0 and pending == seq:
		pending = -1
		message.text = "请求超时，请核对背包"
		_refresh()

func _reply(cmd: int, seq: int, data: Variant) -> void:
	if cmd != Proto.S2C_CONVERT_MATERIAL or pending < 0 or seq != pending or not data is Dictionary:
		return
	pending = -1
	message.text = str(data.get("msg", "转换失败"))
	_refresh()
