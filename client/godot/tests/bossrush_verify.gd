extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + label)
	if not ok: failures += 1

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var out := OS.get_environment("BOSSRUSH_OUT")
	if out.is_empty(): out = OS.get_user_data_dir()
	DirAccess.make_dir_recursive_absolute(out)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_pos = Vector2i(50,55)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	var ui = world._hud.open_bosses()
	ui.rush.pressed.emit()
	check(ui.hint.text.contains("连接"), "offline")
	var board := {"week":"2026-12-28", "boss":"骷髅王", "tplId":23, "gold":[50000,30000,15000],
		"me":{"rank":0,"ms":0}, "top":[]}
	app._dispatch_frame(1270,1,board)
	check(ui.list.get_child_count() == 4 and ui.list.get_child(0).get_child(-1).text.contains("尚无成绩"), "empty ladder")
	board.me = {"rank":4,"ms":27502}
	board.top = [{"name":"星河猎手","ms":11203},{"name":"月影","ms":15870},{"name":"霜刃骑士","ms":20100}]
	app._dispatch_frame(1270,2,board)
	check(ui.list.get_child(0).get_child(-1).text.contains("27.502"), "personal best outside podium")
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		for frame in 5: await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()), "panel fits " + str(dims))
		check(ui.list.get_parent().get_global_rect().encloses(ui.list.get_global_rect()), "podium fits without scrolling")
		check(ui.rush.size.y >= 44 and ui.reload_board.size.y >= 44, "touch targets")
		var img := root.get_texture().get_image()
		check(img.get_size() == dims and img.save_png(out.path_join("bossrush_%dx%d.png" % [dims.x,dims.y])) == OK, "saved " + str(dims))
	ui.rush.pressed.emit()
	app._dispatch_frame(1270,3,board)
	check(not ui.reload_board.visible and ui.list.get_child_count() == maxi(1, app.boss_schedule.size()), "late response ignored on schedule")
	print("bossrush_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
