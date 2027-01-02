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
	app.max_mp = 800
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
	var original = [app.auto_hp_pct, app.auto_mp_pct, app.afk_loot, app.auto_pickup_enabled]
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
		ui.controls.auto_group.get_child(1).pressed.emit()
		ui.controls.potions.get_child(2).pressed.emit()
		check(ui.potion_note.text.contains("1575") and ui.potion_note.text.contains("480"), "absolute HP and MP triggers")
		app.inventory.bag = {0: {"tplId":101,"count":6}, 1: {"tplId":101,"count":3}, 2: {"tplId":102,"count":4}}
		app.inventory.changed.emit()
		check(ui.potion_note.text.contains("红药剩 9") and ui.potion_note.text.contains("蓝药剩 4"), "live stock sums bag stacks")
		app.inventory.bag.clear()
		app.inventory.changed.emit()
		check(ui.potion_hint.text.contains("低血将停挂") and ui.potion_hint.text.contains("蓝药已空"), "empty stock explains stop condition")
		ui.controls.auto_hp_pct.value = 65
		check(ui.potion_note.text.contains("自定义") and ui.potion_note.text.contains("1365"), "custom threshold preview")
		ui.controls.potions.get_child(2).pressed.emit()
		ui.controls.pickup_master.button_pressed = true
		ui.controls.afk_loot.get_child(1).pressed.emit()
		ui.controls.auto_pickup.button_pressed = false
		check(not ui.controls.pickup_master.button_pressed and ui.controls.afk_loot.get_child(1).disabled, "global pickup overrides filter")
		ui.controls.pickup_master.button_pressed = true
		check(ui.controls.auto_pickup.button_pressed and not ui.controls.afk_loot.get_child(1).disabled and app.afk_loot == 1, "pickup restored without losing filter")
		check(is_equal_approx(app.auto_hp_pct, 0.75) and is_equal_approx(app.auto_mp_pct, 0.60), "survival preset")
		for index in [1, 2, 0]:
			ui.controls.auto_group.get_child(index).pressed.emit()
			if index == 1:
				app.inventory.bag = {0: {"tplId":102,"count":4}}
				app.inventory.changed.emit()
			for i in 4: await process_frame
			await RenderingServer.frame_post_draw
			var section = ["rules", "potions", "loot"][index]
			check(ui.auto_groups[index].is_visible_in_tree() and ui.panel.get_global_rect().encloses(ui.auto_groups[index].get_global_rect()), "%s fits %s" % [section, dims])
			check(root.get_texture().get_image().save_png(out.path_join("%s_%dx%d.png" % [section,dims.x,dims.y])) == OK, "rules capture")
		ui.route.pressed.emit()
		check(auto.navigation_goal.get("hunt", false), "route to recommended pack")
		auto.navigation_goal.tile = world._me.tile
		auto._advance_navigation()
		check(auto.enabled and not world._aoi._allows_drop(plain) and world._aoi._allows_drop(rare), "arrival starts filtered AFK")
		await process_frame
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(out.path_join("active_%dx%d.png" % [dims.x,dims.y])) == OK, "active stop hint capture")
		app.set_afk_loot(2)
		check(not world._aoi._allows_drop(rare), "no pickup excludes rare gear too")
		app.set_afk_loot(0)
		check(world._aoi._allows_drop(plain), "all includes plain gear")
		app.set_afk_loot(1)
		auto.set_enabled(false)
		check(world._aoi._allows_drop(plain), "manual play unaffected")
		await process_frame
		app.afk_report.emit({"action":"stop", "history":rows})
		await process_frame
		await RenderingServer.frame_post_draw
		var report = hud.get_node("AFKReport")
		check(report.size == Vector2(dims) and hud._safe_rect().encloses(report.panel), "panel fits %s" % dims)
		check(report._rate(186, 3863) == "2.9" and report._rate(1, 30) == "2.0", "fractional and short-session rates")
		check(report._rate(1, 0) == "—" and report._rate(1, 3600) == "<0.1", "undefined and rare rates")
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
	app.set_auto_pickup(original[3])
	app.afk_report.emit({"action":"history"})
	check(hud.get_node("AFKReport").entries.is_empty(), "empty history")
	world.queue_free()
	await process_frame
	print("afk_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
