## APK shell: a1_sdk_activity_googlepay — dim overlay + centered wait bar (own stub, no BillingClient).
extends Control

const MuTheme = preload("res://scripts/ui/mu_theme.gd")

@onready var _info: Label = %PayInfo
@onready var _cancel: Button = %CancelBtn
@onready var _spinner: ProgressBar = %Spinner

var _on_close: Callable = Callable()
var _spin_t := 0.0

func _ready() -> void:
	_apply_chrome()
	var bg := get_node_or_null("Bg") as ColorRect
	if bg and not bg.gui_input.is_connected(_on_bg_gui_input):
		bg.gui_input.connect(_on_bg_gui_input)
	if _cancel and not _cancel.pressed.is_connected(_on_cancel_pressed):
		_cancel.pressed.connect(_on_cancel_pressed)
	set_process(true)

func _process(delta: float) -> void:
	# Soft indeterminate pulse — REA uses ImageView spinner; ProgressBar pulses instead.
	_spin_t += delta
	if _spinner:
		_spinner.value = 50.0 + 50.0 * sin(_spin_t * 3.0)

func configure(wait_text: String = "請稍後...") -> void:
	if _info:
		_info.text = wait_text

func set_on_close(cb: Callable) -> void:
	_on_close = cb

func _apply_chrome() -> void:
	var panel := get_node_or_null("Center/Bar") as PanelContainer
	if panel:
		panel.add_theme_stylebox_override("panel", MuTheme.panel_style())
	var body := MuTheme.body_font()
	if _info:
		if body:
			_info.add_theme_font_override("font", body)
		_info.add_theme_font_size_override("font_size", MuTheme.FS_BODY)
		_info.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
	if _cancel:
		_cancel.add_theme_stylebox_override("normal", MuTheme.button_box("secondary"))
		_cancel.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
		_cancel.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
		_cancel.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
		if body:
			_cancel.add_theme_font_override("font", body)
	if _spinner:
		_spinner.max_value = 100.0
		_spinner.show_percentage = false
		_spinner.custom_minimum_size = Vector2(48, 12)

func _on_bg_gui_input(event: InputEvent) -> void:
	# Dim is stop-filter in REA; we allow cancel via button only (avoid accidental dismiss).
	pass

func _on_cancel_pressed() -> void:
	GameApp.toast.emit("已取消 Google Play 等待（自有占位）")
	_finish_close()

func _finish_close() -> void:
	var cb := _on_close
	queue_free()
	if cb.is_valid():
		cb.call()
