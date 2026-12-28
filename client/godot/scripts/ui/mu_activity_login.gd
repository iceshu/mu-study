# APK a1_sdk_activity_login.xml → Godot shell; own login/register/guest via callbacks.
extends Control

const MuTheme = preload("res://scripts/ui/mu_theme.gd")

var _on_close: Callable = Callable()
var _on_login: Callable = Callable()
var _on_register: Callable = Callable()
var _on_guest: Callable = Callable()
var _remember := true

@onready var _account: LineEdit = %AccountEdit
@onready var _password: LineEdit = %PasswordEdit
@onready var _remember_btn: CheckButton = %RememberBtn
@onready var _tip: Label = %TipLabel

func _ready() -> void:
	_apply_chrome()
	if _remember_btn:
		_remember_btn.button_pressed = _remember
		if not _remember_btn.toggled.is_connected(_on_remember_toggled):
			_remember_btn.toggled.connect(_on_remember_toggled)

func _on_remember_toggled(pressed: bool) -> void:
	_remember = pressed

func configure(
	on_close: Callable = Callable(),
	on_login: Callable = Callable(),
	on_register: Callable = Callable(),
	on_guest: Callable = Callable(),
	account: String = "",
	password: String = "",
) -> void:
	_on_close = on_close
	_on_login = on_login
	_on_register = on_register
	_on_guest = on_guest
	if _account and not account.is_empty():
		_account.text = account
	if _password and not password.is_empty():
		_password.text = password

func set_on_close(cb: Callable) -> void:
	_on_close = cb

func _apply_chrome() -> void:
	var panel := get_node_or_null("Center/Panel") as PanelContainer
	if panel:
		panel.add_theme_stylebox_override("panel", MuTheme.panel_style())
	var title := get_node_or_null("Center/Panel/Margin/VBox/Title") as Label
	if title:
		title.add_theme_font_override("font", MuTheme.title_font())
		title.add_theme_font_size_override("font_size", MuTheme.FS_H2)
		title.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	var split := get_node_or_null("Center/Panel/Margin/VBox/SplitLabel") as Label
	if split:
		split.add_theme_color_override("font_color", MuTheme.TEXT_MUTED)
		split.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	for path in [
		"Center/Panel/Margin/VBox/BtnRow/LoginBtn",
		"Center/Panel/Margin/VBox/BtnRow/RegisterBtn",
		"Center/Panel/Margin/VBox/CloseBtn",
		"Center/Panel/Margin/VBox/OtherRow/FbBtn",
		"Center/Panel/Margin/VBox/OtherRow/GuestBtn",
	]:
		var b := get_node_or_null(path) as Button
		if b == null:
			continue
		var kind := "primary" if path.ends_with("LoginBtn") else "secondary"
		MuTheme.apply_chrome_button(b, kind)

func _set_tip(msg: String) -> void:
	if _tip:
		_tip.text = msg
		_tip.modulate = MuTheme.TEXT_WARN

func _finish_close() -> void:
	var cb := _on_close
	queue_free()
	if cb.is_valid():
		cb.call()

func _on_close_pressed() -> void:
	_finish_close()

func _on_login_pressed() -> void:
	var account := _account.text.strip_edges() if _account else ""
	var password := _password.text if _password else ""
	if account.length() < 3:
		_set_tip("請輸入帳號（至少 3 字）")
		return
	if password.length() < 6:
		_set_tip("請輸入密碼（至少 6 位）")
		return
	if _on_login.is_valid():
		_on_login.call(account, password, _remember)
		_finish_close()
		return
	GameApp.toast.emit("登入：%s" % account)
	_finish_close()

func _on_register_pressed() -> void:
	var account := _account.text.strip_edges() if _account else ""
	var password := _password.text if _password else ""
	if account.length() < 3:
		_set_tip("請輸入帳號（至少 3 字）")
		return
	if password.length() < 6:
		_set_tip("請輸入密碼（至少 6 位）")
		return
	if _on_register.is_valid():
		_on_register.call(account, password, _remember)
		_finish_close()
		return
	GameApp.toast.emit("打開註冊（自有流程）")
	_finish_close()

func _on_fb_pressed() -> void:
	GameApp.toast.emit("FACEBOOK 登入未接入（僅 UI 殼）")

func _on_guest_pressed() -> void:
	if _on_guest.is_valid():
		_on_guest.call()
		_finish_close()
		return
	GameApp.toast.emit("遊客訪問")
	_finish_close()

func _on_bg_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_finish_close()
