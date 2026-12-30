extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + label)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var out := OS.get_environment("RUNEWORD_OUT")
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
	var entry: Button = daily.panel.get_node("Runeword")
	check(not entry.get_rect().intersects(daily.panel.get_node("Artifact").get_rect()), "daily entry spacing")
	entry.pressed.emit()
	var ui = daily.get_node("RunewordUI")
	check(not daily.panel.visible and not ui.panel.has_node("Socket0"), "offline")
	var s := {"gear":[],"cost":12,"balance":6,"runes":"炎岩风","msg":"","recipes":[
		{"name":"烈阳","sequence":"炎风炎","attack":15,"defense":0},
		{"name":"磐城","sequence":"岩炎岩","attack":0,"defense":12},
		{"name":"星岚","sequence":"风岩炎","attack":8,"defense":6}]}
	app._dispatch_frame(1252,1,s)
	check(not ui.panel.has_node("Remove"), "empty gear")
	s.gear = [{"slot":"weapon","level":9,"name":"破坏之剑","sequence":"风岩","token":"a","active":""},{"slot":"armor","level":7,"name":"龙王铠甲","sequence":"","token":"b","active":""}]
	app._dispatch_frame(1252,2,s)
	check(ui.panel.get_node("Socket0").disabled and not ui.panel.get_node("Remove").disabled, "insufficient essence")
	ui.panel.get_node("Next").pressed.emit()
	check(ui.slot == "armor" and ui.panel.get_node("Remove").disabled, "switch gear")
	ui.panel.get_node("Prev").pressed.emit()
	s.balance = 126
	app._dispatch_frame(1252,3,s)
	check(not ui.panel.get_node("Socket0").disabled, "can socket")
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		if dims.x == 844:
			s.gear[0].merge({"sequence":"风岩炎","active":"星岚","token":"c"},true)
			s.balance -= 12
			app._dispatch_frame(1252,4,s)
			check(ui.panel.get_node("Socket0").disabled and ui.sequence == "风岩炎", "full word")
		for frame in 4: await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()), "fits " + str(dims))
		for c in ui.panel.get_children():
			check(ui.panel.get_global_rect().encloses(c.get_global_rect()) and (not c is Button or c.get_global_rect().size.y >= 44), c.text)
		var img := root.get_texture().get_image()
		check(img.get_size() == dims and img.save_png(out.path_join("runeword_%dx%d.png" % [dims.x,dims.y])) == OK, "saved " + str(dims))
	ui.panel.get_node("Close").pressed.emit()
	await process_frame
	check(daily.panel.visible, "returns to daily")
	print("runeword_verify: ", "PASS" if failures==0 else "FAIL")
	quit(0 if failures==0 else 1)
