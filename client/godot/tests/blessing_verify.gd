extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + label)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var out := OS.get_environment("BLESSING_OUT")
	if out.is_empty(): out = OS.get_user_data_dir()
	DirAccess.make_dir_recursive_absolute(out)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_name = "Preview"
	app.my_pos = Vector2i(50,55)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	world._hud._ensure_hud_phase2()
	var daily = world._hud.open_daily()
	await process_frame
	var entry: Button = daily.panel.get_node("Blessing")
	check(not entry.get_rect().intersects(daily.panel.get_node("Totem").get_rect()), "daily entry spacing")
	entry.pressed.emit()
	var ui = daily.get_node("BlessingUI")
	check(not daily.panel.visible and not ui.panel.has_node("Water"), "offline")
	var s := {"day":"2026-12-30","level":4,"bonus":20,"total":30,"resetIn":45296,"limit":3,"used":1,"msg":"",
		"stages":[{"water":1,"exp":5},{"water":6,"exp":10},{"water":15,"exp":15},{"water":30,"exp":20}]}
	app._dispatch_frame(1256,1,s)
	check(ui.panel.get_node("Water").disabled, "full tree")
	check(ui.preview.text.contains("当前生效"), "full preview")
	s.merge({"level":2,"bonus":10,"total":13,"used":3}, true)
	app._dispatch_frame(1256,2,s)
	check(ui.panel.get_node("Water").disabled, "daily limit")
	s.used = 1
	app._dispatch_frame(1256,3,s)
	check(not ui.panel.get_node("Water").disabled, "can water")
	check(ui.preview.text.contains("再浇 2 次") and ui.preview.text.ends_with("115"), "next stage gap and XP")
	ui.panel.get_node("Stage1").pressed.emit()
	check(ui.preview.text.contains("已被高阶替代") and s.bonus == 10, "preview does not replace daily buff")
	ui.panel.get_node("Stage3").pressed.emit()
	ui._process(0.0)
	check(ui.clock.text.contains("12:34:"), "server reset countdown")
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		for frame in 4: await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()), "fits " + str(dims))
		for c in ui.panel.get_children():
			check(ui.panel.get_global_rect().encloses(c.get_global_rect()) and (not c is Button or c.get_global_rect().size.y >= 44), c.text)
		var img := root.get_texture().get_image()
		check(img.get_size() == dims and img.save_png(out.path_join("blessing_%dx%d.png" % [dims.x,dims.y])) == OK, "saved " + str(dims))
	s.total = 14
	ui.refresh(s)
	check(ui.preview.text.contains("本次可激活"), "single water impact")
	ui.reset_at = 1
	await process_frame
	await process_frame
	check(not ui.panel.has_node("Water"), "midnight invalidates old watering action")
	ui.panel.get_node("Close").pressed.emit()
	await process_frame
	check(daily.panel.visible, "returns to daily")
	print("blessing_verify: ", "PASS" if failures==0 else "FAIL")
	quit(0 if failures==0 else 1)
