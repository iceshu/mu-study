## APK shell: r1_sdk_dialog_progress / exact_progress — centered spinner + optional percent text.
## Own logic only (no RiverSDK ProgressBar widget).
extends Control

const MuTheme = preload("res://scripts/ui/mu_theme.gd")

var _on_close: Callable = Callable()
var _spin_t := 0.0
var _auto_close_sec := 0.0
var _elapsed := 0.0
var _manual_progress := false

@onready var _spinner: ProgressBar = %Spinner
@onready var _label: Label = %StatusLabel
@onready var _cancel: Button = %CancelBtn

func _ready() -> void:
	_apply_chrome()
	z_index = 50
	if _cancel and not _cancel.pressed.is_connected(_on_cancel_pressed):
		_cancel.pressed.connect(_on_cancel_pressed)
	set_process(true)

func configure(
	status: String = "加载中…",
	auto_close_sec: float = 0.0,
	show_cancel: bool = true,
) -> void:
	if _label:
		_label.text = status
	_auto_close_sec = maxf(0.0, auto_close_sec)
	_elapsed = 0.0
	_manual_progress = false
	if _cancel:
		_cancel.visible = show_cancel

func set_on_close(cb: Callable) -> void:
	_on_close = cb

func set_progress(value_0_100: float, status: String = "") -> void:
	_manual_progress = true
	if _spinner:
		_spinner.value = clampf(value_0_100, 0.0, 100.0)
	if not status.is_empty() and _label:
		_label.text = status

func _process(delta: float) -> void:
	_spin_t += delta
	if _spinner and (not _manual_progress) and _auto_close_sec <= 0.0:
		_spinner.value = 50.0 + 45.0 * sin(_spin_t * 3.2)
	if _auto_close_sec > 0.0:
		_elapsed += delta
		var p := clampf((_elapsed / _auto_close_sec) * 100.0, 0.0, 100.0)
		if _spinner:
			_spinner.value = p
		if _elapsed >= _auto_close_sec:
			_finish_close()

func _apply_chrome() -> void:
	var panel := get_node_or_null("Center/Panel") as PanelContainer
	if panel:
		panel.add_theme_stylebox_override("panel", MuTheme.panel_style())
	var body := MuTheme.body_font()
	if _label:
		if body:
			_label.add_theme_font_override("font", body)
		_label.add_theme_font_size_override("font_size", MuTheme.FS_BODY)
		_label.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
	if _cancel:
		_cancel.add_theme_stylebox_override("normal", MuTheme.button_box("secondary"))
		_cancel.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
		_cancel.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
		_cancel.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
	if _spinner:
		_spinner.max_value = 100.0
		_spinner.show_percentage = false

func _on_cancel_pressed() -> void:
	GameApp.toast.emit("已取消加载（本地占位）")
	_finish_close()

func _finish_close() -> void:
	var cb := _on_close
	queue_free()
	if cb.is_valid():
		cb.call()
