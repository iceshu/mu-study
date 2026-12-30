extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + label)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var out := OS.get_environment("WORLDRAID_OUT")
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
	var entry: Button = daily.panel.get_node("WorldRaid")
	check(not entry.get_rect().intersects(daily.panel.get_node("Chain").get_rect()), "daily entry spacing")
	entry.pressed.emit()
	var ui = daily.get_node("WorldRaidUI")
	check(not daily.panel.visible and not ui.panel.has_node("Strike"), "offline")
	var s := {"week":"2026-12-28","hp":0,"max_hp":50000,"damage":625,"power":125,"tier":2,"limit":10,"used":5,"msg":"",
		"tiers":[{"damage":100,"gold":1500},{"damage":500,"gold":3000},{"damage":1000,"gold":6000},{"damage":2000,"gold":10000}]}
	app._dispatch_frame(1258,1,s)
	check(ui.panel.get_node("Strike").disabled, "boss defeated")
	s.merge({"hp":31750,"used":10}, true)
	app._dispatch_frame(1258,2,s)
	check(ui.panel.get_node("Strike").disabled, "weekly limit")
	s.used = 5
	app._dispatch_frame(1258,3,s)
	check(not ui.panel.get_node("Strike").disabled, "can strike")
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		for frame in 4: await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()), "fits " + str(dims))
		for c in ui.panel.get_children():
			check(ui.panel.get_global_rect().encloses(c.get_global_rect()) and (not c is Button or c.get_global_rect().size.y >= 44), c.text)
		var img := root.get_texture().get_image()
		check(img.get_size() == dims and img.save_png(out.path_join("worldraid_%dx%d.png" % [dims.x,dims.y])) == OK, "saved " + str(dims))
	ui.panel.get_node("Close").pressed.emit()
	await process_frame
	check(daily.panel.visible, "returns to daily")
	print("worldraid_verify: ", "PASS" if failures==0 else "FAIL")
	quit(0 if failures==0 else 1)
