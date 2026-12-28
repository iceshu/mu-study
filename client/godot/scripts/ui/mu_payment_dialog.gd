## APK a1_sdk_dialog_payment shell — own payment stubs (no BillingClient / RiverSDK).
extends Control

const MuTheme = preload("res://scripts/ui/mu_theme.gd")

@onready var _title: Label = %Title
@onready var _close: Button = %CloseBtn
@onready var _third: Button = %ThirdBtn
@onready var _google: Button = %GoogleBtn

var _on_close: Callable = Callable()

func _ready() -> void:
	_apply_chrome()
	var bg := get_node_or_null("Bg") as ColorRect
	if bg and not bg.gui_input.is_connected(_on_bg_gui_input):
		bg.gui_input.connect(_on_bg_gui_input)
	if _close and not _close.pressed.is_connected(_on_close_pressed):
		_close.pressed.connect(_on_close_pressed)
	if _third and not _third.pressed.is_connected(_on_third_pressed):
		_third.pressed.connect(_on_third_pressed)
	if _google and not _google.pressed.is_connected(_on_google_pressed):
		_google.pressed.connect(_on_google_pressed)

func configure(title: String = "充值方式", third_label: String = "第三方支付", google_label: String = "Google Play") -> void:
	if _title:
		_title.text = title
	if _third:
		_third.text = third_label
	if _google:
		_google.text = google_label

func set_on_close(cb: Callable) -> void:
	_on_close = cb

func _apply_chrome() -> void:
	var panel := get_node_or_null("Center/Panel") as PanelContainer
	if panel:
		panel.add_theme_stylebox_override("panel", MuTheme.panel_style())
	var body := MuTheme.body_font()
	if _title:
		_title.add_theme_font_override("font", MuTheme.title_font())
		_title.add_theme_font_size_override("font_size", MuTheme.FS_H2)
		_title.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	var hint := get_node_or_null("Center/Panel/Margin/VBox/Hint") as Label
	if hint:
		if body:
			hint.add_theme_font_override("font", body)
		hint.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
		hint.add_theme_color_override("font_color", MuTheme.TEXT_MUTED)
	for b in [_close, _third, _google]:
		if b == null:
			continue
		var kind := "secondary" if b == _close else "primary"
		b.add_theme_stylebox_override("normal", MuTheme.button_box(kind))
		b.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
		b.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
		b.add_theme_color_override("font_color", MuTheme.TEXT_GOLD if b != _close else MuTheme.TEXT_MAIN)
		if body:
			b.add_theme_font_override("font", body)

func _on_bg_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_finish_close()
	elif event is InputEventScreenTouch and event.pressed:
		_finish_close()

func _on_close_pressed() -> void:
	_finish_close()

func _on_third_pressed() -> void:
	GameApp.toast.emit("自有充值通道（占位），不走 SDK")
	_finish_close()

func _on_google_pressed() -> void:
	# REA: Google path shows a1_sdk_activity_googlepay wait overlay (own stub).
	var parent := get_parent()
	var scene := load("res://scenes/mu_googlepay.tscn") as PackedScene
	if scene != null and parent != null:
		var dlg := scene.instantiate() as Control
		if dlg != null:
			parent.add_child(dlg)
			dlg.configure("請稍後...")
			dlg.set_on_close(Callable())
			_finish_close()
			return
	GameApp.toast.emit("Google Play 未接入（占位）")
	_finish_close()

func _finish_close() -> void:
	var cb := _on_close
	queue_free()
	if cb.is_valid():
		cb.call()
