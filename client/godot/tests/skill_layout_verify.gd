extends SceneTree

# X13 skill-pad scale + horizontal offset.
# xvfb-run -a ~/workspace/tools/godot/godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/skill_layout_verify.gd
#
# 1) three scale tiers keep the pad inside the safe area and clear of G7's left 45% stick zone
# 2) three offset tiers move the pad and still clamp inside the safe/stick bounds
# 3) settings.cfg [control] survives reload
# Dual-res screenshots under ~/workspace/verification/ux-gap/x13/
const OUT := "/home/hatch/workspace/verification/ux-gap/x13"
const SIZES := [Vector2i(1280, 720), Vector2i(844, 390)]

var failures := 0

func check(ok: bool, text: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", text])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func _cfg(section: String, key: String) -> Variant:
	var config := ConfigFile.new()
	if config.load("user://settings.cfg") != OK:
		return null
	return config.get_value(section, key, null)

func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(path) == OK, "screenshot " + path)

func _stick_zone(safe: Rect2) -> Rect2:
	var zone_w := safe.size.x * 0.45
	var zone_h := safe.size.y * 0.6
	return Rect2(Vector2(safe.position.x, safe.end.y - zone_h), Vector2(zone_w, zone_h))

func _assert_pad_safe(hud, tag: String) -> void:
	var safe: Rect2 = hud._safe_rect()
	var cluster: Rect2 = hud._skill_cluster_rect(hud._vp())
	var stick := _stick_zone(safe)
	check(cluster.position.x >= safe.position.x - 0.5 and cluster.position.y >= safe.position.y - 0.5, "%s cluster origin inside safe" % tag)
	check(cluster.end.x <= safe.end.x + 0.5 and cluster.end.y <= safe.end.y + 0.5, "%s cluster end inside safe (got %s vs %s)" % [tag, cluster, safe])
	check(not cluster.intersects(stick), "%s cluster clears G7 left-45%% stick zone (cluster=%s stick=%s)" % [tag, cluster, stick])

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var app := root.get_node("GameApp")
	var path: String = app.SETTINGS_PATH
	var existed := FileAccess.file_exists(path)
	var backup := FileAccess.get_file_as_bytes(path) if existed else PackedByteArray()
	DirAccess.remove_absolute(path)
	app.load_pickup_settings()
	app.set_skill_pad_scale(1.0)
	app.set_skill_pad_offset(0)

	app.offline = true
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_pos = Vector2i(50, 55)
	app.hp = 100
	app.max_hp = 100
	app.mp = 100
	app.max_mp = 100
	app.my_class = 1

	var world = load("res://scenes/map.tscn").instantiate()
	world.name = "MapWorld"
	root.add_child(world)
	await process_frame
	await process_frame
	var hud = world._hud
	check(hud != null, "MuHud mounted")

	# Settings page exposes scale/offset and writes [control].
	var ui = hud.open_settings()
	await process_frame
	check(ui.controls.has("skill_pad_scale") and ui.controls.has("skill_pad_offset"), "操作 has skill pad controls")
	ui.press_choice("skill_pad_scale", 0)
	check(is_equal_approx(app.skill_pad_scale, 0.9), "scale 90%% applied")
	check(is_equal_approx(float(_cfg("control", "skill_pad_scale")), 0.9), "scale 90%% saved")
	ui.press_choice("skill_pad_offset", 0)
	check(app.skill_pad_offset == -1, "offset left applied")
	check(int(_cfg("control", "skill_pad_offset")) == -1, "offset left saved")
	ui.close()
	await process_frame

	# Default geometry at 100% / center matches pre-X13 attack center formula.
	app.set_skill_pad_scale(1.0)
	app.set_skill_pad_offset(0)
	await process_frame
	hud._layout_touch_ui()
	var safe0: Rect2 = hud._safe_rect()
	var atk0: Vector2 = hud._attack_center()
	check(atk0.is_equal_approx(Vector2(safe0.end.x - 62.0, safe0.end.y - 62.0)), "default attack center unchanged")

	# Three scale tiers × dual resolution.
	var scale_tags := ["s90", "s100", "s115"]
	for si in range(app.SKILL_PAD_SCALE_CHOICES.size()):
		app.set_skill_pad_scale(float(app.SKILL_PAD_SCALE_CHOICES[si]))
		app.set_skill_pad_offset(0)
		for sz in SIZES:
			root.get_window().size = sz
			root.size = sz
			await process_frame
			await process_frame
			hud._safe_area_override = Rect2i(DisplayServer.window_get_position(), Vector2i(root.size))
			hud._layout_touch_ui()
			if hud._static_skills:
				hud._static_skills.queue_redraw()
			await process_frame
			var tag := "%s_%dx%d" % [scale_tags[si], sz.x, sz.y]
			_assert_pad_safe(hud, tag)
			await _shot("%s/scale_%s.png" % [OUT, tag])

	# Three offset tiers at 100% × dual resolution.
	var offset_tags := ["left", "center", "right"]
	var centers := {}
	for oi in range(app.SKILL_PAD_OFFSET_CHOICES.size()):
		app.set_skill_pad_scale(1.0)
		app.set_skill_pad_offset(int(app.SKILL_PAD_OFFSET_CHOICES[oi]))
		for sz in SIZES:
			root.get_window().size = sz
			root.size = sz
			await process_frame
			await process_frame
			hud._safe_area_override = Rect2i(DisplayServer.window_get_position(), Vector2i(root.size))
			hud._layout_touch_ui()
			if hud._static_skills:
				hud._static_skills.queue_redraw()
			await process_frame
			var tag2 := "%s_%dx%d" % [offset_tags[oi], sz.x, sz.y]
			_assert_pad_safe(hud, tag2)
			centers[tag2] = hud._attack_center()
			await _shot("%s/offset_%s.png" % [OUT, tag2])

	# Offsets actually move the pad (when not clamped to the same point).
	for sz in SIZES:
		var key_l := "left_%dx%d" % [sz.x, sz.y]
		var key_c := "center_%dx%d" % [sz.x, sz.y]
		var key_r := "right_%dx%d" % [sz.x, sz.y]
		var cl: Vector2 = centers[key_l]
		var cc: Vector2 = centers[key_c]
		var cr: Vector2 = centers[key_r]
		check(cl.x <= cc.x + 0.5, "left offset ≤ center on %dx%d (%.1f vs %.1f)" % [sz.x, sz.y, cl.x, cc.x])
		check(cr.x >= cc.x - 0.5, "right offset ≥ center on %dx%d (%.1f vs %.1f)" % [sz.x, sz.y, cr.x, cc.x])
		check(cl.x < cr.x or is_equal_approx(cl.x, cr.x), "left/right ordered on %dx%d" % [sz.x, sz.y])
		# At least one side should differ from center on the larger viewport.
		if sz.x >= 1280:
			check(not cl.is_equal_approx(cc) or not cr.is_equal_approx(cc), "offset moves pad on %dx%d" % [sz.x, sz.y])

	# Persist across reload.
	app.set_skill_pad_scale(1.15)
	app.set_skill_pad_offset(-1)
	check(is_equal_approx(float(_cfg("control", "skill_pad_scale")), 1.15), "persist write scale")
	check(int(_cfg("control", "skill_pad_offset")) == -1, "persist write offset")
	var fresh = load("res://autoload/game_app.gd").new()
	fresh.load_pickup_settings()
	check(is_equal_approx(fresh.skill_pad_scale, 1.15), "restart: scale 115%%")
	check(fresh.skill_pad_offset == -1, "restart: offset left")
	fresh.free()

	# Restore settings.cfg.
	if existed:
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f:
			f.store_buffer(backup)
			f.close()
	else:
		DirAccess.remove_absolute(path)

	print("skill_layout_verify failures=%d" % failures)
	quit(1 if failures > 0 else 0)
