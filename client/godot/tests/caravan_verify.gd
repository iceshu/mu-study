extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + label)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var out := OS.get_environment("CARAVAN_OUT")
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
	var entry: Button = daily.panel.get_node("Caravan")
	check(not entry.get_rect().intersects(daily.panel.get_node("Dice").get_rect()), "daily entry spacing")
	entry.pressed.emit()
	var ui = daily.get_node("CaravanUI")
	check(not daily.panel.visible and not ui.panel.has_node("Buy0"), "offline market")
	var s := {"market":"勇者大陆","map":"lorencia","day":"2026-12-30","used":3,"capacity":6,"gold":23600,"msg":"","rows":[
		{"id":"wine","name":"橡木酒","buy":300,"sell":270,"held":2,"dest":"冰风谷","best":729},
		{"id":"silk","name":"月光绸","buy":760,"sell":684,"held":1,"dest":"冰风谷","best":495},
		{"id":"crystal","name":"霜水晶","buy":630,"sell":567,"held":0,"dest":"仙踪林","best":810}]}
	app._dispatch_frame(1248,1,s)
	check(not ui.panel.get_node("Buy0").disabled and not ui.panel.get_node("Sell1").disabled and ui.panel.get_node("Sell2").disabled, "trade controls")
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		for frame in 4: await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()), "fits " + str(dims))
		for c in ui.panel.get_children():
			check(ui.panel.get_global_rect().encloses(c.get_global_rect()) and (not c is Button or c.get_global_rect().size.y >= 44), c.text)
		var img := root.get_texture().get_image()
		check(img.get_size() == dims and img.save_png(out.path_join("caravan_%dx%d.png" % [dims.x,dims.y])) == OK, "saved " + str(dims))
	s.used = 6
	app._dispatch_frame(1248,2,s)
	check(ui.panel.get_node("Buy0").disabled and not ui.panel.get_node("Sell0").disabled, "full cargo still sells")
	s.used = 3
	s.gold = 299
	app._dispatch_frame(1248,3,s)
	check(ui.panel.get_node("Buy0").disabled, "insufficient gold")
	ui.panel.get_node("Refresh").pressed.emit()
	check(not ui.panel.has_node("Buy0"), "offline refresh clears quotes")
	ui.panel.get_node("Close").pressed.emit()
	await process_frame
	check(daily.panel.visible, "returns to daily")
	print("caravan_verify: ", "PASS" if failures==0 else "FAIL")
	quit(0 if failures==0 else 1)
