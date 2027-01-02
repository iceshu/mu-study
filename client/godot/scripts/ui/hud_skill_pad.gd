# res://scripts/ui/hud_skill_pad.gd
extends RefCounted
class_name HudSkillPad

## Extracted from mu_hud.gd (U14). Holds a back-ref to the HUD Control; behavior unchanged.
var hud: Control
var _gold_badge := MuTheme._flat_box(Color.BLACK, MuTheme.GOLD_DIM, 1, 8, 0, 0)
var _mana_badge: StyleBoxFlat

func _init(p_hud: Control) -> void:
	hud = p_hud
	_mana_badge = MuTheme._flat_box(Color.BLACK, hud.SKILL_LOW_MANA_BORDER, 1, 8, 0, 0)

## U8: empty skill slots (slot_skill_id == 0) are fully hidden — no button, no drawn circle.
func _skill_slot_filled(index: int) -> bool:
	return index >= 0 and index < 4 and ServerRules.slot_skill_id(GameApp.my_class, index + 1) != 0

## X13: whole-pad scale from settings (90/100/115%). Default 1.0 keeps legacy geometry.
func _pad_scale() -> float:
	return GameApp.skill_pad_scale

func _atk_r() -> float:
	return hud.ATK_R * _pad_scale()

func _skill_r() -> float:
	return hud.SKILL_R * _pad_scale()

func _pot_r() -> float:
	return hud.POT_R * _pad_scale()

func _pot_slot_offset(index: int) -> Vector2:
	if index < 0 or index >= hud.POT_OFFSETS.size():
		return hud.POT_OFFSETS[0] * _pad_scale()
	return hud.POT_OFFSETS[index] * _pad_scale()

## Pack filled skills into the leading fan positions so hiding empties leaves no hole.
func _skill_slot_offset(index: int) -> Vector2:
	var visual = 0
	for i in range(maxi(index, 0)):
		if _skill_slot_filled(i):
			visual += 1
	if visual < 0 or visual >= hud.SKILL_OFFSETS.size():
		return hud.SKILL_OFFSETS[0] * _pad_scale()
	return hud.SKILL_OFFSETS[visual] * _pad_scale()

func _skill_label_offset(index: int) -> Vector2:
	var visual = 0
	for i in range(maxi(index, 0)):
		if _skill_slot_filled(i):
			visual += 1
	if visual < 0 or visual >= hud.SKILL_LABEL_OFFSETS.size():
		return hud.SKILL_LABEL_OFFSETS[0] * _pad_scale()
	return hud.SKILL_LABEL_OFFSETS[visual] * _pad_scale()

## G6: 技能等级角标 — 只在等级 >1 时显示；未学习显示锁。
func skill_badge_text(index: int) -> String:
	var skill_id := ServerRules.slot_skill_id(GameApp.my_class, index + 1)
	if skill_id == 0:
		return ""
	if not GameApp.skill_learned(skill_id):
		return "锁"
	if ServerRules.skill(skill_id).get("ultimate", false):
		return "奥"
	var rank := int(ServerRules.cast_costs.get(skill_id, {}).get("mastery", 0))
	if rank > 0:
		return "M%d" % rank
	var level := GameApp.skill_level(skill_id)
	return "Lv%d" % level if level > 1 else ""

func skill_slot_locked(index: int) -> bool:
	if not _skill_slot_filled(index):
		return false
	var skill_id := ServerRules.slot_skill_id(GameApp.my_class, index + 1)
	return skill_id != 0 and not GameApp.skill_learned(skill_id)

## A6: centered chrome frame; returns false so callers can keep geometric fill.
func _draw_chrome_frame(canvas: Control, file_name: String, center: Vector2, side: float) -> bool:
	var tex := MuTheme.chrome_tex(file_name)
	if tex == null:
		return false
	var half := side * 0.5
	canvas.draw_texture_rect(tex, Rect2(center - Vector2(half, half), Vector2(side, side)), false)
	return true

func _draw_static_skills() -> void:
	var canvas = hud._static_skills
	var font = MuTheme.body_font()
	if font == null:
		font = ThemeDB.fallback_font
	var atk_r: float = _atk_r()
	var skill_r: float = _skill_r()
	var pot_r: float = _pot_r()
	# 4. 右下角技能盘：暗黑金属雕花攻击大圆 + 扇形技能 + 药水小圆
	var atk_c = _attack_center()
	canvas.draw_circle(atk_c, atk_r + 12.0, Color(0.025, 0.04, 0.095, 0.42))
	if not _draw_chrome_frame(canvas, "btn_attack_frame.png", atk_c, atk_r * 2.0 + 16.0):
		canvas.draw_circle(atk_c, atk_r, Color(0.06, 0.095, 0.20, 0.92))
	_draw_round_icon_on(canvas, hud.ICON_DIR + "skill_0.webp", atk_c, atk_r - 6.0)
	canvas.draw_arc(atk_c, atk_r - 3.0, 0.0, TAU, 64, MuTheme.GOLD, 2.0)
	# 图标 → 压暗 → 金圈；空槽整钮隐藏（U8），不画圆、不画名。技能名已去掉（圈下文字难看）。
	for i in range(4):
		if not _skill_slot_filled(i):
			hud._drawn_skill_slots[i] = false
			continue
		hud._drawn_skill_slots[i] = true
		var c = atk_c + _skill_slot_offset(i)
		var is_sel = (i == hud.active_skill_idx)
		if not _draw_chrome_frame(canvas, "btn_skill_frame.png", c, skill_r * 2.0 + 8.0):
			canvas.draw_circle(c, skill_r, Color(0.10, 0.075, 0.065, 0.92))
		_draw_round_icon_on(canvas, _skill_icon_path(i), c, skill_r - 4.0)
		var locked := skill_slot_locked(i)
		if locked:
			canvas.draw_circle(c, skill_r - 1.5, Color(0.05, 0.06, 0.10, 0.72))
		canvas.draw_arc(c, skill_r - 1.0, 0.0, TAU, 64, MuTheme.GOLD if is_sel else MuTheme.GOLD_DIM, 2.4 if is_sel else 1.4)
		# G6: 等级角标画在圆的右上角；未学显示「锁」。
		if font:
			var badge := skill_badge_text(i)
			if not badge.is_empty():
				var badge_center: Vector2 = c + Vector2(skill_r * 0.65, -skill_r * 0.65)
				var badge_r := 11.0
				canvas.draw_circle(badge_center, badge_r, Color(0.05, 0.06, 0.11, 0.94))
				canvas.draw_arc(badge_center, badge_r, 0.0, TAU, 24, MuTheme.GOLD_DIM if locked else MuTheme.GOLD, 1.4)
				var badge_color := Color(0.85, 0.85, 0.92) if locked else MuTheme.TEXT_GOLD
				var bw := 48.0
				canvas.draw_string_outline(font, badge_center + Vector2(-bw * 0.5, 4.0), badge, HORIZONTAL_ALIGNMENT_CENTER, bw, MuTheme.FS_TINY, 2, Color(0.02, 0.02, 0.03))
				canvas.draw_string(font, badge_center + Vector2(-bw * 0.5, 4.0), badge, HORIZONTAL_ALIGNMENT_CENTER, bw, MuTheme.FS_TINY, badge_color)
	# 药水只有红/蓝瓶图标，不显示键盘字母。
	for j in range(2):
		var pc = atk_c + _pot_slot_offset(j)
		if not _draw_chrome_frame(canvas, "btn_potion_frame.png", pc, pot_r * 2.0 + 8.0):
			canvas.draw_circle(pc, pot_r, Color(0.10, 0.075, 0.065, 0.92))
		_draw_round_icon_on(canvas, _skill_icon_path(4 + j), pc, pot_r - 4.0)
		canvas.draw_arc(pc, pot_r, 0.0, TAU, 48, MuTheme.GOLD, 1.5)

## Local bounds of the whole pad (attack + skills + potions) relative to attack center.
func _cluster_local_bounds(scale: float) -> Rect2:
	var atk_r: float = float(hud.ATK_R) * scale
	var skill_r: float = float(hud.SKILL_R) * scale
	var pot_r: float = float(hud.POT_R) * scale
	var r := Rect2(Vector2(-atk_r, -atk_r), Vector2(atk_r * 2.0, atk_r * 2.0))
	for off in hud.SKILL_OFFSETS:
		var c: Vector2 = off * scale
		r = r.merge(Rect2(c - Vector2(skill_r, skill_r), Vector2(skill_r * 2.0, skill_r * 2.0)))
	for off in hud.POT_OFFSETS:
		var c2: Vector2 = off * scale
		r = r.merge(Rect2(c2 - Vector2(pot_r, pot_r), Vector2(pot_r * 2.0, pot_r * 2.0)))
	return r

## Clamp so the pad stays inside the safe area and out of G7's bottom-left 45% stick zone.
func _clamp_attack_center(desired: Vector2, safe: Rect2, scale: float) -> Vector2:
	var local := _cluster_local_bounds(scale)
	var joy_right := safe.position.x + safe.size.x * 0.45
	var min_x := maxf(safe.position.x - local.position.x, joy_right - local.position.x)
	var max_x := safe.end.x - (local.position.x + local.size.x)
	var min_y := safe.position.y - local.position.y
	var max_y := safe.end.y - (local.position.y + local.size.y)
	var cx := desired.x
	var cy := desired.y
	if min_x <= max_x:
		cx = clampf(desired.x, min_x, max_x)
	else:
		cx = max_x
	if min_y <= max_y:
		cy = clampf(desired.y, min_y, max_y)
	else:
		cy = max_y
	return Vector2(cx, cy)

func _attack_center() -> Vector2:
	var safe = hud._safe_rect()
	var scale: float = _pad_scale()
	# scale=1 → ATK_R+20=62, matching the pre-X13 fixed center.
	var margin: float = float(hud.ATK_R) * scale + 20.0
	var base := Vector2(safe.end.x - margin, safe.end.y - margin)
	var desired := base + Vector2(float(GameApp.skill_pad_offset) * float(hud.SKILL_PAD_OFFSET_STEP), 0.0)
	return _clamp_attack_center(desired, safe, scale)

func _skill_cluster_rect(_vp_size: Vector2) -> Rect2:
	var atk_c = _attack_center()
	var atk_r: float = _atk_r()
	var skill_r: float = _skill_r()
	var pot_r: float = _pot_r()
	var r = Rect2(atk_c - Vector2(atk_r, atk_r), Vector2(atk_r * 2.0, atk_r * 2.0))
	for i in range(hud.SKILL_OFFSETS.size()):
		if not _skill_slot_filled(i):
			continue
		var c: Vector2 = atk_c + _skill_slot_offset(i)
		r = r.merge(Rect2(c - Vector2(skill_r, skill_r), Vector2(skill_r * 2.0, skill_r * 2.0)))
	for j in range(hud.POT_OFFSETS.size()):
		var pc: Vector2 = atk_c + _pot_slot_offset(j)
		r = r.merge(Rect2(pc - Vector2(pot_r, pot_r), Vector2(pot_r * 2.0, pot_r * 2.0)))
	return r

## Potions and vitals are authoritative on the server, including shortcuts.
func use_hp_potion() -> void:
	hud.item_detail.quick_potion(101)

func use_mp_potion() -> void:
	hud.item_detail.quick_potion(102)

func _on_skill_button_pressed(index: int) -> void:
	cast_skill(index)

## 普攻与挂机共用地图的目标优先级和出手门控，不绕过冷却或攻击前摇。
func _on_attack_button_pressed() -> void:
	var ctrl = hud._player_controller()
	if ctrl == null:
		return
	var mw: Node = ctrl.get("map_world")
	if mw == null or not mw.has_method("request_basic_attack"): return
	mw.request_basic_attack()
	mw._process_combat_auto_attack()

## G8: cycle the lock through eligible targets within 12 tiles, nearest first.
func _on_target_switch_pressed() -> void:
	var ctrl = hud._player_controller()
	if ctrl == null:
		return
	var mw: Node = ctrl.get("map_world")
	if mw == null or not mw.has_method("cycle_target"): return
	mw.cycle_target()

## 触控施法入口：与键盘 1~4 / Space 走完全相同的 PlayerController.trigger_mu_skill()。
## 药水槽则调用与键盘 Q（红药）及 use_mp_potion()（蓝药，无独立键盘绑定）相同入口。
func cast_skill(index: int) -> void:
	if index < 0 or index >= hud.SKILLS.size():
		return
	var sk: Dictionary = hud.SKILLS[index]
	if str(sk.get("kind", "skill")) == "potion":
		if str(sk.get("potion", "hp")) == "hp":
			use_hp_potion()
		else:
			use_mp_potion()
		return
	var server_id := ServerRules.slot_skill_id(GameApp.my_class, index + 1)
	if server_id == 0:
		return
	if not GameApp.skill_learned(server_id):
		if hud.has_method("open_skills"):
			hud.open_skills()
		return
	var ctrl = hud._player_controller()
	if ctrl == null:
		return
	if ctrl.has_method("trigger_mu_skill"):
		ctrl.trigger_mu_skill(int(sk.get("skill_id", index + 1)))

## 技能槽显示名：技能槽映射到服务端真实技能（server/configs/skills.yaml），
## 药水槽保持本地名字。
func _skill_display_name(index: int) -> String:
	if index < 0 or index >= hud.SKILLS.size():
		return ""
	var sk: Dictionary = hud.SKILLS[index]
	if str(sk.get("kind", "skill")) != "skill":
		return str(sk["name"])
	return ServerRules.slot_skill_name(GameApp.my_class, index + 1)

# Resolve artwork from the very same live slot mapping used by request_skill.
func _skill_icon_path(index: int) -> String:
	if index < 0 or index >= hud.SKILLS.size():
		return ""
	if index >= 4:
		return hud.ICON_DIR + "potion_%s.webp" % str(hud.SKILLS[index]["potion"])
	var server_id = ServerRules.slot_skill_id(GameApp.my_class, index + 1)
	return hud.ICON_DIR + "skill_%d.webp" % ServerRules.skill_icon_id(server_id) if server_id != 0 else ""

# Circular UV-mapped polygon clips square artwork without changing touch targets.
func _draw_round_icon(path: String, center: Vector2, radius: float) -> void:
	_draw_round_icon_on(hud, path, center, radius)

func _draw_round_icon_on(canvas: Control, path: String, center: Vector2, radius: float) -> void:
	if path.is_empty():
		return
	if not hud._icon_cache.has(path):
		var pref = hud.get_node_or_null("UiPrefetch") if hud else null
		if pref and pref.has_method("take_texture"):
			hud._icon_cache[path] = pref.take_texture(path)
		else:
			hud._icon_cache[path] = load(path)
	var texture: Texture2D = hud._icon_cache[path]
	if texture == null:
		return
	var key = Vector3(center.x, center.y, radius)
	if not hud._icon_geometry.has(key):
		var points = PackedVector2Array()
		var uvs = PackedVector2Array()
		for step in range(64):
			var direction = Vector2.from_angle(TAU * float(step) / 64.0)
			points.append(center + direction * radius)
			uvs.append(Vector2.ONE * 0.5 + direction * 0.5)
		hud._icon_geometry[key] = [points, uvs]
	var geometry: Array = hud._icon_geometry[key]
	canvas.draw_polygon(geometry[0], PackedColorArray([Color.WHITE]), geometry[1], texture)

func notify_skill(skill_id: int) -> void:
	hud.active_skill_idx = clampi(skill_id - 1, 0, 3)
	hud._skill_flash = 0.65
	# X12: slot is 1-based HUD index; resolve server skill id for local buff estimate.
	var server_id := ServerRules.slot_skill_id(GameApp.my_class, skill_id)
	var buff_bar = hud.get_node_or_null("BuffBar")
	if buff_bar != null and buff_bar.has_method("on_skill_cast"):
		buff_bar.on_skill_cast(server_id)
	hud.queue_redraw()

## U12: remaining cooldown seconds for a 0-based skill slot (test inject or map_world).
func _skill_cd_remaining(index: int) -> float:
	if index < 0 or index >= 4:
		return 0.0
	if hud._test_skill_cd.has(index):
		return maxf(0.0, float(hud._test_skill_cd[index].get("remaining", 0.0)))
	var ctrl = hud._player_controller()
	if ctrl != null and is_instance_valid(ctrl.map_world) and ctrl.map_world.has_method("skill_cooldown_remaining"):
		return maxf(0.0, float(ctrl.map_world.skill_cooldown_remaining(index + 1)))
	return 0.0

func _skill_cd_total(index: int) -> float:
	if hud._test_skill_cd.has(index):
		return maxf(float(hud._test_skill_cd[index].get("total", 0.0)), 0.001)
	var sid = ServerRules.slot_skill_id(GameApp.my_class, index + 1)
	if sid == 0:
		return 0.001
	return maxf(float(ServerRules.skill_cd_ms(sid)) / 1000.0, 0.001)

## U12: >1s → integer (ceil); <1s → one decimal. Exactly 1.0 shows "1".
func format_skill_cd_text(remaining: float) -> String:
	if remaining <= 0.0:
		return ""
	if remaining > 1.0:
		return "%d" % ceili(remaining)
	if is_equal_approx(remaining, 1.0):
		return "1"
	return "%.1f" % maxf(0.1, remaining)

func skill_cd_text(index: int) -> String:
	return format_skill_cd_text(_skill_cd_remaining(index))

func _skill_mana_insufficient(index: int) -> bool:
	if not _skill_slot_filled(index):
		return false
	var sid = ServerRules.slot_skill_id(GameApp.my_class, index + 1)
	var cost = ServerRules.skill_mp(sid)
	if cost <= 0:
		return false
	return hud._mp + 0.00001 < float(cost)

func skill_shows_low_mana(index: int) -> bool:
	return _skill_mana_insufficient(index)

## G9: blue "cur/need" MP text shown while mana is short; empty otherwise.
## Cost comes from the server skill table, current MP from AttrSync (hud._mp).
func skill_low_mana_text(index: int) -> String:
	if not _skill_mana_insufficient(index):
		return ""
	var sid = ServerRules.slot_skill_id(GameApp.my_class, index + 1)
	return "%d/%d" % [int(floor(hud._mp)), ServerRules.skill_mp(sid)]

## G9: locked hostile target beyond the slot skill's server range -> red border.
func skill_out_of_range(index: int) -> bool:
	if not _skill_slot_filled(index):
		return false
	if hud._test_skill_out_of_range.has(index):
		return bool(hud._test_skill_out_of_range[index])
	var ctrl = hud._player_controller()
	if ctrl == null:
		return false
	var mw = ctrl.get("map_world")
	if mw == null or not is_instance_valid(mw) or not mw.has_method("skill_target_out_of_range"):
		return false
	return bool(mw.skill_target_out_of_range(ServerRules.slot_skill_id(GameApp.my_class, index + 1)))

## Clockwise remaining-CD pie (from 12 o'clock). fraction=1 → full cover.
func _draw_cooldown_sweep(center: Vector2, radius: float, fraction: float) -> void:
	fraction = clampf(fraction, 0.0, 1.0)
	if fraction <= 0.001:
		return
	var start := -PI * 0.5
	var sweep := TAU * fraction
	var shade := Color(0.015, 0.012, 0.025, 0.81)
	if fraction >= 0.999:
		hud.draw_circle(center, radius, shade)
	else:
		# Fixed upper bound: centre plus at most 65 points, no per-frame nodes.
		var steps := maxi(3, ceili(64.0 * fraction))
		var points := PackedVector2Array()
		points.resize(steps + 2)
		points[0] = center
		for i in range(steps + 1):
			points[i + 1] = center + Vector2.from_angle(start + sweep * i / steps) * radius
		hud.draw_colored_polygon(points, shade)
	var tip := center + Vector2.from_angle(start + sweep) * radius
	hud.draw_arc(center, radius, start, start + sweep, 48, MuTheme.GOLD, 2.4, true)
	hud.draw_line(center, tip, Color(1.0, 0.82, 0.42, 0.6), 1.3, true)
	hud.draw_circle(tip, 2.1, MuTheme.GOLD_HI)

func _digits(font: Font, c: Vector2, text: String, pixels: int, color: Color) -> void:
	var pos := (c + Vector2(-32, pixels * 0.36)).round()
	hud.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, 64, pixels, 4, Color.BLACK)
	hud.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, 64, pixels, color)

func _badge(font: Font, c: Vector2, text: String, plate: StyleBox, ink: Color) -> void:
	var width := maxf(18, font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 8)
	hud.draw_style_box(plate, Rect2(c - Vector2(width * 0.5, 9), Vector2(width, 18)))
	_digits(font, c, text, 14, ink)

func _draw_potions(font: Font, atk_c: Vector2) -> void:
	if not hud.item_detail:
		return
	var radius := _pot_r()
	for j in range(2):
		var c := atk_c + _pot_slot_offset(j)
		var count: int = hud.item_detail.potion_counts[j]
		var wait: float = hud.item_detail.potion_wait[j]
		if count == 0:
			hud.draw_circle(c, radius - 1, Color(0.02, 0.02, 0.04, 0.64))
		if wait > 0.0:
			_digits(font, c + Vector2.UP * 4, format_skill_cd_text(wait), 16, Color.WHITE)
		var stack := str(count) if count <= 999 else "999+"
		_badge(font, c + Vector2(0, radius - 5), stack, _gold_badge, MuTheme.GOLD_HI if count else Color.SALMON)

func _draw_skill_runtime_overlays(font: Font) -> void:
	var atk_c = _attack_center()
	var skill_r: float = _skill_r()
	for i in range(4):
		if not _skill_slot_filled(i):
			continue
		var c = atk_c + _skill_slot_offset(i)
		var low_mana = _skill_mana_insufficient(i)
		var out_of_range = skill_out_of_range(i)
		var mp_text = skill_low_mana_text(i)
		hud._skill_visual_state[i] = {"grey": low_mana, "mp_text": mp_text, "red_border": out_of_range}
		if low_mana:
			hud.draw_circle(c, skill_r - 1.5, Color(0.025, 0.16, 0.42, 0.69))
			hud.draw_arc(c, skill_r - 1.0, 0.0, TAU, 64, hud.SKILL_LOW_MANA_BORDER, 2.4)
		if out_of_range:
			# G9: red border wins over the blue/gold ring so range is readable at a glance.
			hud.draw_arc(c, skill_r - 1.0, 0.0, TAU, 64, hud.SKILL_OUT_OF_RANGE_BORDER, 3.0)
		var rem: float = _skill_cd_remaining(i)
		if rem > 0.0:
			var total = _skill_cd_total(i)
			var frac := clampf(rem / total, 0.0, 1.0)
			_draw_cooldown_sweep(c, skill_r - 5.0, frac)
			if font:
				_digits(font, c + Vector2.UP * 2, format_skill_cd_text(rem), 21, Color.WHITE)
		elif hud._skill_cd_end_flash[i] > 0.0 and not (low_mana or out_of_range or skill_slot_locked(i)):
			var pulse = clampf(hud._skill_cd_end_flash[i] / hud.SKILL_CD_FLASH_SEC, 0.0, 1.0)
			var width = 2.0 + 2.2 * pulse
			var gold = MuTheme.GOLD_HI.lerp(MuTheme.GOLD, 1.0 - pulse)
			gold.a = pulse
			hud.draw_circle(c, skill_r - 2, Color(1, 0.86, 0.4, pulse * 0.35))
			hud.draw_arc(c, skill_r - 1.0, 0.0, TAU, 64, gold, width, true)
		if font:
			# The MP badge replaces the keycap rather than covering it with two labels.
			var foot: Vector2 = c + Vector2(0, skill_r - 5)
			# The dash control overlaps the lower-right edge of the first disc.
			if i == 0:
				foot.x -= 14.0 if low_mana else 5.0
			if low_mana:
				_badge(font, foot, mp_text, _mana_badge, hud.SKILL_LOW_MANA_TEXT.lightened(0.45))
			else:
				_badge(font, foot, str(i + 1), _gold_badge, MuTheme.GOLD_HI)
	if font:
		_draw_potions(font, atk_c)

