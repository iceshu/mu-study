extends RefCounted

# 1127 equipped is a skin tier even for captures. Only stable.active identifies the individual.
static func baseline(data: Dictionary) -> Dictionary:
	var stable: Dictionary = data.get("stable", {})
	var captured := int(stable.get("active", 0)) > 0
	var target := int(stable.active) if captured else int(data.get("equipped", 0))
	for row in (stable.list if captured else data.get("rows", [])):
		if int(row.id) == target: return row
	return {}

static func label(base: Dictionary) -> String:
	return "尚未装备坐骑" if base.is_empty() else "对比已装备 · %s" % base.name

static func draw_stats(canvas: Control, pos: Vector2, row: Dictionary, base: Dictionary, equipped: bool) -> void:
	var font := MuTheme.body_font()
	for key: String in ["speed", "defense"]:
		var speed := key == "speed"
		var value := int(row[key])
		var label := ("移速 +%d%%" if speed else "防御 +%d") % value
		var point := pos if speed else pos + Vector2(90, 0)
		var compare := not equipped and not base.is_empty()
		canvas.draw_string(font, point + Vector2(0, -5 if compare else 6), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("f3e5ca"))
		if compare:
			var diff := value - int(base[key])
			var text := "持平" if diff == 0 else ("%+d" % diff) + (" 百分点" if speed else "")
			var tint := Color("c4b395") if diff == 0 else (Color("89e5ba") if diff > 0 else Color("ff9980"))
			canvas.draw_string(font, point + Vector2(0, 18), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, tint)
