extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + label)
	if not ok: failures += 1

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var out := OS.get_environment("ARENASEASON_OUT")
	if out.is_empty(): out = OS.get_user_data_dir()
	DirAccess.make_dir_recursive_absolute(out)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_pos = Vector2i(50,55)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	var hud = world._hud
	hud._ensure_hud_phase2()
	hud.open_menu()
	await process_frame
	hud._arena_button.pressed.emit()
	var ui = hud.get_node("ArenaUI")
	var state := {"rank":18,"points":1268,"free":0,"fee":5000,"choices":[{"id":91,"name":"暮光之刃","class":1,"level":68,"rank":12,"points":1320,"power":15340}]}
	app._dispatch_frame(1119, 1, state)
	await process_frame
	check(ui.season_tab.size.y >= 44 and not ui.season_tab.get_global_rect().intersects(ui.streak_tab.get_global_rect()), "season entry")
	ui.season_tab.pressed.emit()
	check(ui.board.msg.contains("连接") and not ui.buttons[0].visible and not ui.refresh.visible, "offline")
	var reply := {"season":{"month":"2027-01","gold":[100000,60000,30000],"me":{"rank":0,"points":-8},"top":[]}}
	app._dispatch_frame(1119, 2, reply)
	await process_frame
	check(ui.board.top.is_empty() and ui.board.me.points == -8, "empty podium, negative total")
	reply.season.me = {"rank":4,"points":372}
	reply.season.top = [{"name":"星河猎手","points":516},{"name":"月影","points":480},{"name":"霜刃骑士","points":480}]
	app._dispatch_frame(1119, 3, reply)
	check(ui.board.me.rank == 4 and ui.board.me.points != ui.state.points, "season distinct from lifetime")
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		for frame in 5: await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO, Vector2(dims)).encloses(ui.panel.get_global_rect()), "fits " + str(dims))
		var img := root.get_texture().get_image()
		check(img.get_size() == dims and img.save_png(out.path_join("arenaseason_%dx%d.png" % [dims.x,dims.y])) == OK, "saved " + str(dims))
	ui.season_tab.pressed.emit()
	app._dispatch_frame(1119, 4, reply)
	await process_frame
	check(not ui.season_tab.get_global_rect().intersects(ui.streak_tab.get_global_rect()), "return restores tab width")
	check(not ui.season_open and ui.buttons[0].visible and ui.targets[0] == 91 and app.arena_state.fee == 5000, "back and late reply preserve offer")
	print("arenaseason_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
