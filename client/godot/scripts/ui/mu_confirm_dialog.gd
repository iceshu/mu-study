## MU confirm dialog — layout from APK a1_mus_dialog.xml; callbacks are own logic.
extends Control

const MuTheme = preload("res://scripts/ui/mu_theme.gd")

@onready var title: Label = %Title
@onready var content: Label = %Content
@onready var confirm_btn: Button = %ConfirmBtn
@onready var secondary_btn: Button = %SecondaryBtn

var _on_confirm: Callable = Callable()
var _on_secondary: Callable = Callable()
var _on_dismiss: Callable = Callable()

func configure(p_title: String, p_body: String, confirm_text: String = "确定", secondary_text: String = "取消", on_confirm: Callable = Callable(), on_secondary: Callable = Callable(), on_dismiss: Callable = Callable()) -> void:
	title.text = p_title
	content.text = p_body
	confirm_btn.text = confirm_text
	secondary_btn.text = secondary_text
	_on_confirm = on_confirm
	_on_secondary = on_secondary
	_on_dismiss = on_dismiss
	secondary_btn.visible = not secondary_text.strip_edges().is_empty()

func _ready() -> void:
	_apply_chrome()
	if not confirm_btn.pressed.is_connected(_on_confirm_pressed):
		confirm_btn.pressed.connect(_on_confirm_pressed)
	if not secondary_btn.pressed.is_connected(_on_secondary_pressed):
		secondary_btn.pressed.connect(_on_secondary_pressed)
	var bg := get_node_or_null("Bg") as ColorRect
	if bg != null and not bg.gui_input.is_connected(_on_bg_input):
		bg.gui_input.connect(_on_bg_input)

func _apply_chrome() -> void:
	var panel := get_node_or_null("Panel") as PanelContainer
	if panel:
		panel.add_theme_stylebox_override("panel", MuTheme.panel_style())
	if title:
		title.add_theme_font_override("font", MuTheme.title_font())
		title.add_theme_font_size_override("font_size", MuTheme.FS_H2)
		title.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	if content:
		content.add_theme_font_size_override("font_size", MuTheme.FS_BODY)
		content.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
	if confirm_btn:
		confirm_btn.add_theme_stylebox_override("normal", MuTheme.button_box("primary"))
		confirm_btn.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
		confirm_btn.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
		confirm_btn.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	if secondary_btn:
		secondary_btn.add_theme_stylebox_override("normal", MuTheme.button_box("secondary"))
		secondary_btn.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
		secondary_btn.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
		secondary_btn.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)

func _on_confirm_pressed() -> void:
	var cb := _on_confirm
	_close()
	if cb.is_valid():
		cb.call()

func _on_secondary_pressed() -> void:
	var cb := _on_secondary
	_close()
	if cb.is_valid():
		cb.call()

func _on_bg_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var cb := _on_dismiss
		_close()
		if cb.is_valid():
			cb.call()

func _close() -> void:
	if is_inside_tree():
		queue_free()
