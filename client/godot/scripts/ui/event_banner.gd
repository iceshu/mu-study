# res://scripts/ui/event_banner.gd
extends Label

## G1: HUD 顶部居中的活动状态条（1054）。只在副本内有 event_state 时显示。
const MuTheme = preload("res://scripts/ui/mu_theme.gd")
const GameAppScript = preload("res://autoload/game_app.gd")

var _elapsed := 0.0

func _ready() -> void:
	name = "EventBanner"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_theme_font_override("font", MuTheme.body_font())
	add_theme_font_size_override("font_size", 14)
	add_theme_color_override("font_color", MuTheme.TEXT_GOLD)
	add_theme_color_override("font_outline_color", MuTheme.FONT_OUTLINE)
	add_theme_constant_override("outline_size", 4)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.11, 0.075, 0.060, 0.84)
	box.border_color = MuTheme.GOLD_DIM
	box.set_border_width_all(1)
	box.set_corner_radius_all(6)
	box.content_margin_left = 12
	box.content_margin_right = 12
	add_theme_stylebox_override("normal", box)
	z_index = 11
	GameApp.event_state_changed.connect(_on_state)
	refresh()

func _exit_tree() -> void:
	if GameApp.event_state_changed.is_connected(_on_state):
		GameApp.event_state_changed.disconnect(_on_state)

func _on_state(_state: Dictionary) -> void:
	refresh()

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= 0.25:
		_elapsed = 0.0
		refresh()

func refresh() -> void:
	var now_ms := int(Time.get_unix_time_from_system() * 1000.0)
	text = GameAppScript.event_banner_text(GameApp.event_state, now_ms)
	visible = not text.is_empty()
	if not visible:
		return
	var hud := get_parent()
	var safe := Rect2(Vector2.ZERO, get_viewport_rect().size)
	if hud != null and hud.has_method("_safe_rect"):
		safe = hud._safe_rect()
	var w := minf(420.0, safe.size.x * 0.49)
	size = Vector2(w, 52 if text.contains("\n") else 32)
	position = Vector2(safe.position.x + (safe.size.x - w) * 0.5, safe.position.y + 8.0)
