## APK shell: r1_sdk_dialog_msg_tip — centered message + confirm.
## Own toast/callback logic; no RiverSDK.
extends Control

const MuTheme = preload("res://scripts/ui/mu_theme.gd")

var _on_confirm: Callable = Callable()
var _on_close: Callable = Callable()

@onready var _content: Label = %Content
@onready var _confirm: Button = %ConfirmBtn

func _ready() -> void:
	_apply_chrome()
	z_index = 48
	if _confirm and not _confirm.pressed.is_connected(_on_confirm_pressed):
		_confirm.pressed.connect(_on_confirm_pressed)
	var bg := get_node_or_null("Bg") as Control
	if bg and not bg.gui_input.is_connected(_on_bg_input):
		bg.gui_input.connect(_on_bg_input)

func configure(message: String = "提示", confirm_text: String = "确定") -> void:
	if _content:
		_content.text = message if not message.strip_edges().is_empty() else "提示"
	if _confirm:
		_confirm.text = confirm_text if not confirm_text.strip_edges().is_empty() else "确定"

func set_on_confirm(cb: Callable) -> void:
	_on_confirm = cb

func set_on_close(cb: Callable) -> void:
	_on_close = cb

func _apply_chrome() -> void:
	var panel := get_node_or_null("Center/Panel") as PanelContainer
	if panel:
		panel.add_theme_stylebox_override("panel", MuTheme.panel_style())
	if _content:
		var bf := MuTheme.body_font()
		if bf:
			_content.add_theme_font_override("font", bf)
		_content.add_theme_font_size_override("font_size", MuTheme.FS_BODY)
		_content.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
	if _confirm:
		_confirm.add_theme_stylebox_override("normal", MuTheme.button_box("primary"))
		_confirm.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
		_confirm.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
		_confirm.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)

func _on_confirm_pressed() -> void:
	if _on_confirm.is_valid():
		_on_confirm.call()
	else:
		GameApp.toast.emit("已确认提示")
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
