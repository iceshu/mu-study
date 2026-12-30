extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + label)
	if not ok: failures += 1

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var out := OS.get_environment("TOWERSEASON_OUT")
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
	hud._tower_button.pressed.emit()
	var ui = hud.get_node("TowerUI")
	var state := {"best":93,"floor":0,"remaining":0,"free":1,"sweepPercent":50}
	app._dispatch_frame(1115, 1, state)
	await process_frame
	check(ui.season.size.y >= 44 and not ui.season.get_global_rect().intersects(ui.panel.get_node("TrialEntry").get_global_rect()), "season entry")
	ui.season.pressed.emit()
	check(ui.board.msg.contains("连接") and not ui.primary.visible, "offline")
	state.season = {"month":"2027-01","gold":[100000,60000,30000],"me":{"rank":0,"floor":0},"top":[]}
	app._dispatch_frame(1115, 2, state)
	await process_frame
	check(ui.board.top.is_empty(), "empty season")
	state.season.me = {"rank":4,"floor":72}
	state.season.top = [{"name":"星河猎手","floor":100},{"name":"月影","floor":98},{"name":"霜刃骑士","floor":98}]
	app._dispatch_frame(1115, 3, state)
	check(ui.board.me.rank == 4 and ui.board.me.floor != ui.state.best, "season distinct from lifetime")
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		for frame in 5: await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO, Vector2(dims)).encloses(ui.panel.get_global_rect()), "fits " + str(dims))
		var img := root.get_texture().get_image()
		check(img.get_size() == dims and img.save_png(out.path_join("towerseason_%dx%d.png" % [dims.x,dims.y])) == OK, "saved " + str(dims))
	ui.season.pressed.emit()
	app._dispatch_frame(1115, 4, state)
	check(not ui.season_open and ui.primary.visible and ui.secondary.visible, "back and ignore late reply")
	print("towerseason_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
