extends RefCounted
## Shared party / guild member styling. Draw the mark independently of font coverage.
const MU = preload("res://scripts/ui/mu_theme.gd")

static func band(row: Control, leader: bool, warning := false) -> void:
	var fill := Color("382b18") if leader else Color("24201a")
	var edge := Color("efbb59") if leader else Color("685231")
	if warning:
		fill = Color("41201b")
		edge = Color("ff694c")
	row.draw.connect(func() -> void:
		row.draw_rect(Rect2(0, 1, row.size.x, row.size.y - 2), fill)
		row.draw_rect(Rect2(0, 1, 3, row.size.y - 2), edge)
	)

static func crown(parent: Control) -> void:
	var mark := Control.new()
	mark.name = "LeaderCrown"
	mark.custom_minimum_size = Vector2(16, 16)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.draw.connect(func() -> void:
		mark.draw_colored_polygon(PackedVector2Array([
			Vector2(0, 4), Vector2(5, 7), Vector2(8, 1), Vector2(11, 7),
			Vector2(16, 4), Vector2(14, 12), Vector2(2, 12)]), MU.GOLD_HI)
		mark.draw_rect(Rect2(2, 13, 12, 2), MU.TEXT_GOLD)
	)
	parent.add_child(mark)

static func cell(parent: Control, text: String, color: Color, width := 0) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", MU.FS_SMALL)
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.custom_minimum_size.x = width
	if width == 0:
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(label)
	return label
