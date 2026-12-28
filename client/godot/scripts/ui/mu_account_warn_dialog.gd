extends Control

## APK shell: a1_sdk_dialog_account_warn (orange title + body + 确定/联系客服).
## Own logic: toast for support contact; no third-party SDK.
const MuTheme = preload("res://scripts/ui/mu_theme.gd")

const DEFAULT_TITLE := "即将封停提示"
const DEFAULT_BODY := "亲爱的勇士，系统检测到您有退费行为，为保障游戏公平性，系统将于指定时间对您的帐号进行封禁。建议您及时联系客服进行补款，以免造成损失。"

var _on_confirm: Callable = Callable()
var _on_support: Callable = Callable()

@onready var title_label: Label = %Title
@onready var content_label: Label = %Content
@onready var confirm_btn: Button = %ConfirmBtn
@onready var support_btn: Button = %SupportBtn
@onready var title_bar: ColorRect = %TitleBar

func _ready() -> void:
	_apply_chrome()
	z_index = 40

func configure(
	title: String = DEFAULT_TITLE,
	body: String = DEFAULT_BODY,
	confirm_text: String = "确定",
	support_text: String = "联系客服",
	on_confirm: Callable = Callable(),
	on_support: Callable = Callable(),
) -> void:
	_on_confirm = on_confirm
	_on_support = on_support
	if title_label:
		title_label.text = title
	if content_label:
		content_label.text = body
	if confirm_btn:
		confirm_btn.text = confirm_text
	if support_btn:
		support_btn.text = support_text

func _apply_chrome() -> void:
	var panel := get_node_or_null("Panel") as PanelContainer
	if panel:
		panel.add_theme_stylebox_override("panel", MuTheme.panel_style())
	if title_bar:
		title_bar.color = Color(0.92, 0.48, 0.12, 1.0)
	if title_label:
		title_label.add_theme_font_override("font", MuTheme.title_font())
		title_label.add_theme_font_size_override("font_size", MuTheme.FS_H2)
		title_label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 1.0))
	if content_label:
		content_label.add_theme_font_override("font", MuTheme.body_font())
		content_label.add_theme_font_size_override("font_size", MuTheme.FS_BODY)
		content_label.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
	if confirm_btn:
		_style_btn(confirm_btn, "primary")
	if support_btn:
		_style_btn(support_btn, "secondary")

func _style_btn(button: Button, kind: String) -> void:
	button.add_theme_stylebox_override("normal", MuTheme.button_box(kind))
	button.add_theme_stylebox_override("focus", MuTheme.button_box(kind))
	button.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
	button.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
	button.add_theme_color_override("font_color", MuTheme.TEXT_GOLD if kind == "primary" else MuTheme.TEXT_MAIN)

func _on_bg_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_finish_confirm()

func _on_confirm_pressed() -> void:
	_finish_confirm()

func _on_support_pressed() -> void:
	var cb := _on_support
	if cb.is_valid():
		cb.call()
	else:
		GameApp.toast.emit("请联系客服处理帐号问题")

func _finish_confirm() -> void:
	var cb := _on_confirm
	queue_free()
	if cb.is_valid():
		cb.call()
