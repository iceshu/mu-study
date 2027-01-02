extends Control
class_name ShopUI

# Standalone overlay; no dependency on the concurrently redesigned HUD.
# Buy, sell and redeem share the grid and a fixed quote footer.
const MuTheme = preload("res://scripts/ui/mu_theme.gd")
const SLOT_MIN := 48.0
const DETAIL_ICON_BG := Color(0.10, 0.05, 0.07, 0.94)
const ATTR_ORANGE := Color(1.0, 0.55, 0.28)
const REQ_TITLE := Color(1.0, 0.78, 0.35)

var shop_id: int = 1
var selling := false
var redeeming := false
var receipt_tab: Button
var compare: Label
var presets: HBoxContainer
var counts: HBoxContainer
var refill: Button
var tabs: HBoxContainer
var header: HBoxContainer
var selected: int = -1 # tplId on buy, bag slot on sell
var pending: bool = false
var waiting_sync: bool = false
var last_message: String = ""
var panel: PanelContainer
var scroll: ScrollContainer
var rows: GridContainer
var detail: VBoxContainer
var detail_scroll: ScrollContainer
var detail_footer: VBoxContainer
var detail_host: Control
var gold_label: Label
var message: Label
var quantity: SpinBox
var action: Button
var confirm_button: Button
var confirmation: Label
var detail_icon: TextureRect
var detail_icon_frame: PanelContainer
var detail_name: Label
var detail_attrs: GridContainer
var detail_reqs: VBoxContainer
var detail_desc: Label
var detail_text: Label # compat for older probes
var gold_row: HBoxContainer
var content_row: HBoxContainer
var _buy_tab_btn: Button
var _sell_tab_btn: Button
var _quick_sell_btn: Button
var batch_confirm: ConfirmationDialog
var _slot_buttons: Dictionary = {} # key -> Button

func _ready() -> void:
	z_index = 22
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var theme := Theme.new()
	MuTheme.apply_widget_theme(theme)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var kind := "secondary"
		if state == "hover":
			kind = "hover"
		elif state == "pressed":
			kind = "pressed"
		elif state == "focus":
			kind = "primary"
		elif state == "disabled":
			kind = "disabled"
		var box := MuTheme.button_box(kind)
		box.set_content_margin_all(8)
		box.modulate_color *= Color(0.47, 0.39, 0.42)
		theme.set_stylebox(state, "Button", box)
	self.theme = theme
	var shade := ColorRect.new()
	shade.color = MuTheme.PANEL_SHADE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	shade.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			hide()
		elif event is InputEventScreenTouch and event.pressed:
			hide()
	)
	panel = PanelContainer.new()
	var frame := MuTheme.panel_style()
	frame.modulate_color = Color("472c29")
	panel.add_theme_stylebox_override("panel", frame)
	add_child(panel)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 6)
	panel.add_child(layout)
	header = HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	layout.add_child(header)
	var title := _label("商 店  /  MERCHANT", MuTheme.FS_H1)
	var title_font := MuTheme.title_font()
	if title_font != null:
		title.add_theme_font_override("font", title_font)
	title.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	title.add_theme_constant_override("outline_size", 4)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	MuTheme.style_title(title)
	panel.draw.connect(func() -> void: MuTheme.draw_panel_crest(panel, Rect2(Vector2.ZERO, panel.size)))
	var close_btn := Button.new()
	close_btn.text = "✕"
	MuTheme.apply_close_button(close_btn)
	close_btn.custom_minimum_size = Vector2(48, 44)
	close_btn.pressed.connect(func() -> void: hide())
	header.add_child(close_btn)
	tabs = HBoxContainer.new()
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.add_theme_constant_override("separation", 8)
	layout.add_child(tabs)
	_buy_tab_btn = _button(tabs, "购买", func() -> void: set_tab(false))
	_sell_tab_btn = _button(tabs, "出售", func() -> void: set_tab(true))
	receipt_tab = _button(tabs, "回购", func(): set_tab(false, true))
	_quick_sell_btn = _button(tabs, "一键卖白装", _sell_all_white_gear)
	_quick_sell_btn.name = "QuickSellWhiteButton"
	_quick_sell_btn.visible = false
	content_row = HBoxContainer.new()
	content_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_row.add_theme_constant_override("separation", 10)
	layout.add_child(content_row)
	scroll = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.resized.connect(_resize_slots)
	content_row.add_child(scroll)
	rows = GridContainer.new()
	rows.columns = 3
	rows.add_theme_constant_override("h_separation", 6)
	rows.add_theme_constant_override("v_separation", 6)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	# Detail: ornate frame host → scrollable body + fixed footer (buy + gold always visible).
	detail_host = Control.new()
	detail_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_host.custom_minimum_size.x = 280
	detail_host.clip_contents = true
	content_row.add_child(detail_host)
	var detail_panel := PanelContainer.new()
	detail_panel.name = "DetailPanel"
	detail_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	detail_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_panel.clip_contents = true
	detail_panel.add_theme_stylebox_override("panel", _detail_frame_style())
	detail_host.add_child(detail_panel)
	var detail_column := VBoxContainer.new()
	detail_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_column.add_theme_constant_override("separation", 4)
	detail_panel.add_child(detail_column)
	detail_scroll = ScrollContainer.new()
	detail_scroll.name = "DetailScroll"
	detail_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	detail_column.add_child(detail_scroll)
	detail = VBoxContainer.new()
	detail.custom_minimum_size.x = 200
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.add_theme_constant_override("separation", 4)
	detail_scroll.add_child(detail)
	detail_icon_frame = PanelContainer.new()
	detail_icon_frame.custom_minimum_size = Vector2(120, 120)
	detail_icon_frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var icon_bg := StyleBoxFlat.new()
	icon_bg.bg_color = DETAIL_ICON_BG
	icon_bg.set_border_width_all(1)
	icon_bg.border_color = MuTheme.GOLD_DIM
	icon_bg.set_content_margin_all(8)
	detail_icon_frame.add_theme_stylebox_override("panel", icon_bg)
	detail.add_child(detail_icon_frame)
	detail_icon = TextureRect.new()
	detail_icon.custom_minimum_size = Vector2(96, 96)
	detail_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	detail_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	detail_icon_frame.add_child(detail_icon)
	detail_name = _label("选择物品查看属性", MuTheme.FS_H2)
	detail_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	detail_name.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	detail_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.add_child(detail_name)
	var divider := Panel.new()
	divider.custom_minimum_size = Vector2(0, 10)
	divider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	divider.add_theme_stylebox_override("panel", MuTheme.attr_divider_style())
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	divider.visible = MuTheme.chrome_tex("attr_divider.png") != null
	detail.add_child(divider)
	detail_attrs = GridContainer.new()
	detail_attrs.columns = 2
	detail_attrs.add_theme_constant_override("h_separation", 12)
	detail_attrs.add_theme_constant_override("v_separation", 2)
	detail_attrs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.add_child(detail_attrs)
	var req_title := _label("需求", MuTheme.FS_BODY)
	req_title.add_theme_color_override("font_color", REQ_TITLE)
	if title_font != null:
		req_title.add_theme_font_override("font", title_font)
	detail.add_child(req_title)
	detail_reqs = VBoxContainer.new()
	detail_reqs.add_theme_constant_override("separation", 2)
	detail_reqs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.add_child(detail_reqs)
	detail_desc = _label("")
	detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_desc.add_theme_color_override("font_color", MuTheme.TEXT_SUB)
	detail_desc.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	detail_desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.add_child(detail_desc)
	detail_text = _label("")
	detail_text.visible = false
	detail_text.name = "DetailTextCompat"
	detail.add_child(detail_text)
	# Fixed footer: quantity + buy/confirm + gold — never scrolled away.
	detail_footer = VBoxContainer.new()
	detail_footer.name = "DetailFooter"
	detail_footer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_footer.size_flags_vertical = Control.SIZE_SHRINK_END
	detail_footer.add_theme_constant_override("separation", 4)
	detail_column.add_child(detail_footer)
	compare = _label("", MuTheme.FS_SMALL)
	compare.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	compare.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	detail_footer.add_child(compare)
	presets = HBoxContainer.new()
	detail_footer.add_child(presets)
	_button(presets, "10瓶", func(): quantity.value = 10)
	_button(presets, "50瓶", func(): quantity.value = 50)
	refill = _button(presets, "补足", func(): quantity.value = _refill_count())
	quantity = SpinBox.new()
	quantity.min_value = 1
	quantity.max_value = 999
	quantity.value = 1
	quantity.custom_minimum_size = Vector2(72, 40)
	quantity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	counts = HBoxContainer.new()
	counts.add_theme_constant_override("separation", 4)
	counts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_footer.add_child(counts)
	counts.add_child(quantity)
	var minus_btn := _button(counts, "−", func() -> void: quantity.value -= 1)
	minus_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	minus_btn.custom_minimum_size = Vector2(44, 40)
	var plus_btn := _button(counts, "+", func() -> void: quantity.value += 1)
	plus_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	plus_btn.custom_minimum_size = Vector2(44, 40)
	quantity.value_changed.connect(func(_value: float) -> void:
		_cancel_confirmation()
		_quote())
	action = _button(detail_footer, "购买", show_confirmation)
	_style_gold_cta(action)
	confirmation = _label("")
	confirmation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	confirmation.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_footer.add_child(confirmation)
	confirm_button = _button(detail_footer, "确认交易", confirm_trade)
	_style_gold_cta(confirm_button)
	confirm_button.hide()
	gold_row = HBoxContainer.new()
	gold_row.add_theme_constant_override("separation", 8)
	gold_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_footer.add_child(gold_row)
	var gold_icon := Panel.new()
	gold_icon.custom_minimum_size = Vector2(18, 18)
	var gstyle := StyleBoxFlat.new()
	gstyle.bg_color = MuTheme.GOLD
	gstyle.set_corner_radius_all(9)
	gstyle.border_width_left = 1
	gstyle.border_width_top = 1
	gstyle.border_width_right = 1
	gstyle.border_width_bottom = 1
	gstyle.border_color = MuTheme.GOLD_HI
	gold_icon.add_theme_stylebox_override("panel", gstyle)
	gold_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gold_row.add_child(gold_icon)
	gold_label = _label("", MuTheme.FS_SMALL)
	gold_label.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	gold_row.add_child(gold_label)
	message = _label("")
	message.clip_text = true
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	layout.add_child(message)
	resized.connect(_fit)
	GameApp.inventory.changed.connect(_inventory_changed)
	GameApp.shop_result.connect(_result)
	GameApp.toast.connect(_toast)
	_fit()
	hide()

func _detail_frame_style() -> StyleBox:
	var box := MuTheme.panel_style()
	# Thin stone/gold rim leaves the existing detail column's content room.
	box.modulate_color = Color("312427")
	box.texture_margin_left = 12
	box.texture_margin_top = 12
	box.texture_margin_right = 12
	box.texture_margin_bottom = 12
	# Extra bottom content pad so the gold balance clears the ornate rim
	# (16px left the "金" glyph half-covered by scrollwork).
	box.content_margin_left = 16
	box.content_margin_top = 16
	box.content_margin_right = 16
	box.content_margin_bottom = 28
	return box

func _style_gold_cta(btn: Button) -> void:
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var kind := "primary"
		if state == "hover":
			kind = "hover"
		elif state == "pressed":
			kind = "pressed"
		var box := MuTheme.button_box(kind)
		box.set_content_margin_all(10)
		box.modulate_color = Color("ac6250") if state != "disabled" else Color("52484a")
		btn.add_theme_stylebox_override(state, box)
	btn.add_theme_color_override("font_color", MuTheme.GOLD_HI)
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.98, 0.85))
	btn.add_theme_color_override("font_pressed_color", MuTheme.TEXT_GOLD)
	btn.add_theme_color_override("font_disabled_color", MuTheme.TEXT_MUTED)
	btn.custom_minimum_size.y = 44

func _label(text: String, font_size: int = MuTheme.FS_BODY) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	return label

func _button(parent: Node, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(64, 44)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func _fit() -> void:
	if panel == null:
		return
	var short := size.y <= 420.0
	var narrow := size.x <= 900.0
	if short and size.x >= 720:
		if tabs.get_parent() != header:
			tabs.reparent(header, false)
			header.move_child(tabs, 1)
	elif tabs.get_parent() == header:
		tabs.reparent(header.get_parent(), false)
		header.get_parent().move_child(tabs, 1)
	var max_w := minf(size.x - (16.0 if short else 24.0), 920.0)
	var max_h := minf(size.y - (12.0 if short else 24.0), 610.0)
	panel.size = Vector2(max_w, max_h)
	panel.position = (size - panel.size) / 2.0
	if detail_host != null:
		var detail_w := 300.0 if short or narrow else 320.0
		detail_w = minf(detail_w, maxf(200.0, panel.size.x * 0.42))
		detail_host.custom_minimum_size.x = detail_w
		# Keep scroll content width inside frame (content margin 16×2).
		if detail != null:
			detail.custom_minimum_size.x = maxf(160.0, detail_w - 40.0)
	if detail_icon_frame != null:
		_compact_detail()
		detail_icon_frame.visible = not short
		var icon_side := 64.0 if short else 100.0
		detail_icon_frame.custom_minimum_size = Vector2(icon_side, icon_side)
		if detail_icon != null:
			detail_icon.custom_minimum_size = Vector2(icon_side - 16.0, icon_side - 16.0)
	if detail != null:
		detail.add_theme_constant_override("separation", 2 if short else 4)
	if detail_footer != null:
		detail_footer.add_theme_constant_override("separation", 2 if short else 4)
	_resize_slots()
	call_deferred("_resize_slots")

func _slot_side() -> float:
	# Fill the left column width with 3 equal square cells (rows may scroll).
	var grid_scroll: Control = rows.get_parent() as Control if rows != null else null
	if grid_scroll == null or grid_scroll.size.x <= 1.0:
		var short := size.y <= 420.0
		return 44.0 if short else SLOT_MIN
	var sep_h := float(rows.get_theme_constant("h_separation"))
	var by_w := (grid_scroll.size.x - sep_h * 2.0) / 3.0
	# Cap so a short viewport still shows ~3 rows without tiny icons.
	if grid_scroll.size.y > 1.0:
		var sep_v := float(rows.get_theme_constant("v_separation"))
		var by_h3 := (grid_scroll.size.y - sep_v * 2.0) / 3.0
		by_w = minf(by_w, maxf(by_h3, 56.0))
	return maxf(44.0, by_w)

func _resize_slots() -> void:
	var side := _slot_side()
	var show_caption := side >= 72.0
	for key in _slot_buttons:
		var btn: Button = _slot_buttons[key]
		if not is_instance_valid(btn):
			continue
		btn.custom_minimum_size = Vector2(side, side)
		var art := btn.get_node_or_null("ItemArt") as Control
		if art:
			art.offset_bottom = -36 if show_caption else -8
		var cap := btn.get_node_or_null("SlotCaption") as Control
		if cap:
			cap.visible = show_caption

# Call after add_child(). NPC context is required because the wire uses npcId.
var quotes := {}

func _apply_quotes(data: Array) -> void:
	quotes.clear()
	for q in data:
		quotes[int(q.tplId)] = q

func _sell_price(id: int) -> int:
	return int(quotes.get(id, {}).get("sell", ServerRules.sell_price(id)))

func _buy_price(id: int) -> int:
	return int(quotes.get(id, {}).get("buy", ServerRules.SHOPS.get(shop_id, {}).get(id, 0)))

func open_shop(id: int, data: Array = []) -> void:
	_apply_quotes(data)
	if not ServerRules.SHOPS.has(id):
		return
	shop_id = id
	if int(ServerRules.NPC_SHOPS.get(GameApp.shop_npc_id, 0)) != id:
		GameApp.shop_npc_id = int(GameApp.shop_buy_payload(id, 0, 1).npcId)
	last_message = ""
	message.text = ""
	show()
	_fit()
	set_tab(false)
	_fit()
	call_deferred("_resize_slots")

func set_tab(sell: bool, receipts := false) -> void:
	selling = sell
	redeeming = receipts
	scroll.scroll_vertical = 0
	MuTheme.apply_chrome_button(receipt_tab, "primary" if redeeming else "secondary")
	selected = -1
	if _buy_tab_btn != null:
		MuTheme.apply_chrome_button(_buy_tab_btn, "secondary" if selling or redeeming else "primary")
	if _sell_tab_btn != null:
		MuTheme.apply_chrome_button(_sell_tab_btn, "primary" if selling else "secondary")
	for tab in [_buy_tab_btn, _sell_tab_btn, receipt_tab]:
		var active := receipt_tab if redeeming else (_sell_tab_btn if selling else _buy_tab_btn)
		if tab != active:
			tab.get_theme_stylebox("normal").modulate_color = Color("684442")
	if _quick_sell_btn != null:
		_quick_sell_btn.visible = selling
	_rebuild()
	if not selling and not redeeming:
		for id in _entries():
			if _potion(id) and (selected < 0 or _stock(id) < _stock(selected)):
				selected = id
	elif redeeming and not _entries().is_empty():
		selected = _entries().keys()[0]
	_refresh_slot_styles()
	_update_detail()

func _sell_all_white_gear() -> void:
	if pending or waiting_sync or not selling:
		return
	var inv = GameApp.inventory
	var slots: Array = inv.batch_slots(false, true)
	if slots.is_empty():
		_toast("没有可出售的未锁定白装")
		return
	var total_gold := 0
	for slot in slots:
		total_gold += ServerRules.sell_price(inv.bag[slot].tplId)
	var token: String = inv.bag_token
	if batch_confirm:
		batch_confirm.queue_free()
	batch_confirm = ConfirmationDialog.new()
	batch_confirm.title = "批量出售"
	batch_confirm.ok_button_text = "确认出售"
	batch_confirm.cancel_button_text = "取消"
	preload("res://scripts/ui/bag_preview.gd").fill(batch_confirm, "未强化白装 · 仅保留最近 12 组回购", slots, total_gold)
	batch_confirm.confirmed.connect(func():
		if not selling or token != inv.bag_token or slots != inv.batch_slots(false, true):
			_toast("背包已变化，请重新确认")
			return
		GameApp.send_batch(slots, false, true))
	add_child(batch_confirm)
	batch_confirm.popup_centered(Vector2i(424, 280))

func _icon(tpl_id: int) -> Texture2D:
	var path := "res://assets/ui/icons/item_%d.png" % tpl_id
	return load(path) if ResourceLoader.exists(path) else null

func _clear_rows() -> void:
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	_slot_buttons.clear()

func _entries() -> Dictionary:
	if redeeming:
		return GameApp.inventory.buybacks
	return GameApp.inventory.bag if selling else ServerRules.SHOPS.get(shop_id, {})

func _rebuild() -> void:
	_clear_rows()
	receipt_tab.text = "回购 · %d" % GameApp.inventory.buybacks.size()
	var entries := _entries()
	var side := _slot_side()
	for key in entries:
		var sample: Dictionary = entries[key] if selling or redeeming else {"tplId": key}
		var tpl_id := int(sample.tplId)
		var count := int(sample.get("count", 1))
		var slot := _make_slot(int(key), tpl_id, sample, count, side)
		rows.add_child(slot)
		_slot_buttons[int(key)] = slot
	if entries.is_empty():
		rows.add_child(_label("暂无回购物品" if redeeming else "背包暂无物品"))

func _make_slot(key: int, tpl_id: int, sample: Dictionary, count: int, side: float) -> Button:
	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(side, side)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.clip_contents = true
	btn.text = ""
	var is_sel := key == selected
	_apply_slot_style(btn, is_sel, sample)
	var art := TextureRect.new()
	art.name = "ItemArt"
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.offset_left = 8
	art.offset_top = 6
	art.offset_right = -8
	art.offset_bottom = -36 if side >= 72.0 else -8
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.texture = _icon(tpl_id)
	btn.add_child(art)
	if true:
		var caption := Label.new()
		caption.name = "SlotCaption"
		caption.visible = side >= 72.0
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		caption.offset_left = 6
		caption.offset_right = -6
		caption.offset_top = -38
		caption.offset_bottom = -7
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		caption.clip_text = true
		caption.add_theme_constant_override("line_spacing", -3)
		caption.add_theme_font_size_override("font_size", MuTheme.FS_TINY)
		caption.add_theme_constant_override("outline_size", 4)
		caption.add_theme_color_override("font_outline_color", MuTheme.FONT_OUTLINE)
		caption.add_theme_color_override("font_color", MuTheme.GOLD_HI if selling else ItemAttrView.title_color(sample))
		var short_name := ServerRules.item_name(tpl_id)
		if short_name.length() > 6:
			short_name = short_name.substr(0, 6)
		var price_val := _sell_price(tpl_id) if selling else _buy_price(tpl_id)
		if redeeming:
			price_val = int(sample.price)
			short_name = str(ItemAttrView.title_info(sample).text)
		var price_text := "%d 金/件" % price_val if price_val > 0 else "不可出售"
		if redeeming:
			price_text = "整组 %d 金" % price_val
		caption.text = short_name + "\n" + price_text
		btn.add_child(caption)
	if (selling or redeeming) and count > 1:
		var badge := Label.new()
		badge.name = "Count"
		badge.text = "×%d" % count
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		MuTheme.apply_tiny_outlined(badge, 5)
		badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		badge.offset_left = -40
		badge.offset_top = 5
		btn.add_child(badge)
	btn.pressed.connect(select_item.bind(key))
	btn.tooltip_text = ItemAttrView.compact_text(sample) if selling or redeeming else ServerRules.item_name(tpl_id)
	return btn

func _apply_slot_style(btn: Button, is_sel: bool, sample: Dictionary) -> void:
	var box := MuTheme.slot_style(is_sel)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var styled: StyleBoxTexture = box.duplicate() if box is StyleBoxTexture else MuTheme.slot_style(is_sel)
		styled.modulate_color = Color("886543") if is_sel else Color("443a40")
		if state == "hover":
			styled.modulate_color *= 1.2
		btn.add_theme_stylebox_override(state, styled)
	if is_sel:
		btn.add_theme_color_override("font_color", MuTheme.GOLD_HI)
	else:
		btn.add_theme_color_override("font_color", ItemAttrView.title_color(sample))

func _refresh_slot_styles() -> void:
	var entries := _entries()
	for key in _slot_buttons:
		var btn: Button = _slot_buttons[key]
		if not is_instance_valid(btn):
			continue
		var sample: Dictionary = entries[key] if selling or redeeming else {"tplId": int(key)}
		_apply_slot_style(btn, int(key) == selected, sample)

func select_item(key: int) -> void:
	selected = key
	_refresh_slot_styles()
	_update_detail()

func _selected_tpl() -> int:
	if not _entries().has(selected):
		return 0
	return int(_entries()[selected].tplId) if selling or redeeming else selected

func _clear_container(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

func _attr_line(text: String, color: Color) -> Label:
	var line := _label(text, MuTheme.FS_SMALL if size.y <= 420.0 else MuTheme.FS_BODY)
	line.add_theme_color_override("font_color", color)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return line

func _fill_attrs_and_reqs(tpl_id: int, sample: Dictionary) -> void:
	_clear_container(detail_attrs)
	_clear_container(detail_reqs)
	var data := ServerRules.item_data(tpl_id)
	var attr_pairs: Array = []
	if data.has("atkMin"):
		var lo := int(data.atkMin)
		var hi := int(data.get("atkMax", lo))
		attr_pairs.append(["攻击", "%d–%d" % [lo, hi]])
	elif data.has("atk"):
		attr_pairs.append(["攻击", "%d" % int(data.atk)])
	for pair in [["matk", "魔攻"], ["def", "防御"], ["speed", "攻速"], ["amount", "恢复"]]:
		if data.has(pair[0]):
			attr_pairs.append([pair[1], "%d" % int(data[pair[0]])])
	var lvl := int(sample.get("lvl", 0))
	if lvl > 0:
		attr_pairs.append(["强化", "+%d" % lvl])
	if attr_pairs.is_empty():
		detail_attrs.add_child(_attr_line("—", MuTheme.TEXT_MUTED))
	else:
		for pair2 in attr_pairs:
			var cell := HBoxContainer.new()
			cell.add_theme_constant_override("separation", 4)
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var name_l := _attr_line(str(pair2[0]), MuTheme.TEXT_MAIN)
			var val_l := _attr_line(str(pair2[1]), ATTR_ORANGE if str(pair2[0]) != "强化" else MuTheme.ATTR_ENHANCE)
			val_l.add_theme_color_override("font_color", MuTheme.TEXT_GOLD if str(pair2[0]) in ["攻击", "魔攻", "防御"] else val_l.get_theme_color("font_color"))
			# Gold numbers / orange-red bonus: attack/def gold; recover/speed orange.
			if str(pair2[0]) in ["攻速", "恢复"]:
				val_l.add_theme_color_override("font_color", ATTR_ORANGE)
			elif str(pair2[0]) != "强化":
				val_l.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
			cell.add_child(name_l)
			cell.add_child(val_l)
			detail_attrs.add_child(cell)
	var req_bits: PackedStringArray = []
	if data.has("reqLevel"):
		req_bits.append("等级 %d" % int(data.reqLevel))
	var stat_reqs: PackedStringArray = []
	for pair3 in [["reqStr", "力量"], ["reqAgi", "敏捷"], ["reqEne", "智力"]]:
		if data.has(pair3[0]):
			stat_reqs.append("%s %d" % [pair3[1], int(data[pair3[0]])])
	if not stat_reqs.is_empty():
		req_bits.append("、".join(stat_reqs))
	var allowed: PackedStringArray = []
	for c in data.get("classes", []):
		allowed.append(ServerRules.class_name_of(int(c)))
	if not allowed.is_empty():
		req_bits.append("职业 " + "/".join(allowed))
	if req_bits.is_empty():
		detail_reqs.add_child(_attr_line("无特殊需求", MuTheme.ATTR_REQ_OK))
	else:
		for bit in req_bits:
			detail_reqs.add_child(_attr_line(bit, MuTheme.ATTR_REQ_OK))
	var desc := str(data.get("desc", ""))
	if desc.is_empty():
		var parts: PackedStringArray = []
		var itype := str(data.get("type", ""))
		var slot := str(data.get("slot", ""))
		if itype == "equip" and not slot.is_empty():
			parts.append("装备 · %s" % slot)
		elif not itype.is_empty():
			parts.append(itype)
		var stats := ServerRules.item_stats(tpl_id)
		if not stats.is_empty():
			parts.append(stats)
		desc = " · ".join(parts)
	detail_desc.text = desc
	# Compat probe text: name + stats + unit price line (same info as before).
	var head := ItemAttrView.compact_text(sample) if selling or redeeming else ServerRules.item_name(tpl_id)
	detail_text.text = "%s\n%s\n%s %d 金 / 件" % [head, ServerRules.item_stats(tpl_id), "回购" if redeeming else ("售出" if selling else "买入"), _unit_price()]

func _update_detail() -> void:
	_cancel_confirmation()
	var tpl_id := _selected_tpl()
	var valid := tpl_id > 0
	detail_icon.texture = _icon(tpl_id) if valid else null
	var sample2: Dictionary = _entries().get(selected, {}) if selling or redeeming else {"tplId": tpl_id}
	detail_scroll.scroll_vertical = 0
	if valid:
		var info := ItemAttrView.title_info(sample2)
		detail_name.text = str(info.text)
		detail_name.add_theme_color_override("font_color", info.color)
		_fill_attrs_and_reqs(tpl_id, sample2)
	else:
		detail_name.text = "选择物品查看属性"
		detail_name.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
		_clear_container(detail_attrs)
		_clear_container(detail_reqs)
		detail_desc.text = ""
		detail_text.text = "选择物品查看属性"
		detail_text.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
	counts.visible = valid and not selling and not redeeming
	presets.visible = counts.visible and _potion(tpl_id)
	quantity.max_value = int(sample2.get("count", 1)) if selling or redeeming else 999
	quantity.value = quantity.max_value if selling or redeeming else 1
	compare.visible = valid
	if valid:
		var retail := 0
		for offers in ServerRules.SHOPS.values():
			if offers.has(tpl_id):
				retail = int(offers[tpl_id])
		if not selling and not redeeming:
			retail = _unit_price()
		var store_price := "%d 金" % retail if retail else "—"
		compare.text = "单件   店价 %s   /   售出 %d 金" % [store_price, _sell_price(tpl_id)]
		if quotes.has(tpl_id) and _buy_price(tpl_id) > 0:
			compare.text = "基价 %d · 现价 %d · 售出 %d" % [int(quotes[tpl_id].base), _buy_price(tpl_id), _sell_price(tpl_id)]
		if redeeming:
			compare.text = "原售出价 %d 金 × %d   ·   整组回购" % [_unit_price(), int(quantity.value)]
	if presets.visible:
		var n := _refill_count()
		refill.text = "补 %d" % n if n else "补足"
		refill.disabled = n == 0
	_compact_detail()
	_quote()

func _compact_detail() -> void:
	# On phones the recommendation already names the potion; avoid a clipped
	# duplicate heading above the fixed quote when the presets are visible.
	detail_scroll.visible = not (size.y <= 420 and presets.visible)
	if not detail_scroll.visible:
		detail_footer.size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER
	else:
		detail_footer.size_flags_vertical = Control.SIZE_SHRINK_END

func _potion(id: int) -> bool:
	return ServerRules.item_type(id) in ["hp", "mp"]

func _stock(id: int) -> int:
	var total := 0
	for item in GameApp.inventory.bag.values():
		if int(item.tplId) == id:
			total += int(item.count)
	return total

func _room(tpl_id: int) -> int:
	var inv = GameApp.inventory
	# Match inventory.go stacks(): some jewel templates omit the stack field.
	var kind := str(ServerRules.item_data(tpl_id).get("type", ""))
	var stack := 99 if kind in ["hp", "mp", "jewel", "horn", "treasure", "charm", "essence"] else 1
	var room: int = (inv.capacity - inv.bag.size()) * stack
	for item in inv.bag.values():
		if int(item.tplId) == tpl_id:
			room += maxi(0, stack - int(item.count))
	return room

func _buy_limit() -> int:
	var budget := int(GameApp.inventory.gold / maxi(1, _unit_price()))
	return mini(999, mini(_room(selected), budget))

func _refill_count() -> int:
	return maxi(0, mini(50 - _stock(selected), _buy_limit()))

func _quote() -> void:
	var verb := "回购" if redeeming else ("出售" if selling else "购买")
	var n := int(quantity.value)
	var tpl := _selected_tpl()
	var gold: int = GameApp.inventory.gold
	gold_label.text = "余额  %d 金" % gold
	action.text = verb
	action.disabled = true
	if tpl <= 0:
		message.text = "最近 12 组可按原价回购，离线清空" if selling or redeeming else "选择商品查看属性与价格"
		return
	var total := int(_entries()[selected].price) if redeeming else _unit_price() * n
	var reason := ""
	if selling and GameApp.inventory.locked(_entries()[selected]):
		reason = "物品已锁定"
	elif total <= 0:
		reason = "不可出售"
	elif not selling and gold < total:
		reason = "金币不足"
	elif not selling and _room(tpl) < n:
		reason = "背包空间不足"
	action.text = "%s ×%d   ·   %d 金" % [verb, n, total]
	action.disabled = pending or waiting_sync or not reason.is_empty()
	if reason.is_empty():
		gold_label.text = "余额  %d → %d 金" % [gold, gold + total if selling else gold - total]
	else:
		last_message = reason
		gold_label.text += "  ·  还差 %d 金" % (total - gold) if reason == "金币不足" else "  ·  " + reason
	if selling or redeeming:
		message.text = "整组回购 %d 金  ·  仅保留最近 12 组，离线清空" % total
		if selling and not reason.is_empty():
			message.text = reason
	elif presets.visible:
		var stock := _stock(tpl)
		message.text = "%s  ·  库存 %d → %d 瓶  ·  建议备足 50 瓶  ·  最多可买 %d 瓶" % [ServerRules.item_name(tpl), stock, stock + n, _buy_limit()]
	else:
		message.text = "数量可直接输入  ·  本次最多可买 %d 件" % _buy_limit()

func _unit_price() -> int:
	if redeeming:
		var receipt: Dictionary = _entries().get(selected, {})
		return int(receipt.get("price", 0)) / int(receipt.get("count", 1))
	return _sell_price(_selected_tpl()) if selling else _buy_price(selected)

func _cancel_confirmation() -> void:
	if confirm_button != null:
		confirm_button.hide()
		confirmation.hide()
		confirmation.text = ""
		if action != null:
			action.show()

func show_confirmation() -> void:
	if action.disabled:
		return
	confirmation.show()
	confirmation.text = detail_name.text + "  " + action.text + "？"
	action.hide()
	confirm_button.show()

func confirm_trade() -> void:
	if action.disabled or not confirm_button.visible or not visible:
		return
	var sent := false
	if redeeming:
		sent = GameApp.send_shop_buy(shop_id, -selected, 1)
	elif selling:
		sent = GameApp.send_shop_sell(selected, int(quantity.value), _unit_price())
	else:
		sent = GameApp.send_shop_buy(shop_id, selected, int(quantity.value), _unit_price())
	_cancel_confirmation()
	if not sent:
		return
	pending = true
	action.disabled = true
	_toast("交易处理中…")
	var timer := get_tree().create_timer(8.0)
	timer.timeout.connect(func() -> void:
		if pending:
			pending = false
			_update_detail()
			_toast("交易超时，请等待背包同步后核对")
	)

func _result(payload: Dictionary) -> void:
	if not pending:
		return
	pending = false
	if payload.has("quotes"):
		_apply_quotes(payload.quotes)
		_rebuild()
	waiting_sync = bool(payload.get("ok", false))
	_update_detail()

func _inventory_changed() -> void:
	var completed := waiting_sync
	waiting_sync = false
	if not _entries().has(selected):
		selected = -1
	_rebuild()
	_update_detail()
	if completed:
		_toast("交易成功 · 背包已更新")

func _toast(text: String) -> void:
	if visible:
		last_message = text
		message.text = text
