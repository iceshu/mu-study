## APK shell: r1_sdk_top_toast_layout — top snackbar/toast strip.
## Own auto-hide logic; no RiverSDK snackbar.
extends Control

const MuTheme = preload("res://scripts/ui/mu_theme.gd")

var _auto_hide_sec := 2.2
var _elapsed := 0.0

@onready var _label: Label = %Content
@onready var _strip: PanelContainer = %Strip

func _ready() -> void:
	_apply_chrome()
	z_index = 60
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)

func configure(message: String = "提示", auto_hide_sec: float = 2.2) -> void:
	if _label:
		_label.text = message if not message.strip_edges().is_empty() else "提示"
	_auto_hide_sec = maxf(0.6, auto_hide_sec)
	_elapsed = 0.0

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= _auto_hide_sec:
		queue_free()

func _apply_chrome() -> void:
	if _strip:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.095, 0.075, 0.064, 0.94)
		box.border_color = Color(0.68, 0.50, 0.18, 0.72)
		box.set_border_width_all(1)
		box.set_content_margin_all(12)
		_strip.add_theme_stylebox_override("panel", box)
	if _label:
		var bf := MuTheme.body_font()
		if bf:
			_label.add_theme_font_override("font", bf)
		_label.add_theme_font_size_override("font_size", MuTheme.FS_BODY)
		_label.add_theme_color_override("font_color", Color(0.95, 0.95, 0.97, 1))
