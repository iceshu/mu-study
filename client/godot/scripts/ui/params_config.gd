## Params config — layout from APK params_config_activity.xml; persist via GameApp settings.
extends Control

const MuTheme = preload("res://scripts/ui/mu_theme.gd")
const SETTINGS_SECTION := "role"

@onready var title: Label = %Title
@onready var back_btn: Button = %BackBtn
@onready var save_btn: Button = %SaveBtn
@onready var reset_btn: Button = %ResetBtn
@onready var server_edit: LineEdit = %ServerEdit
@onready var role_id_edit: LineEdit = %RoleIdEdit
@onready var role_name_edit: LineEdit = %RoleNameEdit
@onready var role_level_edit: LineEdit = %RoleLevelEdit
@onready var product_edit: LineEdit = %ProductEdit

var _on_done: Callable = Callable()

func set_return_callback(cb: Callable) -> void:
	_on_done = cb

func _ready() -> void:
	_apply_chrome()
	_load_saved()
	if not back_btn.pressed.is_connected(_on_back_pressed):
		back_btn.pressed.connect(_on_back_pressed)
	if not save_btn.pressed.is_connected(_on_save_pressed):
		save_btn.pressed.connect(_on_save_pressed)
	if not reset_btn.pressed.is_connected(_on_reset_pressed):
		reset_btn.pressed.connect(_on_reset_pressed)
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
	for b in [back_btn, reset_btn]:
		if b == null:
			continue
		b.add_theme_stylebox_override("normal", MuTheme.button_box("secondary"))
		b.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
		b.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
		b.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	if save_btn:
		save_btn.add_theme_stylebox_override("normal", MuTheme.button_box("primary"))
		save_btn.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
		save_btn.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
		save_btn.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)

func _load_saved() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(GameApp.SETTINGS_PATH) != OK:
		return
	server_edit.text = str(cfg.get_value(SETTINGS_SECTION, "server_id", ""))
	role_id_edit.text = str(cfg.get_value(SETTINGS_SECTION, "role_id", ""))
	role_name_edit.text = str(cfg.get_value(SETTINGS_SECTION, "role_name", ""))
	role_level_edit.text = str(cfg.get_value(SETTINGS_SECTION, "role_level", ""))
	product_edit.text = str(cfg.get_value(SETTINGS_SECTION, "product_id", ""))

func _save() -> bool:
	var cfg := ConfigFile.new()
	var err := cfg.load(GameApp.SETTINGS_PATH)
	if err != OK and err != ERR_FILE_NOT_FOUND:
		GameApp.toast.emit("无法读取设置")
		return false
	cfg.set_value(SETTINGS_SECTION, "server_id", server_edit.text.strip_edges())
	cfg.set_value(SETTINGS_SECTION, "role_id", role_id_edit.text.strip_edges())
	cfg.set_value(SETTINGS_SECTION, "role_name", role_name_edit.text.strip_edges())
	cfg.set_value(SETTINGS_SECTION, "role_level", role_level_edit.text.strip_edges())
	cfg.set_value(SETTINGS_SECTION, "product_id", product_edit.text.strip_edges())
	if cfg.save(GameApp.SETTINGS_PATH) != OK:
		GameApp.toast.emit("保存参数失败")
		return false
	GameApp.toast.emit("参数已保存")
	return true

func _on_save_pressed() -> void:
	_save()

func _on_reset_pressed() -> void:
	# "使用代码初始化设置": clear to empty defaults (own logic; no SDK bootstrap).
	server_edit.text = ""
	role_id_edit.text = ""
	role_name_edit.text = ""
	role_level_edit.text = ""
	product_edit.text = ""
	GameApp.toast.emit("已重置为代码默认空值")

func _on_back_pressed() -> void:
	if _on_done.is_valid():
		_on_done.call()
	queue_free()

func _on_bg_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed):
		_on_back_pressed()
