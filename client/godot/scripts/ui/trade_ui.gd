extends Control
## Autoload-owned overlay survives map/HUD recreation. Outside taps are consumed.
const MuTheme = preload("res://scripts/ui/mu_theme.gd")
var panel: Control
var layout: VBoxContainer
var state
var target_id := 0
var target_name := ""
var draft_slots: Array = []
var draft_gold := 0
var dirty := false
var lock_button: Button

func _ready() -> void:
	state = GameApp.trade_state
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var t := Theme.new()
	t.default_font_size = MuTheme.FS_BODY
	t.set_color("font_color", "Label", MuTheme.TEXT_MAIN)
	t.set_color("font_color", "Button", MuTheme.TEXT_GOLD)
	for kind in ["normal", "hover", "pressed", "focus", "disabled"]:
		var box_kind := "secondary"
		if kind == "hover":
			box_kind = "hover"
		elif kind == "pressed":
			box_kind = "pressed"
		elif kind == "focus":
			box_kind = "primary"
		var box := MuTheme.button_box(box_kind)
		box.set_content_margin_all(8)
		t.set_stylebox(kind, "Button", box)
	theme = t
	var shade := ColorRect.new()
	shade.color = MuTheme.PANEL_SHADE
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade) # No outside-close handler, including while live.
	panel = Control.new()
	panel.mouse_filter = MOUSE_FILTER_STOP
	add_child(panel)
	panel.draw.connect(func() -> void: MuTheme.draw_panel(panel, Rect2(Vector2.ZERO, panel.size)))
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	panel.add_child(margin)
	layout = VBoxContainer.new()
	margin.add_child(layout)
	state.changed.connect(_server_changed)
	resized.connect(_fit)
	_server_changed()

func _fit() -> void:
	panel.size = Vector2(minf(size.x - 16, 1000), minf(size.y - 16, 650))
	panel.position = (size - panel.size) / 2
	panel.queue_redraw()

func show_player_menu(id: int, player_name: String) -> void:
	if state.open or not state.incoming.is_empty():
		return
	target_id = id
	target_name = player_name
	state.result_visible = false
	_refresh()

func _server_changed() -> void:
	target_id = 0
	draft_slots.clear()
	for item in state.mine.get("items", []):
		draft_slots.append(int(item.get("slot", -1)))
	draft_gold = int(state.mine.get("gold", 0))
	dirty = false
	_refresh()

func _label(parent: Node, text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(label)
	return label

func _button(parent: Node, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(48, 44)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

## P2-1: promote a 44px button to primary gold CTA chrome.
func _primary_cta(b: Button) -> void:
	if b == null:
		return
	b.add_theme_stylebox_override("normal", MuTheme.button_box("primary"))
	b.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
	b.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
	b.add_theme_stylebox_override("focus", MuTheme.button_box("primary"))
	b.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	b.add_theme_color_override("font_hover_color", MuTheme.GOLD_HI)
	b.add_theme_color_override("font_pressed_color", MuTheme.TEXT_MAIN)

func _close() -> void:
	if state.open:
		state.message = "实时交易不能直接关闭；请点击「取消交易」"
		_refresh()
	elif not state.incoming.is_empty():
		GameApp.send_trade_reply(false)
	else:
		target_id = 0
		state.result_visible = false
		_refresh()

func _refresh() -> void:
	if layout == null:
		return
	for child in layout.get_children():
		layout.remove_child(child)
		child.queue_free()
	visible = state.open or not state.incoming.is_empty() or state.result_visible or target_id > 0
	if not visible:
		return
	var header := HBoxContainer.new()
	layout.add_child(header)
	var title := _label(header, "玩家交易 / TRADE")
	MuTheme.style_title(title)
	title.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	var close_btn := _button(header, "✕", _close)
	MuTheme.apply_close_button(close_btn)
	if not state.incoming.is_empty():
		_label(layout, "%s 邀请你交易\n请求20秒内有效，超时自动拒绝；双方须存活且相距不超过3格。" % str(state.incoming.get("fromName", "玩家")))
		var actions := HBoxContainer.new()
		layout.add_child(actions)
		_button(actions, "接受交易", func() -> void: GameApp.send_trade_reply(true))
		_button(actions, "拒绝", func() -> void: GameApp.send_trade_reply(false))
	elif target_id > 0:
		_label(layout, "%s\n交易需双方存活、同地图且相距不超过3格。" % target_name)
		_button(layout, "邀请交易", func() -> void:
			GameApp.send_trade_request(target_id)
			target_id = 0
			_refresh())
	else:
		_label(layout, "对方：%s　｜　%s" % [state.partner_name, "交易中" if state.open else "交易结果"])
		_label(layout, "任何报价更新会解除双方锁定；双方锁定立即成交，请先核对完整物品属性与金币。")
		var columns := HBoxContainer.new()
		columns.size_flags_vertical = SIZE_EXPAND_FILL
		layout.add_child(columns)
		_side(columns, "我交出", state.mine)
		_side(columns, "对方交出", state.theirs)
		if state.open:
			_editor(columns)
		_label(layout, state.message)
		if state.open:
			var actions := HBoxContainer.new()
			layout.add_child(actions)
			lock_button = _button(actions, "锁定并确认成交", func() -> void: GameApp.send_trade_lock())
			lock_button.disabled = dirty or bool(state.mine.get("locked", false))
			_primary_cta(lock_button)
			_button(actions, "取消交易", func() -> void: GameApp.send_trade_cancel())
	_fit()

func _scroll(parent: Node) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(rows)
	return rows

func _side(parent: Node, title: String, offer: Dictionary) -> void:
	var rows := _scroll(parent)
	_label(rows, title + (" · 已锁定 ✓" if bool(offer.get("locked", false)) else " · 未锁定"))
	_label(rows, "金币：%d" % int(offer.get("gold", 0)))
	for item in offer.get("items", []):
		_item(rows, item)
	if offer.get("items", []).is_empty():
		_label(rows, "无物品")

func _item(parent: Node, item: Dictionary) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var icon := TextureRect.new()
	var path := "res://assets/ui/icons/item_%d.png" % int(item.get("tplId", 0))
	if ResourceLoader.exists(path):
		icon.texture = load(path)
	icon.custom_minimum_size = Vector2(44, 44)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(icon)
	# B4: Chinese compact line (强化/追加/镶嵌/卓越短名) + catalog base stats.
	var text := ItemAttrView.bag_line(item)
	text += "\n" + ServerRules.item_stats(int(item.get("tplId", 0)))
	_label(row, text)

func _editor(parent: Node) -> void:
	# Keep the editor controls outside the scrolling bag list. Long offers and
	# bags still scroll independently, but gold/submit never hide the first slot.
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = SIZE_EXPAND_FILL
	rows.size_flags_stretch_ratio = 1.5
	parent.add_child(rows)
	_label(rows, "整份报价 · 最多12组 · 提交后双方解锁")
	var gold_row := HBoxContainer.new()
	rows.add_child(gold_row)
	var gold := LineEdit.new()
	gold.custom_minimum_size = Vector2(120, 44)
	gold.text = str(draft_gold)
	gold.placeholder_text = "金币"
	gold.size_flags_horizontal = SIZE_EXPAND_FILL
	gold_row.add_child(gold)
	gold.text_changed.connect(func(text: String) -> void:
		draft_gold = int(text) if text.is_valid_int() else -1
		dirty = true
		lock_button.disabled = true)
	var submit_btn := _button(gold_row, "提交完整报价", func() -> void:
		if not GameApp.send_trade_offer(draft_slots, draft_gold):
			state.message = "提交失败：检查连接、金币与物品（最多12组）"
			_refresh())
	_primary_cta(submit_btn)
	_label(rows, "持有金币：%d · 整组交易" % GameApp.inventory.gold)
	var slot_rows := _scroll(rows)
	var slots := GridContainer.new()
	slots.columns = 2
	slots.size_flags_horizontal = SIZE_EXPAND_FILL
	slot_rows.add_child(slots)
	for slot in GameApp.inventory.bag:
		var item: Dictionary = GameApp.inventory.bag[slot]
		var b := CheckButton.new()
		b.custom_minimum_size.y = 44
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.text = "槽%d %s\n×%d" % [int(slot) + 1, ServerRules.item_name(int(item.get("tplId", 0))), int(item.get("count", 0))]
		b.button_pressed = draft_slots.has(slot)
		slots.add_child(b)
		b.toggled.connect(func(on: bool) -> void:
			if on:
				draft_slots.append(slot)
			else:
				draft_slots.erase(slot)
			dirty = true
			lock_button.disabled = true)
