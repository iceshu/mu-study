extends Control

## APK shell: a1_sdk_dialog_welcome (welcome strip + account). Own toast dismiss; no SDK.
const MuTheme = preload("res://scripts/ui/mu_theme.gd")

@onready var welcome_label: Label = %Welcome
@onready var account_label: Label = %Account

var _auto_hide_sec: float = 2.5
var _elapsed: float = 0.0

func _ready() -> void:
	_apply_chrome()
	z_index = 45
	set_process(true)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func configure(account: String = "", welcome_text: String = "欢迎回来,") -> void:
	if welcome_label:
		welcome_label.text = welcome_text
	if account_label:
		var name := account.strip_edges()
		account_label.text = name if not name.is_empty() else "游客"

func _apply_chrome() -> void:
	var strip := get_node_or_null("Strip") as PanelContainer
	if strip:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.09, 0.07, 0.055, 0.94)
		box.border_color = MuTheme.GOLD_DIM
		box.set_border_width_all(1)
		box.set_corner_radius_all(6)
		box.set_content_margin_all(12)
		strip.add_theme_stylebox_override("panel", box)
	if welcome_label:
		welcome_label.add_theme_font_override("font", MuTheme.body_font())
		welcome_label.add_theme_font_size_override("font_size", MuTheme.FS_BODY)
		welcome_label.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	if account_label:
		account_label.add_theme_font_override("font", MuTheme.body_font())
		account_label.add_theme_font_size_override("font_size", MuTheme.FS_BODY)
		account_label.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= _auto_hide_sec:
		queue_free()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		queue_free()
