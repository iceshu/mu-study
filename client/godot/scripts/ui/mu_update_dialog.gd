extends Control

## APK shell: a1_sdk_update_dialog (title + message + optional hint + 确定/取消). Own toast/logic only.
const MuTheme = preload("res://scripts/ui/mu_theme.gd")

var _on_positive: Callable = Callable()
var _on_negative: Callable = Callable()

@onready var title_label: Label = %Title
@onready var message_label: Label = %Message
@onready var hint_label: Label = %Hint
@onready var positive_btn: Button = %PositiveBtn
@onready var negative_btn: Button = %NegativeBtn

func _ready() -> void:
	_apply_chrome()
	z_index = 40

func configure(
	title: String = "版本更新",
	message: String = "发现新版本，是否前往更新？",
	hint: String = "",
	positive_text: String = "确定",
	negative_text: String = "取消",
	on_positive: Callable = Callable(),
	on_negative: Callable = Callable(),
) -> void:
	_on_positive = on_positive
	_on_negative = on_negative
	if title_label:
		title_label.text = title
	if message_label:
		message_label.text = message
	if hint_label:
		hint_label.text = hint
		hint_label.visible = not hint.strip_edges().is_empty()
	if positive_btn:
		positive_btn.text = positive_text
	if negative_btn:
		negative_btn.text = negative_text
		negative_btn.visible = not negative_text.strip_edges().is_empty()

func _apply_chrome() -> void:
	var panel := get_node_or_null("Panel") as PanelContainer
	if panel:
		panel.add_theme_stylebox_override("panel", MuTheme.panel_style())
	if title_label:
		title_label.add_theme_font_override("font", MuTheme.title_font())
		title_label.add_theme_font_size_override("font_size", MuTheme.FS_H2)
		title_label.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	if message_label:
		message_label.add_theme_font_override("font", MuTheme.body_font())
		message_label.add_theme_font_size_override("font_size", MuTheme.FS_BODY)
		message_label.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
	if hint_label:
		hint_label.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
		hint_label.add_theme_color_override("font_color", MuTheme.TEXT_MUTED)
	if positive_btn:
		_style_btn(positive_btn, "primary")
	if negative_btn:
		_style_btn(negative_btn, "secondary")

func _style_btn(button: Button, kind: String) -> void:
	button.add_theme_stylebox_override("normal", MuTheme.button_box(kind))
	button.add_theme_stylebox_override("focus", MuTheme.button_box(kind))
	button.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
	button.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
	button.add_theme_color_override("font_color", MuTheme.TEXT_GOLD if kind == "primary" else MuTheme.TEXT_MAIN)

func _on_bg_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_finish_negative()

func _on_positive_pressed() -> void:
	var cb := _on_positive
	queue_free()
	if cb.is_valid():
		cb.call()

func _on_negative_pressed() -> void:
	_finish_negative()

func _finish_negative() -> void:
	var cb := _on_negative
	queue_free()
	if cb.is_valid():
		cb.call()
