# res://scripts/ui/hud_vitals.gd
extends RefCounted
class_name HudVitals

## Extracted from mu_hud.gd (U14). Holds a back-ref to the HUD Control; behavior unchanged.
var hud: Control

func _init(p_hud: Control) -> void:
	hud = p_hud
	_install_character_entry.call_deferred()

func _install_character_entry() -> void:
	if not is_instance_valid(hud) or not hud.is_inside_tree(): return
	var entry := Button.new()
	entry.name = "CharacterEntry"
	entry.tooltip_text = "角色属性 / 加点"
	entry.focus_mode = Control.FOCUS_NONE
	for state in ["normal", "hover", "pressed"]:
		entry.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	hud.add_child(entry)
	var panel := preload("res://scripts/ui/character_panel.gd").new()
	hud.add_child(panel)
	entry.pressed.connect(panel.open)
	hud.resized.connect(_place_entry.bind(entry))
	_place_entry(entry)

func _place_entry(entry: Button) -> void:
	var hp := _hp_bar_rect(hud._vp())
	entry.position = Vector2(hp.position.x, _portrait_origin().y)
	entry.size = Vector2(hp.size.x, _ag_bar_rect(hud._vp()).end.y - entry.position.y)

func _portrait_origin() -> Vector2:
	return hud._safe_rect().position + hud.PORTRAIT_POS

## Map current display safe-area insets onto an arbitrary viewport size.
## Lets layout probes (e.g. narrow 480×720) shrink bars correctly while keeping notch insets.
func _safe_rect_for(vp_size: Vector2) -> Rect2:
	var actual: Vector2 = hud._vp()
	var safe: Rect2 = hud._safe_rect()
	if actual.x <= 0.0 or actual.y <= 0.0:
		return Rect2(Vector2.ZERO, vp_size)
	var left := safe.position.x
	var top := safe.position.y
	var right := maxf(0.0, actual.x - safe.end.x)
	var bottom := maxf(0.0, actual.y - safe.end.y)
	var size := Vector2(maxf(1.0, vp_size.x - left - right), maxf(1.0, vp_size.y - top - bottom))
	return Rect2(Vector2(left, top), size)

func _portrait_origin_for(vp_size: Vector2) -> Vector2:
	return _safe_rect_for(vp_size).position + hud.PORTRAIT_POS

func set_vitals(hp: float, max_hp: float, mp: float, max_mp: float, experience_ratio: float = 0.0) -> void:
	hud._hp = hp
	hud._max_hp = maxf(max_hp, 1.0)
	hud._mp = mp
	hud._max_mp = maxf(max_mp, 1.0)
	hud.hp_ratio = clampf(hud._hp / hud._max_hp, 0.0, 1.0)
	hud.mp_ratio = clampf(hud._mp / hud._max_mp, 0.0, 1.0)
	hud.exp_ratio = clampf(experience_ratio, 0.0, 1.0)
	hud.queue_redraw()

func spend_mp(amount: float) -> bool:
	var cost = maxf(amount, 0.0) / hud._max_mp
	if hud.mp_ratio + 0.00001 < cost:
		return false
	hud.mp_ratio = maxf(0.0, hud.mp_ratio - cost)
	hud._mp = hud.mp_ratio * hud._max_mp
	hud.queue_redraw()
	return true

func _vitals_bar_width(vp_size: Vector2) -> float:
	var safe: Rect2 = _safe_rect_for(vp_size)
	var origin: Vector2 = _portrait_origin_for(vp_size)
	var bar_x: float = origin.x + hud.PORTRAIT_D + hud.VITALS_GAP
	var fn_left: float = safe.end.x - hud.MINIMAP_SIZE - hud.MINIMAP_MARGIN - hud.FN_BTN_W - 12.0
	return clampf(fn_left - 8.0 - bar_x, 64.0, hud.VITALS_BAR_W)

func _hp_bar_rect(vp: Vector2) -> Rect2:
	var origin: Vector2 = _portrait_origin_for(vp)
	return Rect2(origin.x + hud.PORTRAIT_D + hud.VITALS_GAP, origin.y + 22.0, _vitals_bar_width(vp), 16.0)

func _mp_bar_rect(vp: Vector2) -> Rect2:
	var hp = _hp_bar_rect(vp)
	return Rect2(hp.position.x, hp.position.y + 19.0, hp.size.x, 14.0)

func _ag_bar_rect(vp: Vector2) -> Rect2:
	var mp = _mp_bar_rect(vp)
	return Rect2(mp.position.x, mp.end.y + 3.0, mp.size.x * 0.88, 7.0)

func _vitals_label(kind: String) -> String:
	if kind == "hp":
		return "%d/%d" % [int(round(hud._hp)), int(round(hud._max_hp))]
	return "%d/%d" % [int(round(hud._mp)), int(round(hud._max_mp))]

func _player_portrait_path() -> String:
	return ClassVisuals.portrait(GameApp.my_class)

func _player_portrait_tex() -> Texture2D:
	var path = _player_portrait_path()
	if path.is_empty():
		return null
	if not hud._icon_cache.has(path):
		hud._icon_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return hud._icon_cache[path]

func _vitals_block_rect(vp: Vector2) -> Rect2:
	var origin = _portrait_origin()
	return Rect2(origin, Vector2(hud.PORTRAIT_D, hud.PORTRAIT_D)).merge(_hp_bar_rect(vp)).merge(_mp_bar_rect(vp)).merge(_ag_bar_rect(vp))

func _draw_player_block(vp: Vector2, font: Font) -> void:
	var origin = _portrait_origin()
	var center = origin + Vector2(hud.PORTRAIT_D, hud.PORTRAIT_D) * 0.5
	var radius = hud.PORTRAIT_D * 0.5
	var hp_rect = _hp_bar_rect(vp)
	var mp_rect = _mp_bar_rect(vp)
	var ag_rect = _ag_bar_rect(vp)
	var plate = Rect2(hp_rect.position.x - 16.0, origin.y + 2.0, hp_rect.size.x + 24.0, ag_rect.end.y - origin.y + 4.0)
	# Dark royal-navy obsidian beveled vitals plate behind HP/MP/AG bars
	hud.draw_rect(plate, Color(0.042, 0.068, 0.155, 0.90))
	hud.draw_rect(plate, Color(0.76, 0.58, 0.22, 0.82), false, 1.3)
	hud.draw_line(plate.position + Vector2(2, 1), Vector2(plate.end.x - 2, plate.position.y + 1), Color(1.0, 0.92, 0.58, 0.32), 1.0)
	# Portrait circle backing
	hud.draw_circle(center, radius + 2.0, Color(0.03, 0.05, 0.12, 0.96))
	hud.draw_circle(center, radius - 2.0, Color(0.06, 0.095, 0.20, 0.96))
	var path = _player_portrait_path()
	var tex = _player_portrait_tex()
	if tex != null and not path.is_empty():
		hud._draw_round_icon(path, center, radius - 4.0)
	elif font:
		var initial = ServerRules.class_name_of(GameApp.my_class).left(1) if not ServerRules.class_name_of(GameApp.my_class).is_empty() else "?"
		hud.draw_string(font, center + Vector2(-radius, 8.0), initial, HORIZONTAL_ALIGNMENT_CENTER, hud.PORTRAIT_D, MuTheme.FS_H2, MuTheme.TEXT_GOLD)
	var pframe := MuTheme.chrome_tex("portrait_frame.png")
	if pframe != null:
		var ring_side: float = float(hud.PORTRAIT_D) + 20.0
		hud.draw_texture_rect(pframe, Rect2(center - Vector2(ring_side, ring_side) * 0.5, Vector2(ring_side, ring_side)), false)
	else:
		hud.draw_arc(center, radius, 0.0, TAU, 64, Color(0.24, 0.16, 0.05, 0.95), 3.0)
		hud.draw_arc(center, radius - 1.5, 0.0, TAU, 64, MuTheme.GOLD, 2.2)
		hud.draw_arc(center, radius - 4.0, 0.0, TAU, 64, MuTheme.GOLD_DIM, 1.0)
	if font:
		var cls_name := ServerRules.class_name_of(GameApp.my_class)
		var label_width: float = hp_rect.size.x
		if GameApp.latest_attrs.has("power") and label_width >= 140:
			var power := "战力 %d" % int(GameApp.latest_attrs.power)
			var chip_w := font.get_string_size(power, HORIZONTAL_ALIGNMENT_LEFT, -1, MuTheme.FS_SMALL).x + 12.0
			var chip := Rect2(hp_rect.end.x - chip_w, origin.y + 4, chip_w, 16)
			hud.draw_rect(chip, Color("49341d"))
			hud.draw_string(font, chip.position + Vector2(0, 12), power, HORIZONTAL_ALIGNMENT_CENTER, chip_w, MuTheme.FS_SMALL, MuTheme.GOLD_HI)
			label_width -= chip_w + 4
		elif hp_rect.size.x >= 170:
			hud.draw_string(font, Vector2(hp_rect.position.x, origin.y + 16), "属性 ›", HORIZONTAL_ALIGNMENT_RIGHT, hp_rect.size.x, MuTheme.FS_SMALL, MuTheme.GOLD_HI)
		var lv_str := "Lv.%d" % GameApp.level
		if not cls_name.is_empty() and font.get_string_size(lv_str + "  " + cls_name, HORIZONTAL_ALIGNMENT_LEFT, -1, MuTheme.FS_SMALL).x <= label_width:
			lv_str += "  %s" % cls_name
		hud.draw_string_outline(font, Vector2(hp_rect.position.x, origin.y + 16.0), lv_str, HORIZONTAL_ALIGNMENT_LEFT, hp_rect.size.x, MuTheme.FS_SMALL, 2, Color(0.02, 0.03, 0.08, 0.96))
		hud.draw_string(font, Vector2(hp_rect.position.x, origin.y + 16.0), lv_str, HORIZONTAL_ALIGNMENT_LEFT, hp_rect.size.x, MuTheme.FS_SMALL, MuTheme.TEXT_GOLD)
	MuTheme.draw_bar(hud, hp_rect, hud.hp_ratio, "hp")
	MuTheme.draw_bar(hud, mp_rect, hud.mp_ratio, "mp")
	MuTheme.draw_bar(hud, ag_rect, 1.0, "ag")
	if font:
		var hp_text = _vitals_label("hp")
		var mp_text = _vitals_label("mp")
		hud.draw_string_outline(font, hp_rect.position + Vector2(0, 12.5), hp_text, HORIZONTAL_ALIGNMENT_CENTER, hp_rect.size.x, MuTheme.FS_TINY, 2, Color(0.04, 0.02, 0.02, 0.96))
		hud.draw_string(font, hp_rect.position + Vector2(0, 12.5), hp_text, HORIZONTAL_ALIGNMENT_CENTER, hp_rect.size.x, MuTheme.FS_TINY, Color.WHITE)
		hud.draw_string_outline(font, mp_rect.position + Vector2(0, 11.0), mp_text, HORIZONTAL_ALIGNMENT_CENTER, mp_rect.size.x, MuTheme.FS_TINY, 2, Color(0.02, 0.04, 0.12, 0.96))
		hud.draw_string(font, mp_rect.position + Vector2(0, 11.0), mp_text, HORIZONTAL_ALIGNMENT_CENTER, mp_rect.size.x, MuTheme.FS_TINY, Color.WHITE)
		# Level circular medallion at bottom-left of portrait ring
		var lv_pos: Vector2 = center + Vector2(-radius * 0.72, radius * 0.72)
		hud.draw_circle(lv_pos, 11.5, Color(0.045, 0.075, 0.18, 0.98))
		hud.draw_arc(lv_pos, 11.5, 0.0, TAU, 24, MuTheme.GOLD, 1.6)
		hud.draw_string_outline(font, lv_pos + Vector2(-16.0, 4.0), str(GameApp.level), HORIZONTAL_ALIGNMENT_CENTER, 32.0, MuTheme.FS_TINY, 2, MuTheme.FONT_OUTLINE)
		hud.draw_string(font, lv_pos + Vector2(-16.0, 4.0), str(GameApp.level), HORIZONTAL_ALIGNMENT_CENTER, 32.0, MuTheme.FS_TINY, MuTheme.TEXT_GOLD)
		# Free stat-points gold badge on the portrait ring (mobile ARPG cue to tap portrait).
		if int(GameApp.free_points) > 0:
			var badge_pos: Vector2 = center + Vector2(radius * 0.72, -radius * 0.68)
			hud.draw_circle(badge_pos, 13.0, Color(0.72, 0.44, 0.08, 0.96))
			hud.draw_arc(badge_pos, 13.0, 0.0, TAU, 24, MuTheme.GOLD_HI, 1.6)
			var pts_txt := "+%d" % mini(99, int(GameApp.free_points))
			hud.draw_string_outline(font, badge_pos + Vector2(-18.0, 4.0), pts_txt, HORIZONTAL_ALIGNMENT_CENTER, 36.0, MuTheme.FS_TINY, 2, Color(0.05, 0.03, 0.01, 0.95))
			hud.draw_string(font, badge_pos + Vector2(-18.0, 4.0), pts_txt, HORIZONTAL_ALIGNMENT_CENTER, 36.0, MuTheme.FS_TINY, Color.WHITE)

