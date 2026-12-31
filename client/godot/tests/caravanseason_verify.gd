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
	daily.panel.get_node("Caravan").pressed.emit()
	var ui = daily.get_node("CaravanUI")
	ui.panel.get_node("Season").pressed.emit()
	check(ui.panel.has_node("Back") and not ui.panel.has_node("Buy0"), "season mode")
	var s := {"day":"2026-12-30", "msg":"", "season":{"month":"2026-12", "gold":[100000,60000,30000], "top":[{"rank":1,"name":"风谷行商","profit":138620},{"rank":2,"name":"月光旅人","profit":96380},{"rank":3,"name":"霜林守望","profit":81350}], "me":{"rank":4,"profit":75420}}}
	app._dispatch_frame(1248,1,s)
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		for frame in 4: await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()), "fits " + str(dims))
		var text := ""
		for c in ui.panel.get_children():
			text += c.text
			check(ui.panel.get_global_rect().encloses(c.get_global_rect()) and (not c is Button or c.get_global_rect().size.y >= 44), c.text)
		check("75420" in text and "第 4 名" in text and "138620" in text and "30000" in text, "personal, podium, awards")
		var img := root.get_texture().get_image()
		check(img.get_size() == dims and img.save_png(out.path_join("caravanseason_%dx%d.png" % [dims.x,dims.y])) == OK, "saved " + str(dims))
	s.season.me = {"rank":0,"profit":-123}
	s.season.top = []
	app._dispatch_frame(1248,2,s)
	check(ui.panel.get_children().any(func(c): return "未上榜" in c.text and "-123" in c.text), "loss")
	ui.panel.get_node("Refresh").pressed.emit()
	check(ui.panel.get_children().any(func(c): return "连接服务器" in c.text), "offline refresh")
	ui.panel.get_node("Back").pressed.emit()
	check(ui.panel.has_node("Season"), "back to market")
	print("caravanseason_verify: ", "PASS" if failures==0 else "FAIL")
	quit(0 if failures==0 else 1)
