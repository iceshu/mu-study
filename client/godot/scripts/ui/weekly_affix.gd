extends RefCounted

const MU = preload("res://scripts/ui/mu_theme.gd")

static func caption(state: Dictionary, compact := false) -> String:
	var a: Dictionary = state.get("affix", {})
	if str(a.get("name", "")).is_empty():
		return ""
	if compact:
		return "%s 金币经验+%d%%" % [a.name, a.reward]
	var stats := ""
	if int(a.hp) > 0:
		stats += "  生命 +%d%%" % a.hp
	if int(a.attack) > 0:
		stats += "  攻击 +%d%%" % a.attack
	return "周词缀 · %s   魔物%s   通关金币经验 +%d%%" % [a.name, stats, a.reward]

static func draw_strip(panel: Control, state: Dictionary, y: int) -> void:
	var text := caption(state)
	if text.is_empty():
		return
	var box := Rect2(22, y, panel.size.x - 44, 28)
	panel.draw_rect(box, Color("302317"))
	panel.draw_rect(box, MU.GOLD_DIM, false, 1)
	panel.draw_string(MU.body_font(), box.position + Vector2(0, 19), text, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 15, MU.GOLD_HI)
