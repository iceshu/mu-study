## APK shell: a1_sdk_webview_tool_bar — back / forward / reload / close (own stub, no WebView SDK).
extends Control

const MuTheme = preload("res://scripts/ui/mu_theme.gd")

@onready var _back: Button = %BackBtn
@onready var _forward: Button = %ForwardBtn
@onready var _reload: Button = %ReloadBtn
@onready var _close: Button = %CloseBtn
@onready var _title: Label = %BarTitle

var _on_close: Callable = Callable()
var _url: String = ""

func _ready() -> void:
	_apply_chrome()
	if _back and not _back.pressed.is_connected(_on_back_pressed):
		_back.pressed.connect(_on_back_pressed)
	if _forward and not _forward.pressed.is_connected(_on_forward_pressed):
		_forward.pressed.connect(_on_forward_pressed)
	if _reload and not _reload.pressed.is_connected(_on_reload_pressed):
		_reload.pressed.connect(_on_reload_pressed)
	if _close and not _close.pressed.is_connected(_on_close_pressed):
		_close.pressed.connect(_on_close_pressed)

func configure(url: String = "", title: String = "頁面工具列") -> void:
	_url = url
	if _title:
		_title.text = title if not title.is_empty() else "頁面工具列"

func set_on_close(cb: Callable) -> void:
	_on_close = cb

func _apply_chrome() -> void:
	var bar := get_node_or_null("Bottom/Bar") as PanelContainer
	if bar:
		bar.add_theme_stylebox_override("panel", MuTheme.panel_style())
	var body := MuTheme.body_font()
	if _title:
		if body:
			_title.add_theme_font_override("font", body)
		_title.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
		_title.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	for btn in [_back, _forward, _reload]:
		if btn == null:
			continue
		btn.add_theme_stylebox_override("normal", MuTheme.button_box("secondary"))
		btn.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
		btn.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
		btn.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
		if body:
			btn.add_theme_font_override("font", body)
	if _close:
		_close.add_theme_stylebox_override("normal", MuTheme.button_box("destructive"))
		_close.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
		_close.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
		_close.add_theme_color_override("font_color", MuTheme.TEXT_MAIN)
		if body:
			_close.add_theme_font_override("font", body)

func _on_back_pressed() -> void:
	GameApp.toast.emit("上一頁（自有占位）" + (" · %s" % _url if not _url.is_empty() else ""))

func _on_forward_pressed() -> void:
	GameApp.toast.emit("下一頁（自有占位）")

func _on_reload_pressed() -> void:
	GameApp.toast.emit("重新整理（自有占位）")

func _on_close_pressed() -> void:
	GameApp.toast.emit("已關閉頁面工具列")
	_finish_close()

func _finish_close() -> void:
	var cb := _on_close
	queue_free()
	if cb.is_valid():
		cb.call()
