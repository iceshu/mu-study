# APK a1_sdk_dialog_register.xml → Godot shell; submit goes to GameApp.register_account via login_ui.
extends Control

const MuTheme = preload("res://scripts/ui/mu_theme.gd")

var _on_submit: Callable = Callable()
var _on_cancel: Callable = Callable()
var _agree := true

@onready var _account: LineEdit = %AccountEdit
@onready var _password: LineEdit = %PasswordEdit
@onready var _confirm: LineEdit = %ConfirmEdit
@onready var _agree_btn: CheckButton = %AgreeBtn
@onready var _tip: Label = %TipLabel

func _ready() -> void:
	_apply_chrome()
	if _agree_btn:
		_agree_btn.button_pressed = _agree
		_agree_btn.toggled.connect(_on_agree_toggled)

func configure(on_submit: Callable = Callable(), on_cancel: Callable = Callable()) -> void:
	_on_submit = on_submit
	_on_cancel = on_cancel

func _apply_chrome() -> void:
	var panel := get_node_or_null("Center/Panel") as PanelContainer
	if panel:
		panel.add_theme_stylebox_override("panel", MuTheme.panel_style())
	var title := get_node_or_null("Center/Panel/Margin/VBox/Title") as Label
	if title:
		title.add_theme_font_override("font", MuTheme.title_font())
		title.add_theme_font_size_override("font_size", MuTheme.FS_H2)
		title.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	for path in ["Center/Panel/Margin/VBox/BtnRow/RegisterBtn", "Center/Panel/Margin/VBox/BtnRow/CancelBtn"]:
		var b := get_node_or_null(path) as Button
		if b:
			var kind := "primary" if path.ends_with("RegisterBtn") else "secondary"
			b.add_theme_stylebox_override("normal", MuTheme.button_box(kind))
			b.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
			b.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
			b.add_theme_color_override("font_color", MuTheme.TEXT_GOLD if kind == "primary" else MuTheme.TEXT_MAIN)
			# P2-1: 主 CTA 触摸目标 ≥44（註冊）。
			b.custom_minimum_size.y = 44

func _on_agree_toggled(pressed: bool) -> void:
	_agree = pressed

func _set_tip(msg: String) -> void:
	if _tip:
		_tip.text = msg
		_tip.modulate = MuTheme.TEXT_WARN

func _on_register_pressed() -> void:
	var account := ""
	var password := ""
	var confirm := ""
	if _account:
		account = _account.text.strip_edges()
	if _password:
		password = _password.text
	if _confirm:
		confirm = _confirm.text
	if account.length() < 3:
		_set_tip("請輸入帳號（至少 3 字）")
		return
	if password.length() < 6:
		_set_tip("請輸入密碼（至少 6 位）")
		return
	if password != confirm:
		_set_tip("兩次密碼不一致")
		return
	if not _agree:
		_set_tip("請先勾選同意條款")
		return
	if _on_submit.is_valid():
		_on_submit.call(account, password)
	queue_free()

func _on_cancel_pressed() -> void:
	if _on_cancel.is_valid():
		_on_cancel.call()
	queue_free()

func _on_bg_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_on_cancel_pressed()
