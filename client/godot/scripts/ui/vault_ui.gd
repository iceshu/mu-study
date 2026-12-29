extends Control

const BagPanelScript = preload("res://scripts/ui/bag_panel.gd")
const BAG_FOOTER_H := 0.0
var bag_helper
var npc_id := 0
var pending := false
var panel := Control.new()
var search := LineEdit.new()
var amount := LineEdit.new()
var message := Label.new()
var expand := Button.new()
var bag_buttons: Array = []
var vault_buttons: Array = []
var panes: Array = []
var capacity := 40
var balance := 0
var maximum := 40
var cost := 0
var step := 0
var actions: Array[Button] = []

func _box(fill: Color, edge: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(1)
	box.set_corner_radius_all(4)
	return box

func _ready() -> void:
	name = "VaultUI"
	bag_helper = BagPanelScript.new(self)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 30
	theme = Theme.new()
	theme.default_font = load(MuTheme.FONT_SANS_PATH)
	theme.default_font_size = 16
	theme.set_color("font_color", "Label", MuTheme.TEXT_SUB)
	theme.set_color("font_color", "Button", MuTheme.TEXT_GOLD)
	for state in ["normal", "disabled", "hover", "pressed", "focus"]:
		var box := MuTheme.button_box("secondary" if state in ["normal", "disabled"] else "primary")
		box.set_content_margin_all(3)
		theme.set_stylebox(state, "Button", box)
	var shade := ColorRect.new()
	shade.color = MuTheme.PANEL_SHADE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	shade.gui_input.connect(func(event: InputEvent) -> void:
		if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed:
			queue_free()
	)
	add_child(panel)
	panel.draw.connect(func() -> void:
		MuTheme.draw_panel(panel, Rect2(Vector2.ZERO, panel.size))
		panel.draw_rect(Rect2(Vector2(17, 17), panel.size - Vector2(34, 34)), Color("100f11"))
		panel.draw_line(Vector2(panel.size.x/2, 76), Vector2(panel.size.x/2, panel.size.y-80), Color("72512c"))
	)
	var margin := MarginContainer.new()
	panel.add_child(margin)
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	var layout := VBoxContainer.new()
	margin.add_child(layout)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	layout.add_child(header)
	var title := Label.new()
	title.text = "  账号仓库   /   VAULT"
	title.add_theme_font_override("font", load(MuTheme.FONT_SERIF_PATH))
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(title)
	search.placeholder_text = "搜索物品名称 / ID"
	search.clear_button_enabled = true
	search.text_changed.connect(func(_s): _refresh())
	amount.placeholder_text = "金币数量"
	amount.max_length = 10
	amount.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	for edit in [search, amount]:
		var bg := _box(Color("080809"), Color("795932"))
		bg.set_content_margin_all(8)
		edit.add_theme_stylebox_override("normal", bg)
		edit.custom_minimum_size = Vector2(200, 44)
	header.add_child(search)
	var close := Button.new()
	close.custom_minimum_size = Vector2(44, 44)
	MuTheme.apply_close_button(close)
	close.pressed.connect(queue_free)
	header.add_child(close)
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 24)
	layout.add_child(columns)
	for side in 2:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = SIZE_EXPAND_FILL
		columns.add_child(col)
		var caption := Label.new()
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.clip_text = true
		col.add_child(caption)
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
		scroll.size_flags_vertical = SIZE_EXPAND_FILL
		col.add_child(scroll)
		var host := Control.new()
		host.size_flags_horizontal = SIZE_EXPAND_FILL
		scroll.add_child(host)
		panes.append({"caption": caption, "scroll": scroll, "host": host})
		scroll.resized.connect(_refresh)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	layout.add_child(footer)
	footer.add_child(amount)
	for action in ["deposit", "withdraw", "expand"]:
		var b := expand if action == "expand" else Button.new()
		b.text = "存入金币" if action == "deposit" else "取出金币"
		b.custom_minimum_size = Vector2(110, 44)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.pressed.connect(_manage.bind(action))
		footer.add_child(b)
		actions.append(b)
	expand.size_flags_stretch_ratio = 1.7
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.add_theme_font_size_override("font_size", 14)
	message.clip_text = true
	layout.add_child(message)
	resized.connect(_fit)
	GameApp.inventory.changed.connect(_refresh)
	GameApp.vault_sync.connect(_on_vault_sync)
	_fit()
	hide()

func _fit() -> void:
	panel.size = Vector2(minf(size.x - 12, 1060), minf(size.y - 12, 590))
	panel.position = (size - panel.size) / 2
	panel.queue_redraw()
	call_deferred("_refresh")

func open_vault(id: int) -> void:
	npc_id = id
	show()
	_fit()
	pending = GameApp.request_vault_open(id)
	message.text = "打开仓库…" if pending else "等待仓库数据"

func _on_vault_sync(payload: Dictionary) -> void:
	pending = false
	if bool(payload.get("ok", false)):
		capacity = clampi(int(payload.get("capacity", 40)), 40, 120)
		balance = int(payload.get("gold", 0))
		maximum = int(payload.get("maximum", 40))
		cost = int(payload.get("expandCost", 0))
		step = int(payload.get("expandStep", 0))
		amount.tooltip_text = "仓库金币上限：%d" % int(payload.get("goldCap", 0))
		message.text = "点击背包物品存入   ·   点击仓库物品取出   ·   整格移动"
	else:
		message.text = str(payload.get("msg", "仓库操作失败"))
	_refresh()

func _manage(action: String) -> void:
	if pending:
		return
	var value := 0 if action == "expand" else amount.text.to_int()
	if action != "expand" and (not amount.text.is_valid_int() or value <= 0):
		message.text = "请输入正整数金额"
		return
	pending = GameApp.request_warehouse(action, value)
	_refresh()

func _on_bag_pressed(slot: int) -> void:
	if not pending and visible and GameApp.inventory.bag.has(slot):
		pending = GameApp.request_vault_put(slot)
		_refresh()

func _on_vault_pressed(slot: int) -> void:
	if not pending and visible and GameApp.vault_slots.has(slot):
		pending = GameApp.request_vault_take(slot)
		_refresh()

func _refresh() -> void:
	if panes.size() < 2:
		return
	for b in actions:
		b.disabled = pending
	expand.disabled = pending or capacity >= maximum
	expand.text = "仓库已满级" if capacity >= maximum else "扩容 +%d 格  /  %d 金币" % [mini(step, maximum-capacity), cost]
	_refresh_side(0, bag_buttons, GameApp.inventory.bag, GameApp.inventory.capacity, GameApp.inventory.gold)
	_refresh_side(1, vault_buttons, GameApp.vault_slots, capacity, balance)

func _refresh_side(side: int, buttons: Array, items: Dictionary, count: int, gold: int) -> void:
	var pane: Dictionary = panes[side]
	pane.caption.text = "%s   %d / %d      ·      %d 金币" % ["背 包" if side == 0 else "仓 库", items.size(), count, gold]
	var scroll: ScrollContainer = pane.scroll
	var host: Control = pane.host
	var width := floorf((scroll.size.x - scroll.get_v_scroll_bar().size.x) / 8.0)
	var height := clampf(floorf(scroll.size.y / 5.0), 46, 78)
	while buttons.size() > count:
		buttons.pop_back().queue_free()
	while buttons.size() < count:
		var b := Button.new()
		b.clip_text = true
		b.focus_mode = FOCUS_NONE
		b.add_theme_font_size_override("font_size", 12)
		b.pressed.connect((_on_bag_pressed if side == 0 else _on_vault_pressed).bind(buttons.size()))
		host.add_child(b)
		buttons.append(b)
	var query := search.text.strip_edges().to_lower()
	var pos := 0
	for i in count:
		var b: Button = buttons[i]
		var item: Dictionary = items.get(i, {})
		var id := int(item.get("tplId", 0))
		b.tooltip_text = "" if item.is_empty() else bag_helper._item_text(item)
		b.visible = query.is_empty() or (id > 0 and (query in b.tooltip_text.to_lower() or query in str(id)))
		if not b.visible:
			continue
		b.position = Vector2(pos % 8 * width, floori(pos / 8.0) * height)
		b.size = Vector2(maxf(1,width-2), height-2)
		pos += 1
		b.disabled = pending or id == 0
		var edge := Color("483822") if id == 0 else Color("997035")
		var level := int(item.get("lvl", 0))
		if level >= 7:
			edge = MuTheme.ITEM_BORDER_ENHANCED
		if not item.get("exc", []).is_empty():
			edge = MuTheme.EXCELLENT
		var box := _box(Color("191717") if id == 0 else Color("2d241b"), edge)
		b.add_theme_stylebox_override("disabled", box)
		b.add_theme_stylebox_override("normal", box)
		var path := "res://assets/ui/icons/item_%d.png" % id
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.icon = load(path) if id > 0 and ResourceLoader.exists(path) else null
		b.text = ServerRules.item_name(id).left(3) if id > 0 and not b.icon else ""
		var badge := b.get_node_or_null("Badge") as Label
		if badge == null:
			badge = Label.new()
			badge.name = "Badge"
			badge.mouse_filter = MOUSE_FILTER_IGNORE
			badge.add_theme_constant_override("outline_size", 5)
			badge.add_theme_font_size_override("font_size", 14)
			badge.add_theme_color_override("font_color", Color.WHITE)
			b.add_child(badge)
			badge.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
			badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			badge.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			badge.offset_right = -3
		var n := int(item.get("count", 1))
		badge.text = str(n) if n > 1 else ("+%d" % level if level > 0 else "")
	host.custom_minimum_size = Vector2(0, ceilf(pos / 8.0) * height)
