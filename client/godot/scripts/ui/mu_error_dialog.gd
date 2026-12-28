## APK shell: r1_error_msg_dialog / r1_dynamic_guide_dialog — title + message + OK.
## Own toast/callback logic; no RiverSDK.
extends Control

const MuTheme = preload("res://scripts/ui/mu_theme.gd")

var _on_confirm: Callable = Callable()
var _on_close: Callable = Callable()

@onready var _title: Label = %Title
@onready var _msg: Label = %Message
@onready var _ok: Button = %OkBtn
@onready var _title_bar: ColorRect = %TitleBar

func _ready() -> void:
	_apply_chrome()
	z_index = 52
	if _ok and not _ok.pressed.is_connected(_on_ok_pressed):
		_ok.pressed.connect(_on_ok_pressed)
	var bg := get_node_or_null("Bg") as Control
	if bg and not bg.gui_input.is_connected(_on_bg_input):
		bg.gui_input.connect(_on_bg_input)

func configure(title: String = "Error", message: String = "发生错误", ok_text: String = "OK") -> void:
	if _title:
		_title.text = title if not title.strip_edges().is_empty() else "Error"
	if _msg:
		_msg.text = message if not message.strip_edges().is_empty() else "发生错误"
	if _ok:
		_ok.text = ok_text if not ok_text.strip_edges().is_empty() else "OK"

func set_on_confirm(cb: Callable) -> void:
	_on_confirm = cb

func set_on_close(cb: Callable) -> void:
	_on_close = cb

func _apply_chrome() -> void:
	var panel := get_node_or_null("Center/Panel") as PanelContainer
	if panel:
		panel.add_theme_stylebox_override("panel", MuTheme.panel_style())
	if _title_bar:
		_title_bar.color = Color(0.75, 0.18, 0.16, 1.0)
	if _title:
		var tf := MuTheme.title_font()
		if tf:
			_title.add_theme_font_override("font", tf)
		_title.add_theme_font_size_override("font_size", MuTheme.FS_H2)
		_title.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	if _msg:
		var bf := MuTheme.body_font()
		if bf:
			_msg.add_theme_font_override("font", bf)
		_msg.add_theme_font_size_override("font_size", MuTheme.FS_BODY)
		_msg.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
	if _ok:
		_ok.add_theme_stylebox_override("normal", MuTheme.button_box("primary"))
		_ok.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
		_ok.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
		_ok.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)

func _on_ok_pressed() -> void:
	if _on_confirm.is_valid():
		_on_confirm.call()
	else:
		GameApp.toast.emit("已关闭错误提示")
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
