extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	print("PASS: " if ok else "FAIL: ", label)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var out := OS.get_environment("AFK_OUT")
	if out.is_empty():
		out = OS.get_user_data_dir().path_join("afk")
	DirAccess.make_dir_recursive_absolute(out)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "devias"
	app.my_pos = Vector2i(37, 12)
	app.my_entity_id = 1
	app.level = 32
	app.latest_attrs = {"power": 3450}
	app.my_class = 1
	app.hp = 1800
	app.max_hp = 2100
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	var hud = world._hud
	hud._ensure_hud_phase2()
	var auto = world._adventure
	var easy = auto.recommended_spot(32, 1500)
	check(easy.tile != auto.recommended_spot(32, 3450).tile and easy.tile == auto.recommended_spot(15, 3450).tile, "level and power both constrain recommendations")
	var plain = load("res://scripts/game/loot_marker.gd").new(1, 1, 0, false, false)
	var rare = load("res://scripts/game/loot_marker.gd").new(1, 1, 0, true, false)
	var original = [app.auto_hp_pct, app.auto_mp_pct, app.afk_loot]
	app.afk_report.emit({"action":"start"})
	app.afk_report.emit({"action":"stop"})
	check(not hud.has_node("AFKReport"), "no popup on start or duplicate stop")
	var rows := [{"end":1794643284,"seconds":3863,"xp":123480,"gold":32670,"kills":186,"drops":24,"deaths":1},
		{"end":1794622832,"seconds":521,"xp":10420,"gold":6120,"kills":32,"drops":5,"deaths":0}]
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		await process_frame
		hud._layout_touch_ui()
		var ui = hud.open_settings()
		ui.show_tab(3)
		ui.controls.potions.get_child(2).pressed.emit()
		ui.controls.afk_loot.get_child(1).pressed.emit()
		check(is_equal_approx(app.auto_hp_pct, 0.75) and is_equal_approx(app.auto_mp_pct, 0.60), "survival preset")
		for i in 4: await process_frame
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(out.path_join("rules_%dx%d.png" % [dims.x,dims.y])) == OK, "rules capture")
		ui.route.pressed.emit()
		check(auto.navigation_goal.get("hunt", false), "route to recommended pack")
		auto.navigation_goal.tile = world._me.tile
		auto._advance_navigation()
		check(auto.enabled and not world._aoi._allows_drop(plain) and world._aoi._allows_drop(rare), "arrival starts filtered AFK")
		auto.set_enabled(false)
		check(world._aoi._allows_drop(plain), "manual play unaffected")
		await process_frame
		app.afk_report.emit({"action":"stop", "history":rows})
		await process_frame
		await RenderingServer.frame_post_draw
		var report = hud.get_node("AFKReport")
		check(report.size == Vector2(dims) and hud._safe_rect().encloses(report.panel), "panel fits %s" % dims)
		var image := root.get_texture().get_image()
		check(image.get_size() == dims and image.save_png(out.path_join("afk_%dx%d.png" % [dims.x,dims.y])) == OK, "capture %s" % dims)
		report.older.pressed.emit()
		check(report.index == 1 and report.older.disabled and not report.newer.disabled, "history paging")
		report.resume.pressed.emit()
		check(auto.enabled, "one tap resume")
		auto.set_enabled(false)
		await process_frame
		check(not hud.has_node("AFKReport"), "dismiss")
	plain.free()
	rare.free()
	app.set_auto_hp_pct(original[0])
	app.set_auto_mp_pct(original[1])
	app.set_afk_loot(original[2])
	app.afk_report.emit({"action":"history"})
	check(hud.get_node("AFKReport").entries.is_empty(), "empty history")
	world.queue_free()
	await process_frame
	print("afk_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
