## Role info dialog — layout from APK dialog_input_role.xml; persist via GameApp settings.
extends Control

const MuTheme = preload("res://scripts/ui/mu_theme.gd")
const SETTINGS_SECTION := "role"

@onready var title: Label = %Title
@onready var server_edit: LineEdit = %ServerEdit
@onready var role_id_edit: LineEdit = %RoleIdEdit
@onready var role_name_edit: LineEdit = %RoleNameEdit
@onready var ok_btn: Button = %OkBtn
@onready var cancel_btn: Button = %CancelBtn

var _on_done: Callable = Callable()

func set_return_callback(cb: Callable) -> void:
	_on_done = cb

func _ready() -> void:
	_apply_chrome()
	_load_saved()
	if not ok_btn.pressed.is_connected(_on_ok_pressed):
		ok_btn.pressed.connect(_on_ok_pressed)
	if not cancel_btn.pressed.is_connected(_on_cancel_pressed):
		cancel_btn.pressed.connect(_on_cancel_pressed)

func _apply_chrome() -> void:
	var panel := get_node_or_null("Panel") as PanelContainer
	if panel:
		panel.add_theme_stylebox_override("panel", MuTheme.panel_style())
	if title:
		title.add_theme_font_override("font", MuTheme.title_font())
		title.add_theme_font_size_override("font_size", MuTheme.FS_H2)
		title.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	for b in [ok_btn, cancel_btn]:
		if b == null:
			continue
		var kind := "primary" if b == ok_btn else "secondary"
		b.add_theme_stylebox_override("normal", MuTheme.button_box(kind))
		b.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
		b.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
		b.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)

func _load_saved() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(GameApp.SETTINGS_PATH) != OK:
		return
	server_edit.text = str(cfg.get_value(SETTINGS_SECTION, "server_id", ""))
	role_id_edit.text = str(cfg.get_value(SETTINGS_SECTION, "role_id", ""))
	role_name_edit.text = str(cfg.get_value(SETTINGS_SECTION, "role_name", ""))

func _save() -> void:
	var cfg := ConfigFile.new()
	var err := cfg.load(GameApp.SETTINGS_PATH)
	if err != OK and err != ERR_FILE_NOT_FOUND:
		GameApp.toast.emit("无法读取设置")
		return
	cfg.set_value(SETTINGS_SECTION, "server_id", server_edit.text.strip_edges())
	cfg.set_value(SETTINGS_SECTION, "role_id", role_id_edit.text.strip_edges())
	cfg.set_value(SETTINGS_SECTION, "role_name", role_name_edit.text.strip_edges())
	if cfg.save(GameApp.SETTINGS_PATH) != OK:
		GameApp.toast.emit("保存角色信息失败")
		return
	GameApp.toast.emit("角色信息已保存")

func _on_ok_pressed() -> void:
	_save()
	if _on_done.is_valid():
		_on_done.call()
	queue_free()

func _on_cancel_pressed() -> void:
	if _on_done.is_valid():
		_on_done.call()
	queue_free()
