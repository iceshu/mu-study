extends RefCounted

const MINT := Color("83e4bf")
const MUTED := Color("b9a387")

static func summary(track: Dictionary, count: int) -> String:
	if track.is_empty(): return "收藏 %d/4" % count
	return "收藏 %d/4   %s生命 +%d   /   总生命 +%d" % [count, "已获" if count == 4 else "集齐", track.complete, track.hp]

static func roadmap(track: Dictionary, unit: String) -> String:
	if track.is_empty(): return ""
	var parts := PackedStringArray()
	for i in 3:
		parts.append("%d%s %s +%d" % [track.gates[i], unit, ["强身", "坚韧", "不屈"][i], track.gains[i]])
	return "被动 · 生命    " + "    /    ".join(parts)

static func draw_track(panel: Control, track: Dictionary, origin: Vector2, value: int, span: float) -> void:
	if track.is_empty(): return
	var step := Vector2(span * 0.5, 0)
	panel.draw_line(origin, origin + step*2, Color("67523c"), 2)
	for i in 3:
		var pos := origin + step*i
		var unlocked := value >= int(track.gates[i])
		if unlocked and i: panel.draw_line(pos-step, pos, MINT, 2)
		var stone := PackedVector2Array([pos+Vector2.UP*5, pos+Vector2.RIGHT*5, pos+Vector2.DOWN*5, pos+Vector2.LEFT*5])
		panel.draw_colored_polygon(stone, MINT if unlocked else MUTED)
		if not unlocked: panel.draw_circle(pos, 2, Color("251e17"))
