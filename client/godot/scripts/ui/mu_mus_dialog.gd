## APK shell: a1_mus_dialog — title bar + content + confirm / connect-service (own logic).
extends Control

const MuTheme = preload("res://scripts/ui/mu_theme.gd")

var _on_close: Callable = Callable()
var _on_confirm: Callable = Callable()
var _on_connect: Callable = Callable()

func _ready() -> void:
	_apply_chrome()
	if has_node("Bg"):
		var bg := get_node("Bg") as Control
		if bg:
			bg.gui_input.connect(_on_bg_input)
	if has_node("%ConfirmBtn"):
		(%ConfirmBtn as Button).pressed.connect(_on_confirm_pressed)
	if has_node("%ConnectBtn"):
		(%ConnectBtn as Button).pressed.connect(_on_connect_pressed)

func _apply_chrome() -> void:
	var panel := get_node_or_null("Center/Panel") as PanelContainer
	if panel:
		panel.add_theme_stylebox_override("panel", MuTheme.panel_style())
	var title := get_node_or_null("%Title") as Label
	if title:
		var tf := MuTheme.title_font()
		if tf:
			title.add_theme_font_override("font", tf)
		title.add_theme_font_size_override("font_size", MuTheme.FS_H2)
		title.add_theme_color_override("font_color", Color(0.894, 0.843, 0.784))
	var body := get_node_or_null("%Body") as Label
	if body:
		var bf := MuTheme.body_font()
		if bf:
			body.add_theme_font_override("font", bf)
		body.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
		body.add_theme_color_override("font_color", Color(0.894, 0.843, 0.784))
	var confirm := get_node_or_null("%ConfirmBtn") as Button
	if confirm:
		confirm.add_theme_stylebox_override("normal", MuTheme.button_box("secondary"))
		confirm.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
		confirm.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
		confirm.add_theme_color_override("font_color", Color(0.894, 0.843, 0.784))
	var connect := get_node_or_null("%ConnectBtn") as Button
	if connect:
		connect.add_theme_stylebox_override("normal", MuTheme.button_box("primary"))
		connect.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
		connect.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
		connect.add_theme_color_override("font_color", Color(0.173, 0.169, 0.149))

func configure(title: String = "提示", body: String = "", show_connect: bool = true) -> void:
	if has_node("%Title"):
		(%Title as Label).text = title if not title.is_empty() else "提示"
	if has_node("%Body"):
		var t := body.strip_edges()
		(%Body as Label).text = t if not t.is_empty() else "请确认后继续。"
	if has_node("%ConnectBtn"):
		(%ConnectBtn as Button).visible = show_connect

func set_on_close(cb: Callable) -> void:
	_on_close = cb

func set_on_confirm(cb: Callable) -> void:
	_on_confirm = cb

func set_on_connect(cb: Callable) -> void:
	_on_connect = cb

func _on_confirm_pressed() -> void:
	if _on_confirm.is_valid():
		_on_confirm.call()
	else:
		GameApp.toast.emit("已确认")
	_dismiss()

func _on_connect_pressed() -> void:
	if _on_connect.is_valid():
		_on_connect.call()
	else:
		GameApp.toast.emit("联系客服（本地提示，无 SDK）")
	_dismiss()

func _on_bg_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_dismiss()
	elif event is InputEventScreenTouch and event.pressed:
		_dismiss()

func _dismiss() -> void:
	if _on_close.is_valid():
		_on_close.call()
	queue_free()
