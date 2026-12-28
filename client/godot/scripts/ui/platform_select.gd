## Platform select — layout from APK demo_main_activity.xml; own GameConfig URLs.
extends Control

const MuTheme = preload("res://scripts/ui/mu_theme.gd")

## Platform key -> WebSocket URL (own logic; not the APK SDK endpoints).
const PLATFORM_URLS := {
	"GLOBAL": "ws://127.0.0.1:18080/ws",
	"GM99": "ws://127.0.0.1:18080/ws",
	"JP37": "ws://127.0.0.1:18080/ws",
	"Ujoy": "ws://127.0.0.1:18080/ws",
	"GMThai": "ws://127.0.0.1:18080/ws",
	"VGM": "ws://127.0.0.1:18080/ws",
	"KR37": "ws://127.0.0.1:18080/ws",
	"37games": "ws://127.0.0.1:18080/ws",
}

const BTN_TO_KEY := {
	"BtnGlobal": "GLOBAL",
	"BtnGm99": "GM99",
	"BtnJp37": "JP37",
	"BtnUjoy": "Ujoy",
	"BtnGmthai": "GMThai",
	"BtnVgm": "VGM",
	"BtnKr37": "KR37",
	"Btn37games": "37games",
}

@onready var title_label: Label = %Title
@onready var back_btn: Button = %BackBtn

## Parent login_ui passes Callable(self, "_on_back_from_platform") which accepts (url: String).
var _return_to_login: Callable = Callable()

func _ready() -> void:
	_apply_chrome()
	var vbox: Node = get_node_or_null("ScrollView/Margin/VBox")
	if vbox == null:
		return
	for child in vbox.get_children():
		if not (child is Button):
			continue
		var btn := child as Button
		var key := str(BTN_TO_KEY.get(btn.name, ""))
		if key.is_empty():
			continue
		# Drop editor/scene connections that called the zero-arg stub.
		var conns: Array = btn.pressed.get_connections()
		for c in conns:
			btn.pressed.disconnect(c["callable"])
		btn.pressed.connect(_on_platform_key_pressed.bind(key))
	if back_btn != null:
		var bconns: Array = back_btn.pressed.get_connections()
		for c2 in bconns:
			back_btn.pressed.disconnect(c2["callable"])
		back_btn.pressed.connect(_on_back_pressed)

func _apply_chrome() -> void:
	if title_label != null:
		var tf: Font = MuTheme.title_font()
		if tf != null:
			title_label.add_theme_font_override("font", tf)
		title_label.add_theme_font_size_override("font_size", MuTheme.FS_H2)
		title_label.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	var vbox2: Node = get_node_or_null("ScrollView/Margin/VBox")
	if vbox2 == null:
		return
	for child2 in vbox2.get_children():
		if child2 is Button:
			var b := child2 as Button
			b.add_theme_stylebox_override("normal", MuTheme.button_box("primary"))
			b.add_theme_stylebox_override("hover", MuTheme.button_box("hover"))
			b.add_theme_stylebox_override("pressed", MuTheme.button_box("pressed"))
			b.add_theme_color_override("font_color", MuTheme.TEXT_GOLD)

func set_return_to_login(cb: Callable) -> void:
	_return_to_login = cb

func _on_platform_key_pressed(key: String) -> void:
	var url := str(PLATFORM_URLS.get(key, ""))
	if _return_to_login.is_valid():
		_return_to_login.call(url)
	queue_free()

func _on_back_pressed() -> void:
	if _return_to_login.is_valid():
		_return_to_login.call("")
	queue_free()

## Kept so leftover .tscn connections (if any) do not throw "method not found".
func _on_platform_pressed() -> void:
	pass
