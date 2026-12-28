## APK shell: a1_sdk_pop_account_list + a1_sdk_item_account_list (own logic, no SDK).
extends Control

const MuTheme = preload("res://scripts/ui/mu_theme.gd")

signal account_picked(account: String)
signal account_deleted(account: String)

var _on_close: Callable = Callable()
var _list: VBoxContainer
var _accounts: PackedStringArray = PackedStringArray()

func _ready() -> void:
	_apply_chrome()
	if has_node("%AccountList"):
		_list = %AccountList as VBoxContainer
	if has_node("Bg"):
		var bg := get_node("Bg") as Control
		if bg:
				if not bg.gui_input.is_connected(_on_bg_input):
					bg.gui_input.connect(_on_bg_input)
	if has_node("%CloseBtn"):
			var close_btn := %CloseBtn as Button
			# Scene may already wire pressed -> _dismiss; avoid double-connect errors.
			if close_btn and not close_btn.pressed.is_connected(_dismiss):
				close_btn.pressed.connect(_dismiss)
	_rebuild()

func _apply_chrome() -> void:
	var panel := get_node_or_null("Center/Panel") as PanelContainer
	if panel:
		panel.add_theme_stylebox_override("panel", MuTheme.panel_style())
	var title := get_node_or_null("Center/Panel/Margin/VBox/Title") as Label
	if title:
		var tf := MuTheme.title_font()
		if tf:
			title.add_theme_font_override("font", tf)
		title.add_theme_font_size_override("font_size", MuTheme.FS_H2)
		title.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	for path in ["Center/Panel/Margin/VBox/CloseBtn"]:
		var b := get_node_or_null(path) as Button
		if b == null:
			continue
		b.add_theme_stylebox_override("normal", MuTheme.button_box("secondary"))
		b.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
		b.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
		b.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)

## accounts: remembered local accounts; empty uses a few placeholders for preview.
func configure(accounts: PackedStringArray = PackedStringArray()) -> void:
	if accounts.is_empty():
		_accounts = PackedStringArray(["demo_user", "hero01", "test_mu"])
	else:
		_accounts = accounts.duplicate()
	if _list == null and has_node("%AccountList"):
		_list = %AccountList as VBoxContainer
	_rebuild()

func set_on_close(cb: Callable) -> void:
	_on_close = cb

func _rebuild() -> void:
	if _list == null:
		return
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var body := MuTheme.body_font()
	for acc in _accounts:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var pick := Button.new()
		pick.text = str(acc)
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pick.focus_mode = Control.FOCUS_NONE
		pick.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if body:
			pick.add_theme_font_override("font", body)
		pick.add_theme_font_size_override("font_size", MuTheme.FS_BODY)
		pick.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
		pick.add_theme_stylebox_override("normal", MuTheme.button_box("secondary"))
		pick.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
		pick.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
		pick.pressed.connect(_on_pick.bind(str(acc)))
		row.add_child(pick)
		var del := Button.new()
		del.text = "刪"
		del.focus_mode = Control.FOCUS_NONE
		del.custom_minimum_size = Vector2(64, 40)
		del.add_theme_stylebox_override("normal", MuTheme.button_box("destructive"))
		del.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
		del.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
		del.add_theme_color_override("font_color", MuTheme.TEXT_WARN)
		del.pressed.connect(_on_delete.bind(str(acc)))
		row.add_child(del)
		_list.add_child(row)
	if _accounts.is_empty():
		var empty := Label.new()
		empty.text = "暂无已保存账号"
		empty.add_theme_color_override("font_color", MuTheme.TEXT_MUTED)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_list.add_child(empty)

func _on_pick(account: String) -> void:
	account_picked.emit(account)
	GameApp.toast.emit("已选择账号：%s" % account)
	_dismiss()

func _on_delete(account: String) -> void:
	var next := PackedStringArray()
	for a in _accounts:
		if str(a) != account:
			next.append(str(a))
	_accounts = next
	account_deleted.emit(account)
	GameApp.toast.emit("已删除本地账号：%s" % account)
	_rebuild()

func _on_bg_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_dismiss()
	elif event is InputEventScreenTouch and event.pressed:
		_dismiss()

func _dismiss() -> void:
	if _on_close.is_valid():
		_on_close.call()
	queue_free()
