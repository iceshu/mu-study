extends RefCounted
## Shared HUD windows. Compact HUD strips retain their flat background.
const MU = preload("res://scripts/ui/mu_theme.gd")

static func frame(pad := 8) -> StyleBoxTexture:
	var box := MU.panel_style()
	box.set_content_margin_all(pad)
	return box

static func strip(pad := 8) -> StyleBoxFlat:
	var box := MU._flat_box(Color("181511f8"), Color("b38a45"), 1, 7, pad, pad)
	box.shadow_color = Color(0, 0, 0, 0.46)
	box.shadow_size = 4
	box.shadow_offset = Vector2(0, 2)
	return box

static func draw_window(canvas: Control, rect: Rect2) -> void:
	MU.draw_panel(canvas, rect)
	canvas.draw_rect(Rect2(rect.position + Vector2(16, 56), Vector2(rect.size.x - 32, 1)), Color("806334"))

static func face(active: bool, danger := false) -> StyleBoxFlat:
	var fill := Color("573817") if active else Color("29231c")
	var edge := Color("e3b758") if active else Color("705634")
	if danger:
		fill = Color("592524") if active else Color("371e19")
		edge = Color("b56349")
	return MU._flat_box(fill, edge, 1, 5, 6, 3)

static func chip(b: Button, active := false, danger := false) -> void:
	b.custom_minimum_size.x = maxf(44, b.custom_minimum_size.x)
	b.custom_minimum_size.y = maxf(44, b.custom_minimum_size.y)
	if b.text in ["×", "✕"]:
		MU.apply_close_button(b)
		return
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", face(active, danger))
	b.add_theme_stylebox_override("hover", face(true, danger))
	b.add_theme_stylebox_override("pressed", face(true, danger))
	b.add_theme_stylebox_override("disabled", face(false))
	b.add_theme_color_override("font_color", MU.TEXT_WARN if danger else (MU.TEXT_GOLD if active else MU.TEXT_MAIN))
	b.add_theme_color_override("font_hover_color", MU.GOLD_HI)
	b.add_theme_color_override("font_pressed_color", MU.TEXT_GOLD)
	b.add_theme_color_override("font_disabled_color", MU.TEXT_MUTED)

static func outside_press(c: Control, event: InputEvent) -> bool:
	if not c.is_visible_in_tree(): return false
	if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return event.pressed and not c.get_global_rect().has_point(event.position)
	return false
