## APK shell: a1_sdk floatview (circle menu + hide remind + hidden bar).
## Own logic only — no SDK floatview / RiverSDK.
extends Control

const MuTheme = preload("res://scripts/ui/mu_theme.gd")

## Default menu entries (label, toast stub). Red-dot flags via configure().
const DEFAULT_ITEMS: Array[Dictionary] = [
	{"id": "account", "name": "账号", "toast": "账号中心（占位），不走 SDK"},
	{"id": "gift", "name": "礼包", "toast": "礼包入口（占位），不走 SDK"},
	{"id": "cs", "name": "客服", "toast": "客服（占位），不走 SDK"},
	{"id": "hide", "name": "隐藏", "toast": ""},
]

var _on_close: Callable = Callable()
var _items: Array[Dictionary] = []
var _red_dots: Dictionary = {}  ## id -> bool
var _expanded := false
var _hidden := false

var _fab: Button
var _menu: HBoxContainer
var _remind: Control
var _hidden_bar: Control
var _remind_title: Label
var _remind_body: Label

func _ready() -> void:
	_fab = get_node_or_null("%FabBtn") as Button
	_menu = get_node_or_null("%CircleMenu") as HBoxContainer
	_remind = get_node_or_null("%RemindPanel") as Control
	_hidden_bar = get_node_or_null("%HiddenBar") as Control
	_remind_title = get_node_or_null("%RemindTitle") as Label
	_remind_body = get_node_or_null("%RemindBody") as Label
	_apply_chrome()
	if _fab:
		_fab.pressed.connect(_on_fab_pressed)
	var dismiss := get_node_or_null("%RemindDismiss") as Button
	if dismiss:
		dismiss.pressed.connect(_on_remind_dismiss)
	var confirm := get_node_or_null("%RemindConfirm") as Button
	if confirm:
		confirm.pressed.connect(_on_remind_confirm)
	var restore := get_node_or_null("%HiddenBarBtn") as Button
	if restore:
		restore.pressed.connect(_on_restore_pressed)
	var bg := get_node_or_null("Bg") as Control
	if bg:
		bg.gui_input.connect(_on_bg_input)
	if _items.is_empty():
		configure()
	_sync_visibility()

func _apply_chrome() -> void:
	if _fab:
		_fab.add_theme_stylebox_override("normal", MuTheme.button_box("primary"))
		_fab.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
		_fab.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
		_fab.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	var remind_panel := get_node_or_null("%RemindPanel/Inner") as PanelContainer
	if remind_panel:
		remind_panel.add_theme_stylebox_override("panel", MuTheme.panel_style())
	if _remind_title:
		var tf := MuTheme.title_font()
		if tf:
			_remind_title.add_theme_font_override("font", tf)
		_remind_title.add_theme_font_size_override("font_size", MuTheme.FS_H2)
		_remind_title.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	if _remind_body:
		_remind_body.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
		_remind_body.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
	for path in ["%RemindConfirm", "%RemindDismiss", "%HiddenBarBtn"]:
		var b := get_node_or_null(path) as Button
		if b == null:
			continue
		var kind := "primary" if "Confirm" in path or "Hidden" in path else "secondary"
		b.add_theme_stylebox_override("normal", MuTheme.button_box(kind))
		b.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
		b.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
		b.add_theme_color_override("font_color", MuTheme.TEXT_GOLD if kind == "primary" else MuTheme.TEXT_MAIN)
	var bar := get_node_or_null("%HiddenBar") as PanelContainer
	if bar:
		var s := StyleBoxFlat.new()
		s.bg_color = Color(0.09, 0.072, 0.062, 0.94)
		s.set_content_margin_all(10)
		bar.add_theme_stylebox_override("panel", s)

## items: optional override of DEFAULT_ITEMS; red_dots: {id: bool}.
func configure(items: Array = [], red_dots: Dictionary = {}) -> void:
	_items.clear()
	if items.is_empty():
		for it in DEFAULT_ITEMS:
			_items.append(it.duplicate())
	else:
		for it in items:
			if it is Dictionary:
				_items.append((it as Dictionary).duplicate())
	_red_dots = red_dots.duplicate()
	_rebuild_menu()
	if _remind_title:
		_remind_title.text = "隐藏浮动菜单"
	if _remind_body:
		_remind_body.text = "执行后，在下一次启动游戏前不再显示浮动菜单"

func set_on_close(cb: Callable) -> void:
	_on_close = cb

func _rebuild_menu() -> void:
	if _menu == null:
		return
	for c in _menu.get_children():
		_menu.remove_child(c)
		c.queue_free()
	for it in _items:
		var id := str(it.get("id", ""))
		var cell := VBoxContainer.new()
		cell.alignment = BoxContainer.ALIGNMENT_CENTER
		cell.add_theme_constant_override("separation", 4)
		var icon_wrap := Control.new()
		icon_wrap.custom_minimum_size = Vector2(52, 52)
		var icon_btn := Button.new()
		icon_btn.name = "Item_" + id
		icon_btn.text = str(it.get("name", "?")).substr(0, 1)
		icon_btn.set_anchors_preset(Control.PRESET_FULL_RECT)
		icon_btn.focus_mode = Control.FOCUS_NONE
		icon_btn.add_theme_stylebox_override("normal", MuTheme.button_box("secondary"))
		icon_btn.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
		icon_btn.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
		icon_btn.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
		icon_btn.pressed.connect(_on_item_pressed.bind(id))
		icon_wrap.add_child(icon_btn)
		if bool(_red_dots.get(id, false)):
			var dot := ColorRect.new()
			dot.color = Color(1.0, 0.25, 0.25, 1.0)
			dot.custom_minimum_size = Vector2(10, 10)
			dot.size = Vector2(10, 10)
			dot.position = Vector2(40, 2)
			dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon_wrap.add_child(dot)
		cell.add_child(icon_wrap)
		var lab := Label.new()
		lab.text = str(it.get("name", ""))
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lab.add_theme_font_size_override("font_size", MuTheme.FS_TINY)
		lab.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
		cell.add_child(lab)
		_menu.add_child(cell)

func _sync_visibility() -> void:
	if _fab:
		_fab.visible = not _hidden
	if _menu:
		_menu.visible = (not _hidden) and _expanded
	if _remind:
		_remind.visible = false
	if _hidden_bar:
		_hidden_bar.visible = _hidden
	var bg := get_node_or_null("Bg") as Control
	if bg:
		# Dim only while menu expanded or remind open.
		bg.visible = _expanded or (_remind != null and _remind.visible)
		bg.mouse_filter = Control.MOUSE_FILTER_STOP if bg.visible else Control.MOUSE_FILTER_IGNORE

func _on_fab_pressed() -> void:
	_expanded = not _expanded
	_sync_visibility()

func _on_item_pressed(id: String) -> void:
	if id == "hide":
		_show_remind()
		return
	for it in _items:
		if str(it.get("id", "")) == id:
			var msg := str(it.get("toast", ""))
			if not msg.is_empty():
				GameApp.toast.emit(msg)
			break
	_expanded = false
	_sync_visibility()

func _show_remind() -> void:
	_expanded = false
	if _remind:
		_remind.visible = true
	var bg := get_node_or_null("Bg") as Control
	if bg:
		bg.visible = true
		bg.mouse_filter = Control.MOUSE_FILTER_STOP
	if _menu:
		_menu.visible = false

func _on_remind_dismiss() -> void:
	if _remind:
		_remind.visible = false
	_sync_visibility()

func _on_remind_confirm() -> void:
	_hidden = true
	_expanded = false
	if _remind:
		_remind.visible = false
	GameApp.toast.emit("浮动菜单已隐藏（占位），不走 SDK")
	_sync_visibility()

func _on_restore_pressed() -> void:
	_hidden = false
	_expanded = false
	GameApp.toast.emit("浮动菜单已恢复（占位）")
	_sync_visibility()

func _on_bg_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		if not (event is InputEventScreenTouch and event.pressed):
			return
	if _remind and _remind.visible:
		return  # only dismiss via buttons
	_expanded = false
	_sync_visibility()

func dismiss_shell() -> void:
	if _on_close.is_valid():
		_on_close.call()
	queue_free()
