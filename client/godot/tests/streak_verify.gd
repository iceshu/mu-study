extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "星辰"
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50,55)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var hud = world._hud
	hud._ensure_hud_phase2()
	hud.open_menu()
	await process_frame
	hud._arena_button.pressed.emit()
	var ui = hud.get_node("ArenaUI")
	check(ui.streak_tab.visible and ui.streak_tab.size.y >= 44 and not ui.streak_tab.get_rect().intersects(ui.honor_tab.get_rect()), "arena entry")
	ui.streak_tab.pressed.emit()
	check(ui.streak_open and not ui.refresh.visible and not ui.honor_tab.visible, "streak view")
	var data := {"first":3000,"claimed":true,"current":4,"best":8,
		"milestones":[{"wins":3,"gold":2000},{"wins":5,"gold":5000},{"wins":10,"gold":12000}],
		"board":[{"rank":1,"name":"凛冬之刃","best":21},{"rank":2,"name":"夜行者","best":16},{"rank":3,"name":"逐月","best":13},{"rank":4,"name":"烈焰骑士","best":10},{"rank":5,"name":"星辰","best":8}]}
	app._on_frame(1207, 1, data)
	check(ui.streak.current == 4 and ui.streak.claimed and ui.streak.board.size() == 5, "server state and ranks")
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		for i in 5:
			await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()), "panel fits %s" % dims)
		var dir := OS.get_environment("STREAK_OUT")
		if dir:
			check(root.get_texture().get_image().save_png(dir.path_join("streak-%dx%d.png" % [dims.x,dims.y])) == OK, "capture")
	var empty := data.duplicate(true)
	empty.merge({"current":0,"claimed":false,"board":null}, true)
	app._on_frame(1207, 2, empty)
	await process_frame
	check(not ui.streak.claimed and ui.streak.current == 0 and ui.streak.best == 8, "unclaimed and reset")
	ui.streak_tab.pressed.emit()
	check(ui.refresh.visible and ui.honor_tab.visible and not ui.streak_open, "return to challenges")
	world.queue_free()
	await process_frame
	print("streak_verify: ", "PASS" if not failures else "FAIL")
	quit(1 if failures else 0)
