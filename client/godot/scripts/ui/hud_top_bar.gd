# res://scripts/ui/hud_top_bar.gd
extends RefCounted
class_name HudTopBar

## Extracted from mu_hud.gd (U14). Holds a back-ref to the HUD Control; behavior unchanged.
var hud: Control
var guide := preload("res://scripts/ui/wayfinding.gd").new()
var pk_button: Button
var pk_count_label: Label

func _init(p_hud: Control) -> void:
	hud = p_hud

const FrameObserver = preload("res://scripts/game/frame_observer.gd")

func _refresh_map_title() -> void:
	if hud._map_title == null:
		return
	hud._title_map_id = GameApp.map_id
	hud._map_title.text = GameApp.map_id
	var world = hud.get_parent().get_parent()
	if world != null and world.has_method("map_display_name"):
		hud._map_title.text = world.map_display_name()
	var guide_ui = hud.get_node_or_null("FieldGuide")
	if guide_ui and guide_ui.state.get("map") == GameApp.map_id and guide_ui.state.has("weather"):
		hud._map_title.text += " · " + str(guide_ui.state.weather)

## 按视口尺寸摆放按钮与屏蔽层（_draw 用的也是同一组常量）。
func _update_camera_height_label(index: int) -> void:
	hud._camera_height_button.text = CameraFollow.HEIGHT_PRESETS[index]["label"]

## Overridable via _debug_build_override so tests can simulate release mode.
func _is_debug_build() -> bool:
	if hud._debug_build_override != null:
		return bool(hud._debug_build_override)
	return OS.is_debug_build()

func _debug_labels_visible() -> bool:
	return GameApp.show_fps

func _make_diagnostic_label(label_name: String) -> Label:
	var label = Label.new()
	label.name = label_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.focus_mode = Control.FOCUS_NONE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", MuTheme.FS_TINY)
	label.add_theme_constant_override("outline_size", 3)
	label.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.03, 0.95))
	hud.add_child(label)
	return label

func fps_color(fps: int) -> Color:
	if fps >= 50:
		return hud.PING_GREEN
	if fps >= 30:
		return hud.PING_YELLOW
	return hud.PING_RED

func _refresh_fps() -> void:
	if hud._fps_label == null:
		return
	var fps = Engine.get_frames_per_second()
	hud._fps_label.text = "FPS: %d" % fps
	hud._fps_label.add_theme_color_override("font_color", fps_color(fps))
	if FrameObserver.enabled:
		if not is_instance_valid(hud._sample_label):
			hud._sample_label = Label.new()
			hud._sample_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			MuTheme.apply_tiny_outlined(hud._sample_label)
			hud.add_child(hud._sample_label)
		hud._sample_label.position = Vector2(12, 112)
		var s = FrameObserver.snapshot(hud.get_viewport())
		hud._sample_label.text = "P95 %.1f / P99 %.1f ms · %d×%d" % [s.p95_ms, s.p99_ms, s.drawable[0], s.drawable[1]]
		FrameObserver.flush(hud.get_viewport())

func ping_color(rtt_ms: int) -> Color:
	if rtt_ms < 0:
		return hud.PING_GREY
	if rtt_ms < 80:
		return hud.PING_GREEN
	if rtt_ms <= 150:
		return hud.PING_YELLOW
	return hud.PING_RED

func set_ping_ms(rtt_ms: int) -> void:
	if hud._ping_label == null:
		return
	if rtt_ms < 0:
		hud._ping_label.text = "PING: --"
	else:
		hud._ping_label.text = "PING: %dms" % rtt_ms
	hud._ping_label.add_theme_color_override("font_color", ping_color(rtt_ms))

## Injected pong: payload is the client's send timestamp (Time.get_ticks_msec()).
func apply_pong(sent_ms: int) -> void:
	var rtt = Time.get_ticks_msec() - sent_ms
	if rtt < 0:
		rtt = 0
	set_ping_ms(rtt)

func _minimap_rect(_vp_size: Vector2) -> Rect2:
	var safe = hud._safe_rect()
	return Rect2(safe.end.x - hud.MINIMAP_SIZE - hud.MINIMAP_MARGIN, safe.position.y + hud.TOP_RIGHT_RESERVED, hud.MINIMAP_SIZE, hud.MINIMAP_SIZE)

func _minimap_circle_info(rect: Rect2) -> Dictionary:
	var banner_h = hud.MAP_BANNER_H
	var avail = Rect2(rect.position + Vector2(0.0, banner_h + 2.0), Vector2(rect.size.x, maxf(8.0, rect.size.y - banner_h - 2.0)))
	var radius = minf(avail.size.x, avail.size.y) * 0.5 - 2.0
	if rect.size.x == hud.MINIMAP_SIZE and rect.size.y == hud.MINIMAP_SIZE:
		# The radar occupies only 79% of the frame diameter. Keep the entire rim below the title.
		radius *= 0.79
	return {
		"center": avail.get_center(),
		"radius": maxf(radius, 8.0),
		"banner": Rect2(rect.position, Vector2(rect.size.x, banner_h)),
	}

## Each marker: {x, y, kind, self}; coordinates are grid tiles.
func set_minimap_entities(entities: Array, map_size: Vector2 = Vector2(100, 100)) -> void:
	guide.sample(hud._map_world(), hud._map_meta.get("safe_rect", []))
	hud.quest_feedback.queue_redraw()
	if hud._npc_dialog:
		hud._npc_dialog.update_route(guide.route_text)
		hud._sync_guidance()
	hud._markers = entities
	hud._map_size = Vector2(maxf(map_size.x, 1.0), maxf(map_size.y, 1.0))
	hud.queue_redraw()

func _draw_minimap(rect: Rect2) -> void:
	_draw_minimap_on(hud, rect)
	if hud._panel == "":
		guide.draw_edge(hud, hud._safe_rect())

func _tile_to_circle_pos(center: Vector2, radius: float, tile_f: Vector2) -> Vector2:
	var map_sz: Vector2 = hud._map_size
	var uv: Vector2 = (tile_f / map_sz).clamp(Vector2.ZERO, Vector2.ONE)
	return center + (uv - Vector2(0.5, 0.5)) * (radius * 2.0)

func _collect_map_pois() -> Dictionary:
	var npcs: Array = []
	var monsters: Array = []
	var players: Array = []
	var self_marker: Dictionary = {}
	for m: Dictionary in hud._markers:
		var k := int(m.get("kind", 0))
		if m.get("self", false):
			self_marker = m
		elif k == 2:
			var nm := str(m.get("name", ""))
			if int(m.get("id", 0)) == 9001 or nm == "铠甲展示" or "卫兵" in nm:
				continue
			npcs.append(m)
		elif k == 1:
			monsters.append(m)
		else:
			players.append(m)
	npcs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var id_a := int(a.get("id", 0))
		var id_b := int(b.get("id", 0))
		if id_a != id_b:
			return id_a < id_b
		return str(a.get("name", "")) < str(b.get("name", ""))
	)
	var portals: Array = hud._map_meta.get("portals", [])
	return {
		"npcs": npcs,
		"monsters": monsters,
		"players": players,
		"portals": portals,
		"self": self_marker,
	}

func _draw_clipped_safe_rect(canvas: Control, center: Vector2, radius: float) -> void:
	var sr: Array = hud._map_meta.get("safe_rect", [])
	if sr.size() < 4:
		return
	var p0 := _tile_to_circle_pos(center, radius, Vector2(float(sr[0]), float(sr[1])))
	var p1 := _tile_to_circle_pos(center, radius, Vector2(float(sr[2]), float(sr[3])))
	var r := Rect2(p0, p1 - p0).abs()
	if r.get_center().distance_to(center) > radius - 4.0:
		return
	canvas.draw_rect(r, Color(0.85, 0.68, 0.25, 0.10), true)
	canvas.draw_rect(r, Color(0.92, 0.76, 0.34, 0.55), false, 1.3)

func _draw_diamond(canvas: Control, pos: Vector2, half: float, fill: Color, border: Color) -> void:
	var pts := PackedVector2Array([
		pos + Vector2(0.0, -half),
		pos + Vector2(half, 0.0),
		pos + Vector2(0.0, half),
		pos + Vector2(-half, 0.0),
	])
	canvas.draw_colored_polygon(pts, fill)
	var ring := PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]])
	canvas.draw_polyline(ring, border, 1.2)

func _draw_minimap_on(canvas: Control, rect: Rect2) -> void:
	var info = _minimap_circle_info(rect)
	var center: Vector2 = info["center"]
	var radius: float = info["radius"]
	var banner: Rect2 = info["banner"]
	var is_large := canvas != hud
	var font := MuTheme.body_font()
	if font == null:
		font = ThemeDB.fallback_font
	var pois := _collect_map_pois()
	var self_m: Dictionary = pois["self"]
	var self_tile := Vector2i(int(round(float(self_m.get("x", 0)))), int(round(float(self_m.get("y", 0))))) if not self_m.is_empty() else Vector2i(hud._map_meta.get("self_tile", Vector2i(-1, -1)))

	if is_large:
		# Big atlas: crisp top title strip showing live player coordinates instead of stretching minimap banner.
		var title_w := minf(rect.size.x - 108.0, radius * 2.15)
		var title_r := Rect2(Vector2(center.x - title_w * 0.5, rect.position.y + 4.0), Vector2(title_w, 28.0))
		canvas.draw_rect(title_r, Color(0.11, 0.08, 0.055, 0.94), true)
		canvas.draw_rect(title_r, MuTheme.GOLD_DIM, false, 1.3)
		var mname := str(hud._map_meta.get("map_name", hud._map_title.text if hud._map_title else "地图"))
		var header_txt := "%s  ·  (%d, %d)" % [mname, self_tile.x, self_tile.y] if self_tile.x >= 0 else mname
		canvas.draw_string_outline(font, Vector2(title_r.position.x + 8.0, title_r.position.y + 20.0), header_txt, HORIZONTAL_ALIGNMENT_CENTER, title_r.size.x - 16.0, MuTheme.FS_BODY, 3, MuTheme.FONT_OUTLINE)
		canvas.draw_string(font, Vector2(title_r.position.x + 8.0, title_r.position.y + 20.0), header_txt, HORIZONTAL_ALIGNMENT_CENTER, title_r.size.x - 16.0, MuTheme.FS_BODY, MuTheme.TEXT_GOLD)
	else:
		var title_box := MuTheme.title_bar_style(banner.size.x)
		if title_box.texture != null:
			title_box.draw(canvas.get_canvas_item(), banner)
		else:
			canvas.draw_rect(banner, Color(0.08, 0.06, 0.04, 0.85), true)
		canvas.draw_rect(banner, MuTheme.GOLD_DIM, false, 1.2)

	canvas.draw_circle(center, radius, Color(0.045, 0.041, 0.036, 0.9))
	# Only the compact radar follows the player. Atlas click UVs stay absolute.
	var extent: Vector2 = hud._map_size * 0.5
	var focus := extent
	if not is_large and self_tile.x >= 0:
		focus = Vector2(self_m.get("x", self_tile.x), self_m.get("y", self_tile.y))
		extent = Vector2.ONE * guide.RANGE
	var scale := Vector2.ONE * radius / extent
	if guide.terrain:
		guide.Terrain.paint(canvas, guide.terrain, center, radius, focus, extent)
	# Cartographic rings & axes clipped strictly inside circle
	var grid_col := Color(0.55, 0.48, 0.30, 0.20 if not is_large else 0.24)
	canvas.draw_arc(center, radius * 0.5, 0.0, TAU, 48, grid_col, 1.0)
	if is_large:
		for frac: float in [0.25, 0.75]:
			var off: float = (frac - 0.5) * radius * 2.0
			var span: float = sqrt(maxf(0.0, radius * radius - off * off)) - 4.0
			canvas.draw_line(Vector2(center.x - span, center.y + off), Vector2(center.x + span, center.y + off), Color(0.55, 0.48, 0.30, 0.14), 1.0)
			canvas.draw_line(Vector2(center.x + off, center.y - span), Vector2(center.x + off, center.y + span), Color(0.55, 0.48, 0.30, 0.14), 1.0)
	canvas.draw_line(Vector2(center.x - radius + 4.0, center.y), Vector2(center.x + radius - 4.0, center.y), grid_col, 1.0)
	canvas.draw_line(Vector2(center.x, center.y - radius + 4.0), Vector2(center.x, center.y + radius - 4.0), grid_col, 1.0)

	if is_large:
		_draw_clipped_safe_rect(canvas, center, radius)

	if is_large:
		var map_sz: Vector2 = hud._map_size
		# Coordinate ticks (25, 50, 75) along top horizontal diameter & regional monster zone labels
		for g: int in [25, 50, 75]:
			var gx: float = center.x + (float(g) / map_sz.x - 0.5) * radius * 2.0
			if absf(gx - center.x) < radius - 14.0:
				canvas.draw_string(font, Vector2(gx - 12.0, center.y - 4.0), str(g), HORIZONTAL_ALIGNMENT_CENTER, 24.0, MuTheme.FS_TINY, Color(0.70, 0.64, 0.48, 0.70))
		for z: Dictionary in hud._map_meta.get("zones", []):
			var zpos := _tile_to_circle_pos(center, radius, Vector2(float(z.get("x", 0)), float(z.get("y", 0))))
			if zpos.distance_to(center) <= radius - 22.0:
				var zname := str(z.get("name", ""))
				canvas.draw_string_outline(font, Vector2(zpos.x - 42.0, zpos.y + 4.0), zname, HORIZONTAL_ALIGNMENT_CENTER, 84.0, MuTheme.FS_TINY, 2, MuTheme.FONT_OUTLINE)
				canvas.draw_string(font, Vector2(zpos.x - 42.0, zpos.y + 4.0), zname, HORIZONTAL_ALIGNMENT_CENTER, 84.0, MuTheme.FS_TINY, Color(0.92, 0.62, 0.48, 0.90))

	var frame_tex := MuTheme.chrome_tex("minimap_frame.png")
	if frame_tex == null or is_large:
		canvas.draw_arc(center, radius, 0.0, TAU, 64, MuTheme.GOLD, 2.4 if is_large else 2.2)
		if is_large:
			canvas.draw_arc(center, radius - 3.0, 0.0, TAU, 64, Color(0.32, 0.25, 0.14, 0.9), 1.0)
	guide.draw_route(canvas, center, radius, focus, scale)

	# 1) Monsters & other players
	for m: Dictionary in pois["monsters"]:
		var mpos := center + (Vector2(m.x, m.y) - focus) * scale
		if mpos.distance_to(center) <= radius - 4.0:
			canvas.draw_circle(mpos, 3.3, guide.INK)
			canvas.draw_circle(mpos, 2.3, Color("ff9283"))
	for p: Dictionary in pois["players"]:
		var ppos := center + (Vector2(p.x, p.y) - focus) * scale
		if p.get("party", false):
			ppos = center + (ppos-center).limit_length(radius-6)
			canvas.draw_circle(ppos, 4.8, guide.INK)
			canvas.draw_line(ppos-Vector2(0,3.5), ppos+Vector2(0,3.5), Color("63ed98"), 2.4)
			canvas.draw_line(ppos-Vector2(3.5,0), ppos+Vector2(3.5,0), Color("63ed98"), 2.4)
		elif ppos.distance_to(center) <= radius - 4.0:
			canvas.draw_circle(ppos, 3.5, guide.INK)
			canvas.draw_circle(ppos, 2.5, Color("fff6dc"))

	# 2) Portals (cyan diamond + badge on large map)
	for portal in pois["portals"]:
		var tpos := center + (Vector2(portal.x, portal.y) - focus) * scale
		tpos = center + (tpos-center).limit_length(radius-7)
		if tpos.distance_to(center) <= radius - 6.0:
			_draw_diamond(canvas, tpos, 6, Color("55eeff"), guide.INK)
			canvas.draw_circle(tpos, 2.4, guide.INK)
			if is_large:
				canvas.draw_string_outline(font, Vector2(tpos.x - 10.0, tpos.y - 8.0), "传", HORIZONTAL_ALIGNMENT_CENTER, 20.0, MuTheme.FS_TINY, 2, MuTheme.FONT_OUTLINE)
				canvas.draw_string(font, Vector2(tpos.x - 10.0, tpos.y - 8.0), "传", HORIZONTAL_ALIGNMENT_CENTER, 20.0, MuTheme.FS_TINY, Color(0.48, 0.94, 1.0))

	# 3) NPCs (numbered gold medallions on big map so central city markers never overlap!)
	var npc_list: Array = pois["npcs"]
	for idx in range(npc_list.size()):
		var n: Dictionary = npc_list[idx]
		var npos := center + (Vector2(n.x, n.y) - focus) * scale
		if npos.distance_to(center) > radius - (7.0 if is_large else 4.0):
			continue
		if is_large:
			canvas.draw_circle(npos, 7.2, Color(0.10, 0.08, 0.05, 0.96))
			canvas.draw_circle(npos, 5.8, Color(0.88, 0.70, 0.26))
			var num_str := str(idx + 1)
			canvas.draw_string(font, Vector2(npos.x - 6.0, npos.y + 4.0), num_str, HORIZONTAL_ALIGNMENT_CENTER, 12.0, MuTheme.FS_TINY, Color(0.08, 0.06, 0.04))
		else:
			_draw_diamond(canvas, npos, 4.2, Color("ffda78"), guide.INK)

	guide.draw_pins(canvas, center, radius, focus, scale)
	var field = hud.get_node_or_null("FieldGuide")
	if field and field.state.get("map") == GameApp.map_id and field.state.has("site") and not field.state.done:
		var cave := center + ((Vector2(field.state.x, field.state.y) - focus) * scale).limit_length(radius - 11)
		canvas.draw_circle(cave, 10, Color("102925"))
		canvas.draw_arc(cave, 7, PI, TAU, 14, Color("85e6cf"), 3, true)
		canvas.draw_line(cave + Vector2(-7,3), cave + Vector2(7,3), Color("85e6cf"), 2)
	var hunt := GameApp.treasure
	if int(hunt.get("stage", 0)) > 0 and hunt.mapId == GameApp.map_id:
		var pin := center + ((Vector2(hunt.x, hunt.y) - focus) * scale).limit_length(radius - 11)
		canvas.draw_circle(pin, 10, Color("25160c"))
		_draw_diamond(canvas, pin, 9, Color("b44b19"), Color("ffdd75"))
		for sign_x in [-1, 1]:
			var d := Vector2(sign_x * 4, 4)
			canvas.draw_line(pin - d, pin + d, Color("fff5ab"), 2.5, true)

	# 4) Self marker (bright cyan-white ring + heading chevron)
	if not self_m.is_empty():
		var spos := center + (Vector2(self_m.x, self_m.y) - focus) * scale
		spos = center + (spos-center).limit_length(radius-7)
		if spos.distance_to(center) <= radius - 4.0:
			var yaw := float(hud._map_meta.get("facing_yaw", 0.0))
			var dir := Vector2(sin(yaw), cos(yaw)).normalized()
			var r_self := 5.2 if is_large else 4.2
			canvas.draw_circle(spos, r_self + 1.8, Color(0.05, 0.12, 0.22, 0.95))
			canvas.draw_circle(spos, r_self, Color(0.32, 0.88, 1.0))
			var wing := dir.orthogonal() * 3.6
			canvas.draw_colored_polygon(PackedVector2Array([spos+dir*10, spos+wing+dir*3, spos-wing+dir*3]), Color.WHITE)
			canvas.draw_circle(spos, 2, Color.WHITE)

	if frame_tex != null and not is_large:
		var side := minf(rect.size.x + 18.0, 2.0 * radius / 0.79)
		canvas.draw_texture_rect(frame_tex, Rect2(center - Vector2(side, side) * 0.5, Vector2(side, side)), false)

	# 5) Compact live coordinate + safe/PK zone pill tucked inside bottom edge of HUD minimap
	if not is_large and self_tile.x >= 0:
		var sr: Array = hud._map_meta.get("safe_rect", [])
		var in_safe := sr.size() >= 4 and self_tile.x >= int(sr[0]) and self_tile.y >= int(sr[1]) and self_tile.x <= int(sr[2]) and self_tile.y <= int(sr[3])
		var zone_tag := "安全" if in_safe else "危险"
		var zone_col := Color(0.32, 0.92, 0.54) if in_safe else Color(1.0, 0.36, 0.28)
		if Time.get_ticks_msec() < guide.arrived_until:
			zone_tag = "已抵达"
			zone_col = guide.ROUTE
		var coord_txt := "%s (%d,%d)" % [zone_tag, self_tile.x, self_tile.y]
		var pill_w := 98.0
		var pill_h := 16.0
		var pill := Rect2(Vector2(center.x - pill_w * 0.5, rect.end.y - pill_h), Vector2(pill_w, pill_h))
		canvas.draw_rect(pill, Color(0.04, 0.055, 0.12, 0.92), true)
		canvas.draw_rect(pill, zone_col * Color(1, 1, 1, 0.72), false, 1.0)
		canvas.draw_string_outline(font, Vector2(pill.position.x, pill.position.y + 12.0), coord_txt, HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, MuTheme.FS_TINY, 2, MuTheme.FONT_OUTLINE)
		canvas.draw_string(font, Vector2(pill.position.x, pill.position.y + 12.0), coord_txt, HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, MuTheme.FS_TINY, zone_col)

func compute_map_atlas_layout(panel_rect: Rect2) -> Dictionary:
	var map_rect := panel_rect.grow(-6.0)
	var info = _minimap_circle_info(map_rect)
	var center: Vector2 = info["center"]
	var radius: float = info["radius"]
	var left_space := (center.x - radius) - (panel_rect.position.x + 18.0)
	var right_space := (panel_rect.end.x - 18.0) - (center.x + radius)
	if left_space < 110.0 or right_space < 110.0:
		return {}
	var left_r := Rect2(panel_rect.position.x + 18.0, panel_rect.position.y + 42.0, left_space - 8.0, panel_rect.size.y - 62.0)
	var right_x := center.x + radius + 8.0
	var right_r := Rect2(right_x, panel_rect.position.y + 42.0, panel_rect.end.x - 18.0 - right_x, panel_rect.size.y - 62.0)
	var pois := _collect_map_pois()
	var entries: Array = []
	for portal in pois["portals"]:
		entries.append({
			"badge": "传",
			"name": str(portal.get("name", "传送门")),
			"tile": Vector2i(int(portal.get("x", 0)), int(portal.get("y", 0))),
			"col": Color(0.48, 0.94, 1.0),
		})
	var npc_list: Array = pois["npcs"]
	for idx in range(npc_list.size()):
		var n: Dictionary = npc_list[idx]
		entries.append({
			"badge": str(idx + 1),
			"name": str(n.get("name", "NPC")),
			"tile": Vector2i(roundi(float(n.get("x", 0))), roundi(float(n.get("y", 0)))),
			"col": MuTheme.TEXT_GOLD,
		})
	var rows: Array = []
	var ry := right_r.position.y + 28.0
	var row_h := 28.0
	for entry: Dictionary in entries:
		if ry + row_h > right_r.end.y - 4.0:
			break
		var row_r := Rect2(right_r.position.x + 6.0, ry, right_r.size.x - 12.0, row_h - 3.0)
		var out: Dictionary = entry.duplicate()
		out["rect"] = row_r
		rows.append(out)
		ry += row_h
	return {
		"left_r": left_r,
		"right_r": right_r,
		"rows": rows,
	}

func draw_map_atlas_chrome(canvas: Control, panel_rect: Rect2) -> void:
	hud._map_poi_hits.clear()
	var layout := compute_map_atlas_layout(panel_rect)
	if layout.is_empty():
		return
	var left_r: Rect2 = layout["left_r"]
	var right_r: Rect2 = layout["right_r"]
	var rows: Array = layout["rows"]
	var font := MuTheme.body_font()
	if font == null:
		font = ThemeDB.fallback_font

	# Left sidebar: Legend + Safe Zone & Wild Zones
	canvas.draw_rect(left_r, Color(0.08, 0.065, 0.052, 0.84), true)
	canvas.draw_rect(left_r, MuTheme.GOLD_DIM, false, 1.0)
	var ly := left_r.position.y + 20.0
	canvas.draw_string(font, Vector2(left_r.position.x + 8.0, ly), "图例说明", HORIZONTAL_ALIGNMENT_LEFT, left_r.size.x - 16.0, MuTheme.FS_SMALL, MuTheme.TEXT_GOLD)
	ly += 10.0
	canvas.draw_line(Vector2(left_r.position.x + 8.0, ly), Vector2(left_r.end.x - 8.0, ly), MuTheme.GOLD_DIM, 1.0)
	ly += 16.0
	var legend := [
		{"col": Color(0.32, 0.88, 1.0), "shape": "dot", "txt": "当前角色"},
		{"col": Color(0.88, 0.70, 0.26), "shape": "dot", "txt": "城内 NPC"},
		{"col": Color(0.28, 0.86, 1.0), "shape": "diamond", "txt": "传送门"},
		{"col": Color("ff9283"), "shape": "dot", "txt": "怪物分布"},
		{"col": Color(0.92, 0.76, 0.34), "shape": "box", "txt": "主城安全区"},
	]
	for item in legend:
		if ly > left_r.end.y - 24.0:
			break
		var icon_p := Vector2(left_r.position.x + 15.0, ly - 4.0)
		var col: Color = item["col"]
		if item["shape"] == "diamond":
			_draw_diamond(canvas, icon_p, 4.5, col, Color(0.08, 0.12, 0.18))
		elif item["shape"] == "box":
			canvas.draw_rect(Rect2(icon_p - Vector2(4.0, 4.0), Vector2(8.0, 8.0)), col, false, 1.3)
		else:
			canvas.draw_circle(icon_p, 4.0, col)
		canvas.draw_string(font, Vector2(left_r.position.x + 26.0, ly), str(item["txt"]), HORIZONTAL_ALIGNMENT_LEFT, left_r.size.x - 32.0, MuTheme.FS_TINY, MuTheme.TEXT_MAIN)
		ly += 22.0
	var nav_hint_y := maxf(ly + 6.0, left_r.end.y - 42.0)
	if nav_hint_y - ly >= 54.0:
		ly += 4.0
		canvas.draw_string(font, Vector2(left_r.position.x + 8.0, ly), "本图珍稀掉落", HORIZONTAL_ALIGNMENT_LEFT, left_r.size.x - 16.0, MuTheme.FS_TINY, MuTheme.TEXT_GOLD)
		ly += 16.0
		for drop_txt in ["★ 祝福/灵魂宝石", "★ 卓越武器防具"]:
			if ly > nav_hint_y - 12.0:
				break
			canvas.draw_string(font, Vector2(left_r.position.x + 8.0, ly), drop_txt, HORIZONTAL_ALIGNMENT_LEFT, left_r.size.x - 16.0, MuTheme.FS_TINY, Color(0.55, 0.96, 0.65))
			ly += 16.0
	canvas.draw_string(font, Vector2(left_r.position.x + 8.0, nav_hint_y), "点击圆形地图\n或右侧坐标自动寻路", HORIZONTAL_ALIGNMENT_LEFT, left_r.size.x - 16.0, MuTheme.FS_TINY, MuTheme.TEXT_SUB)

	# Right sidebar: Clickable POI & Portal Coordinate Directory
	canvas.draw_rect(right_r, Color(0.08, 0.065, 0.052, 0.84), true)
	canvas.draw_rect(right_r, MuTheme.GOLD_DIM, false, 1.0)
	canvas.draw_string(font, Vector2(right_r.position.x + 8.0, right_r.position.y + 20.0), "坐标点速查", HORIZONTAL_ALIGNMENT_LEFT, right_r.size.x - 16.0, MuTheme.FS_SMALL, MuTheme.TEXT_GOLD)
	for entry in rows:
		var row_r: Rect2 = entry["rect"]
		canvas.draw_rect(row_r, Color(0.13, 0.10, 0.075, 0.92), true)
		canvas.draw_rect(row_r, Color(0.55, 0.42, 0.18, 0.65), false, 1.0)
		var t: Vector2i = entry["tile"]
		var line_txt := "%s.%s (%d,%d)" % [entry["badge"], entry["name"], t.x, t.y]
		canvas.draw_string(font, Vector2(row_r.position.x + 5.0, row_r.position.y + 17.0), line_txt, HORIZONTAL_ALIGNMENT_LEFT, row_r.size.x - 10.0, MuTheme.FS_TINY, entry["col"])
		hud._map_poi_hits.append({"rect": row_r, "tile": t, "name": str(entry["name"])})

## Tile → minimap pixel (same UV mapping as markers).
func tile_to_minimap_pos(rect: Rect2, tile: Vector2i) -> Vector2:
	var info = _minimap_circle_info(rect)
	var uv = Vector2(float(tile.x), float(tile.y)) / hud._map_size
	uv = uv.clamp(Vector2.ZERO, Vector2.ONE)
	return info["center"] + (uv - Vector2(0.5, 0.5)) * (float(info["radius"]) * 2.0)

## Pixel → tile. Returns (-1,-1) when outside the circular map disc.
func minimap_pos_to_tile(rect: Rect2, pos: Vector2) -> Vector2i:
	var info = _minimap_circle_info(rect)
	var center: Vector2 = info["center"]
	var radius: float = info["radius"]
	if pos.distance_to(center) > radius:
		return Vector2i(-1, -1)
	var uv = (pos - center) / (radius * 2.0) + Vector2(0.5, 0.5)
	uv = uv.clamp(Vector2.ZERO, Vector2.ONE)
	var raw = uv * hud._map_size
	# Keep boundary clicks intact so navigation can snap them to a reachable cell.
	return Vector2i(clampi(roundi(raw.x), 0, maxi(int(hud._map_size.x), 0)), clampi(roundi(raw.y), 0, maxi(int(hud._map_size.y), 0)))

func _apply_menu_chrome_style(b: Button, active := false) -> void:
	b.add_theme_font_size_override("font_size", MuTheme.FS_SMALL)
	b.add_theme_color_override("font_color", MuTheme.GOLD_HI if active else MuTheme.TEXT_GOLD)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var lit: bool = active or state in ["hover", "pressed", "focus"]
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.21, 0.13, 0.055, 0.88) if lit else Color(0.045, 0.035, 0.028, 0.72)
		box.border_color = MuTheme.GOLD_HI if lit else MuTheme.GOLD_DIM
		box.set_border_width_all(1)
		box.set_corner_radius_all(6)
		# Inset the painted face only; the button still receives the full 44px hit.
		box.expand_margin_top = -6
		box.expand_margin_bottom = -6
		b.add_theme_stylebox_override(state, box)

## G4: PK toggle on the top chrome row. Owns its nodes to keep mu_hud edits tiny.
func ensure_pk_controls() -> void:
	if pk_button != null:
		return
	pk_button = Button.new()
	pk_button.name = "PkModeButton"
	pk_button.focus_mode = Control.FOCUS_NONE
	pk_button.toggle_mode = false
	_apply_menu_chrome_style(pk_button)
	pk_button.z_index = 12
	pk_button.custom_minimum_size = Vector2(68, 44)
	pk_button.pressed.connect(_on_pk_pressed)
	hud.add_child(pk_button)
	pk_count_label = Label.new()
	pk_count_label.name = "PkCountLabel"
	pk_count_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pk_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pk_count_label.add_theme_font_size_override("font_size", MuTheme.FS_TINY)
	pk_count_label.add_theme_constant_override("outline_size", 3)
	pk_count_label.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.03, 0.95))
	pk_count_label.z_index = 12
	hud.add_child(pk_count_label)
	if not GameApp.pk_changed.is_connected(refresh_pk):
		GameApp.pk_changed.connect(refresh_pk)
	refresh_pk()

func _on_pk_pressed() -> void:
	if GameApp.pk_mode:
		GameApp.request_pk_mode(false)
		return
	if hud.has_node("PkConfirm"):
		return
	var dialog = preload("res://scenes/mu_confirm_dialog.tscn").instantiate()
	dialog.name = "PkConfirm"
	dialog.theme = Theme.new()
	MuTheme.apply_widget_theme(dialog.theme)
	hud.add_child(dialog)
	dialog.configure("开启野外 PK？", "PK %d · 杀白名 +1，反击 60 秒\n橙1 红2 紫5：攻防 -5/10/20%%\n红紫野外死亡掉物率 50/80%%\n红紫杀白名扣金币转赏金。" % GameApp.pk_count, "开启 PK", "保持关闭", func() -> void:
		if not GameApp.pk_mode:
			GameApp.request_pk_mode(true)
	)

func refresh_pk() -> void:
	if pk_button == null:
		return
	pk_button.text = "PK ON" if GameApp.pk_mode else "PK OFF"
	pk_button.tooltip_text = "PK 开关 · 当前值 %d" % GameApp.pk_count
	var color := MuTheme.TEXT_GOLD
	if GameApp.pk_level >= 3:
		color = Color("da72ff")
	elif GameApp.pk_level >= 2:
		color = Color(0.95, 0.22, 0.20) # red name
	elif GameApp.pk_level == 1:
		color = Color(1.0, 0.62, 0.18) # warn orange
	elif GameApp.pk_mode:
		color = MuTheme.GOLD_HI
	pk_button.add_theme_color_override("font_color", color)
	pk_button.add_theme_color_override("font_hover_color", color)
	if pk_count_label:
		pk_count_label.visible = pk_button.visible and GameApp.pk_count > 0
		pk_count_label.text = "PK值:%d" % GameApp.pk_count
		pk_count_label.add_theme_color_override("font_color", color)

func layout_pk_controls(anchor: Vector2, btn_size: Vector2) -> void:
	if pk_button == null:
		return
	pk_button.size = btn_size
	pk_button.position = anchor
	if pk_count_label:
		pk_count_label.size = Vector2(btn_size.x, 16)
		pk_count_label.position = Vector2(anchor.x, anchor.y + btn_size.y)

func set_pk_chrome_visible(show_chrome: bool) -> void:
	if pk_button:
		pk_button.visible = show_chrome
	if pk_count_label:
		pk_count_label.visible = show_chrome and GameApp.pk_count > 0

