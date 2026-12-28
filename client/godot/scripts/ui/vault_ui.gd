extends Control

## Dual-pane vault (bag | vault). Reuses BagPanel cell sizing/item text and MuTheme.
## Open via NPC dialog hasVault → 1073; click bag→1074 put, vault→1075 take; 1076 refreshes.
const MuTheme = preload("res://scripts/ui/mu_theme.gd")
const BagPanelScript = preload("res://scripts/ui/bag_panel.gd")
const VAULT_SIZE := 40
## BagPanel._bag_cell reads hud.BAG_FOOTER_H; vault panes have no footer strip.
const BAG_FOOTER_H := 0.0

var npc_id := 0
var bag_helper
var panel: Control
var bag_host: Control
var vault_host: Control
var bag_buttons: Array = []
var vault_buttons: Array = []
var message: Label
var pending := false

func _ready() -> void:
	name = "VaultUI"
	bag_helper = BagPanelScript.new(self)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 30
	var theme := Theme.new()
	theme.default_font_size = MuTheme.FS_BODY
	theme.set_color("font_color", "Label", MuTheme.TEXT_MAIN)
	theme.set_color("font_color", "Button", MuTheme.TEXT_GOLD)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var box := MuTheme.button_box("secondary" if state == "normal" or state == "disabled" else "primary")
		box.set_content_margin_all(4)
		theme.set_stylebox(state, "Button", box)
	self.theme = theme
	var shade := ColorRect.new()
	shade.color = MuTheme.PANEL_SHADE
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	shade.gui_input.connect(func(event: InputEvent) -> void:
		if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed:
			queue_free()
	)
	panel = Control.new()
	panel.mouse_filter = MOUSE_FILTER_STOP
	add_child(panel)
	panel.draw.connect(func() -> void: MuTheme.draw_panel(panel, Rect2(Vector2.ZERO, panel.size)))
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	panel.add_child(margin)
	var layout := VBoxContainer.new()
	margin.add_child(layout)
	var header := HBoxContainer.new()
	layout.add_child(header)
	var title := Label.new()
	title.text = "仓 库  /  VAULT"
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", MuTheme.FS_H2)
	title.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	header.add_child(title)
	var close := Button.new()
	close.text = "✕"
	close.custom_minimum_size = Vector2(44, 44)
	MuTheme.apply_close_button(close)
	close.pressed.connect(queue_free)
	header.add_child(close)
	var hint := Label.new()
	hint.text = "左栏背包点击存入 · 右栏仓库点击取出 · 整格移动"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	hint.add_theme_color_override("font_color", MuTheme.TEXT_SUB)
	layout.add_child(hint)
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 12)
	layout.add_child(columns)
	bag_host = _pane(columns, "背 包")
	vault_host = _pane(columns, "仓 库")
	bag_buttons = _make_slots(bag_host, true)
	vault_buttons = _make_slots(vault_host, false)
	message = Label.new()
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	layout.add_child(message)
	resized.connect(_fit)
	GameApp.inventory.changed.connect(_on_inventory_changed)
	GameApp.vault_sync.connect(_on_vault_sync)
	_fit()
	hide()

func _pane(parent: Node, caption: String) -> Control:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = SIZE_EXPAND_FILL
	col.size_flags_vertical = SIZE_EXPAND_FILL
	parent.add_child(col)
	var label := Label.new()
	label.text = caption
	label.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	label.add_theme_font_size_override("font_size", MuTheme.FS_BODY)
	col.add_child(label)
	var host := Control.new()
	host.size_flags_vertical = SIZE_EXPAND_FILL
	host.size_flags_horizontal = SIZE_EXPAND_FILL
	host.clip_contents = true
	col.add_child(host)
	return host

func _make_slots(host: Control, is_bag: bool) -> Array:
	var buttons: Array = []
	for i in VAULT_SIZE:
		var b := Button.new()
		b.clip_text = true
		b.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
		b.focus_mode = Control.FOCUS_NONE
		host.add_child(b)
		var slot := i
		if is_bag:
			b.pressed.connect(func() -> void: _on_bag_pressed(slot))
		else:
			b.pressed.connect(func() -> void: _on_vault_pressed(slot))
		buttons.append(b)
	return buttons

func _fit() -> void:
	if panel == null:
		return
	panel.size = Vector2(minf(size.x - 16, 980), minf(size.y - 16, 620))
	panel.position = (size - panel.size) / 2
	panel.queue_redraw()
	# Defer cell layout until hosts have real sizes after the panel fit.
	call_deferred("_refresh")

func open_vault(p_npc_id: int) -> void:
	npc_id = int(p_npc_id)
	GameApp.vault_npc_id = npc_id
	show()
	_fit()
	pending = true
	message.text = "打开仓库…"
	if not GameApp.request_vault_open(npc_id):
		# Offline / unit tests inject 1076 via apply_vault_sync; keep UI usable.
		pending = false
		message.text = "离线预览" if GameApp.offline else "无法打开仓库"
		_refresh()

func _on_vault_sync(payload: Dictionary) -> void:
	pending = false
	if not bool(payload.get("ok", false)):
		message.text = str(payload.get("msg", "仓库失败"))
	else:
		message.text = "点击背包存入，点击仓库取出"
	_refresh()

func _on_inventory_changed() -> void:
	_refresh()

func _on_bag_pressed(slot: int) -> void:
	if pending or not visible:
		return
	var item: Dictionary = GameApp.inventory.bag.get(slot, {})
	if item.is_empty():
		return
	pending = true
	message.text = "存入中…"
	if not GameApp.request_vault_put(slot):
		pending = false
		message.text = "存入失败"
		_refresh()

func _on_vault_pressed(slot: int) -> void:
	if pending or not visible:
		return
	var item: Dictionary = GameApp.vault_slots.get(slot, {})
	if item.is_empty():
		return
	pending = true
	message.text = "取出中…"
	if not GameApp.request_vault_take(slot):
		pending = false
		message.text = "取出失败"
		_refresh()

func _refresh() -> void:
	if bag_host == null or vault_host == null:
		return
	_refresh_side(bag_host, bag_buttons, GameApp.inventory.bag)
	_refresh_side(vault_host, vault_buttons, GameApp.vault_slots)

func _refresh_side(host: Control, buttons: Array, items: Dictionary) -> void:
	var rect := Rect2(Vector2.ZERO, host.size)
	var layout_ok := rect.size.x >= 8.0 and rect.size.y >= 8.0
	for i in VAULT_SIZE:
		var b: Button = buttons[i]
		if layout_ok:
			var cell: Rect2 = bag_helper._bag_rect(rect, i)
			b.position = cell.position
			b.size = cell.size
		var item: Dictionary = items.get(i, {})
		if item.is_empty():
			b.text = ""
			b.tooltip_text = ""
			b.disabled = true
			_clear_art(b)
			continue
		b.disabled = pending
		b.tooltip_text = bag_helper._item_text(item)
		var iname: String = ServerRules.item_name(int(item.get("tplId", 0)))
		if iname.length() > 4:
			iname = iname.substr(0, 4)
		var text := iname
		var icount := int(item.get("count", 1))
		if icount > 1:
			text += "\n×%d" % icount
		var lvl := int(item.get("lvl", 0))
		if lvl > 0:
			text += "\n+%d" % lvl
		b.text = text
		_apply_art(b, item)

func _clear_art(b: Button) -> void:
	for child in b.get_children():
		if child is Control:
			child.hide()

func _apply_art(b: Button, item: Dictionary) -> void:
	var path := "res://assets/ui/icons/item_%d.png" % int(item.get("tplId", 0))
	if not ResourceLoader.exists(path):
		_clear_art(b)
		return
	var art := b.get_node_or_null("ItemArt") as TextureRect
	if art == null:
		art = TextureRect.new()
		art.name = "ItemArt"
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		b.add_child(art)
	art.texture = load(path)
	art.position = Vector2(2, 2)
	art.size = Vector2(maxi(24, int(b.size.x) - 4), maxi(24, int(b.size.y) - 4))
	art.show()
	b.text = ""
