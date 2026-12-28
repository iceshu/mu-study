extends Control
class_name ShopUI

# Standalone overlay; no dependency on the concurrently redesigned HUD.
# Skin only: 3-col icon grid + ornate detail pane. Purchase wire stays unchanged.
const MuTheme = preload("res://scripts/ui/mu_theme.gd")
const SLOT_MIN := 48.0
const DETAIL_ICON_BG := Color(0.10, 0.05, 0.07, 0.94)
const ATTR_ORANGE := Color(1.0, 0.55, 0.28)
const REQ_TITLE := Color(1.0, 0.78, 0.35)

var shop_id: int = 1
var selling: bool = false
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
	panel.add_theme_stylebox_override("panel", MuTheme.panel_style())
	add_child(panel)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 6)
	panel.add_child(layout)
	var header := HBoxContainer.new()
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
	var close_btn := Button.new()
	close_btn.text = "✕"
	MuTheme.apply_close_button(close_btn)
	close_btn.custom_minimum_size = Vector2(48, 44)
	close_btn.pressed.connect(func() -> void: hide())
	header.add_child(close_btn)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	layout.add_child(tabs)
	_buy_tab_btn = _button(tabs, "购买", func() -> void: set_tab(false))
	_sell_tab_btn = _button(tabs, "出售", func() -> void: set_tab(true))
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
	quantity = SpinBox.new()
	quantity.min_value = 1
	quantity.max_value = 999
	quantity.value = 1
	quantity.custom_minimum_size = Vector2(72, 40)
	quantity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var counts := HBoxContainer.new()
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
	quantity.value_changed.connect(func(_value: float) -> void: _cancel_confirmation())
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
	gold_label = _label("")
	gold_label.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	gold_row.add_child(gold_label)
	message = _label("")
	message.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	layout.add_child(message)
	resized.connect(_fit)
	GameApp.inventory.changed.connect(_inventory_changed)
	GameApp.shop_result.connect(_result)
	GameApp.toast.connect(_toast)
	_fit()
	hide()

func _detail_frame_style() -> StyleBox:
	# Shop-only baked frame (tools/bake_shop_detail_frame.py): corner gems removed
	# at asset time. Shared detail_frame.png stays untouched for item_detail.
	var tex := MuTheme.chrome_tex("detail_frame_shop.png")
	if tex == null:
		tex = MuTheme.chrome_tex("detail_frame.png")
	if tex == null:
		return MuTheme.panel_style()
	var box := StyleBoxTexture.new()
	box.texture = tex
	box.texture_margin_left = 24
	box.texture_margin_top = 24
	box.texture_margin_right = 24
	box.texture_margin_bottom = 24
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
		box.modulate_color = Color(1.15, 1.05, 0.75, 1.0) if state != "disabled" else Color(0.7, 0.65, 0.55, 1.0)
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
	var max_w := minf(size.x - (16.0 if short else 24.0), 920.0)
	var max_h := minf(size.y - (12.0 if short else 24.0), 610.0)
	panel.size = Vector2(max_w, max_h)
	panel.position = (size - panel.size) / 2.0
	if detail_host != null:
		var detail_w := 250.0 if short or narrow else 300.0
		detail_w = minf(detail_w, maxf(200.0, panel.size.x * 0.42))
		detail_host.custom_minimum_size.x = detail_w
		# Keep scroll content width inside frame (content margin 16×2).
		if detail != null:
			detail.custom_minimum_size.x = maxf(160.0, detail_w - 40.0)
	if detail_icon_frame != null:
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
func open_shop(id: int) -> void:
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

func set_tab(sell: bool) -> void:
	selling = sell
	selected = -1
	if _buy_tab_btn != null:
		MuTheme.apply_chrome_button(_buy_tab_btn, "secondary" if selling else "primary")
	if _sell_tab_btn != null:
		MuTheme.apply_chrome_button(_sell_tab_btn, "primary" if selling else "secondary")
	if _quick_sell_btn != null:
		_quick_sell_btn.visible = selling
	_rebuild()
	_update_detail()

func _sell_all_white_gear() -> void:
	if pending or waiting_sync or not selling:
		return
	var sold := 0
	var total_gold := 0
	var slots: Array = GameApp.inventory.bag.keys()
	for slot in slots:
		var item: Dictionary = GameApp.inventory.bag.get(slot, {})
		if item.is_empty():
			continue
		var tpl_id := int(item.get("tplId", 0))
		if ServerRules.item_type(tpl_id) != "equip":
			continue
		if int(item.get("lvl", 0)) > 0 or bool(item.get("luck", false)):
			continue
		var exc_raw: Variant = item.get("exc", [])
		if exc_raw is Array and not (exc_raw as Array).is_empty():
			continue
		var unit := ServerRules.sell_price(tpl_id)
		if unit <= 0:
			continue
		var cnt := maxi(1, int(item.get("count", 1)))
		if GameApp.send_shop_sell(int(slot), cnt):
			sold += 1
			total_gold += unit * cnt
	if sold == 0:
		_toast("背包里没有可出售的白装（+1/幸运/卓越均已保留）")
	else:
		_toast("已批量出售 %d 件白装，预计获得 %d 金币" % [sold, total_gold])

func _icon(tpl_id: int) -> Texture2D:
	var path := "res://assets/ui/icons/item_%d.png" % tpl_id
	return load(path) if ResourceLoader.exists(path) else null

func _clear_rows() -> void:
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	_slot_buttons.clear()

func _rebuild() -> void:
	_clear_rows()
	gold_label.text = "%s" % GameApp.inventory.gold
	var entries: Dictionary = GameApp.inventory.bag if selling else ServerRules.SHOPS.get(shop_id, {})
	var side := _slot_side()
	for key in entries:
		var tpl_id: int = int(entries[key].get("tplId", 0)) if selling else int(key)
		var count: int = int(entries[key].get("count", 1)) if selling else 1
		var sample: Dictionary = entries[key] if selling else {"tplId": tpl_id}
		var slot := _make_slot(int(key), tpl_id, sample, count, side)
		rows.add_child(slot)
		_slot_buttons[int(key)] = slot
	if entries.is_empty():
		rows.add_child(_label("背包暂无物品"))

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
		caption.add_theme_constant_override("outline_size", 2)
		caption.add_theme_color_override("font_outline_color", MuTheme.FONT_OUTLINE)
		caption.add_theme_color_override("font_color", ItemAttrView.title_color(sample) if not selling else MuTheme.TEXT_GOLD)
		var short_name := ServerRules.item_name(tpl_id)
		if short_name.length() > 6:
			short_name = short_name.substr(0, 6)
		var price_val := ServerRules.sell_price(tpl_id) if selling else int(ServerRules.SHOPS.get(shop_id, {}).get(key, 0))
		caption.text = "%s\n%d金" % [short_name, price_val] if price_val > 0 else short_name
		btn.add_child(caption)
	if selling and count > 1:
		var badge := Label.new()
		badge.name = "Count"
		badge.text = "×%d" % count
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		MuTheme.apply_tiny_outlined(badge, 5)
		badge.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		badge.offset_left = -28
		badge.offset_top = -18
		btn.add_child(badge)
	btn.pressed.connect(select_item.bind(key))
	btn.tooltip_text = ItemAttrView.compact_text(sample) if selling else ServerRules.item_name(tpl_id)
	return btn

func _apply_slot_style(btn: Button, is_sel: bool, sample: Dictionary) -> void:
	var box := MuTheme.slot_style(is_sel)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var styled: StyleBoxTexture = box.duplicate() if box is StyleBoxTexture else MuTheme.slot_style(is_sel)
		if state == "hover" and styled is StyleBoxTexture:
			(styled as StyleBoxTexture).modulate_color = Color(1.12, 1.08, 0.95, 1.0)
		btn.add_theme_stylebox_override(state, styled)
	if is_sel:
		btn.add_theme_color_override("font_color", MuTheme.GOLD_HI)
	else:
		btn.add_theme_color_override("font_color", ItemAttrView.title_color(sample))

func _refresh_slot_styles() -> void:
	var entries: Dictionary = GameApp.inventory.bag if selling else ServerRules.SHOPS.get(shop_id, {})
	for key in _slot_buttons:
		var btn: Button = _slot_buttons[key]
		if not is_instance_valid(btn):
			continue
		var sample: Dictionary = entries.get(key, {"tplId": key}) if selling else {"tplId": int(key)}
		if not selling and entries.has(key):
			sample = {"tplId": int(key)}
		_apply_slot_style(btn, int(key) == selected, sample)

func select_item(key: int) -> void:
	selected = key
	_refresh_slot_styles()
	_update_detail()

func _selected_tpl() -> int:
	return int(GameApp.inventory.bag.get(selected, {}).get("tplId", 0)) if selling else selected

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
	var head := ItemAttrView.compact_text(sample) if selling else ServerRules.item_name(tpl_id)
	detail_text.text = "%s\n%s\n%s %d 金 / 件" % [head, ServerRules.item_stats(tpl_id), "售出" if selling else "买入", _unit_price()]

func _update_detail() -> void:
	_cancel_confirmation()
	var tpl_id := _selected_tpl()
	var valid := tpl_id > 0
	detail_icon.texture = _icon(tpl_id) if valid else null
	var sample2: Dictionary = GameApp.inventory.bag.get(selected, {}) if selling else {"tplId": tpl_id}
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
	quantity.editable = not selling
	quantity.max_value = int(GameApp.inventory.bag.get(selected, {}).get("count", 1)) if selling else 999
	quantity.value = quantity.max_value if selling else 1
	var unit := _unit_price()
	if selling:
		action.text = "出售整组"
	else:
		action.text = "购买  %d 金" % unit if valid else "购买"
	action.disabled = not valid or pending or waiting_sync or (selling and unit <= 0)
	gold_label.text = "%s" % GameApp.inventory.gold

func _unit_price() -> int:
	return ServerRules.sell_price(_selected_tpl()) if selling else int(ServerRules.SHOPS.get(shop_id, {}).get(selected, 0))

func _cancel_confirmation() -> void:
	if confirm_button != null:
		confirm_button.hide()
		confirmation.text = ""
		if action != null:
			action.show()

func show_confirmation() -> void:
	if selected < 0 or pending or waiting_sync:
		return
	confirmation.text = "%s ×%d，共 %d 金？" % ["出售" if selling else "购买", int(quantity.value), _unit_price() * int(quantity.value)]
	action.hide()
	confirm_button.show()

func confirm_trade() -> void:
	if selected < 0 or pending or waiting_sync:
		return
	var sent := GameApp.send_shop_sell(selected, int(quantity.value)) if selling else GameApp.send_shop_buy(shop_id, selected, int(quantity.value))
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
	waiting_sync = bool(payload.get("ok", false))
	_update_detail()

func _inventory_changed() -> void:
	waiting_sync = false
	if selling and not GameApp.inventory.bag.has(selected):
		selected = -1
	_rebuild()
	_update_detail()

func _toast(text: String) -> void:
	if visible:
		last_message = text
		message.text = text
