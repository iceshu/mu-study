extends Control

## APK shell: a1_sdk_dialog_tip (title + scroll body + 拒絕/同意). Own mark_tip_dialog_seen logic.
const MuTheme = preload("res://scripts/ui/mu_theme.gd")

var _on_confirm: Callable = Callable()
var _on_cancel: Callable = Callable()

@onready var title_label: Label = %Title
@onready var content_label: Label = %Content
@onready var cancel_btn: Button = %CancelBtn
@onready var confirm_btn: Button = %ConfirmBtn

func _ready() -> void:
	_apply_chrome()
	z_index = 40

func configure(
	title: String = "服務條款與隱私條款",
	body: String = "",
	cancel_text: String = "拒絕",
	confirm_text: String = "同意",
	on_confirm: Callable = Callable(),
	on_cancel: Callable = Callable(),
) -> void:
	_on_confirm = on_confirm
	_on_cancel = on_cancel
	if title_label:
		title_label.text = title
	if content_label and not body.is_empty():
		content_label.text = body
	if cancel_btn:
		cancel_btn.text = cancel_text
	if confirm_btn:
		confirm_btn.text = confirm_text

func _apply_chrome() -> void:
	var bg := get_node_or_null("Bg") as ColorRect
	if bg:
		bg.color = Color(0.0, 0.0, 0.0, 0.72)
	var panel := get_node_or_null("Panel") as PanelContainer
	if panel:
		panel.add_theme_stylebox_override("panel", MuTheme.panel_style())
	if title_label:
		title_label.add_theme_font_override("font", MuTheme.title_font())
		title_label.add_theme_font_size_override("font_size", MuTheme.FS_H2)
		title_label.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	if content_label:
		content_label.add_theme_font_override("font", MuTheme.body_font())
		content_label.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
		content_label.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
	if cancel_btn:
		MuTheme.apply_chrome_button(cancel_btn, "secondary")
	if confirm_btn:
		MuTheme.apply_chrome_button(confirm_btn, "primary")

func _style_btn(button: Button, kind: String) -> void:
	button.add_theme_stylebox_override("normal", MuTheme.button_box(kind))
	button.add_theme_stylebox_override("focus", MuTheme.button_box(kind))
	button.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
	button.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
	button.add_theme_color_override("font_color", MuTheme.TEXT_GOLD if kind == "primary" else MuTheme.TEXT_MAIN)

func _on_bg_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_finish_cancel()

func _on_cancel_pressed() -> void:
	_finish_cancel()

func _on_confirm_pressed() -> void:
	var cb := _on_confirm
	queue_free()
	if cb.is_valid():
		cb.call()

func _finish_cancel() -> void:
	var cb := _on_cancel
	queue_free()
	if cb.is_valid():
		cb.call()
