extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + label)
	if not ok: failures += 1

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var out := OS.get_environment("DUNGEONSPEED_OUT")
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
	var ui = app.dungeon_ui
	var lobby := {"phase":"lobby","free":2,"waves":3,"seconds":300}
	app.set_dungeon_state(lobby)
	check(ui.speed.is_visible_in_tree() and ui.speed.size.y >= 44, "lobby entry")
	ui.speed.pressed.emit()
	check(ui.board.msg.contains("连接") and not ui.primary.visible, "offline")
	var board := {"week":"2026-12-28", "gold":[60000,40000,20000],"me":{"rank":0,"ms":0}, "top":[]}
	app._dispatch_frame(1272,1,board)
	await process_frame
	check(ui.board.top.is_empty(), "empty podium")
	board = board.duplicate(true)
	board.me = {"rank":4,"ms":127502}
	board.top = [{"name":"星河猎手","ms":51203},{"name":"月影","ms":51203},{"name":"霜刃骑士","ms":80100}]
	app._dispatch_frame(1272,2,board)
	check(ui._speed_time(ui.board.me.ms) == "02:07.502", "personal best outside podium")
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		for frame in 5: await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()), "fits " + str(dims))
		check(not ui.speed.get_global_rect().intersects(ui.close.get_global_rect()), "touch targets separated")
		var img := root.get_texture().get_image()
		check(img.get_size() == dims and img.save_png(out.path_join("dungeonspeed_%dx%d.png" % [dims.x,dims.y])) == OK, "saved " + str(dims))
	ui.close.pressed.emit()
	app._dispatch_frame(1272,3,{"msg":"late"})
	check(not ui.speed_open and ui.primary.visible and not ui.board.has("msg"), "back and ignore late reply")
	ui.speed.pressed.emit()
	app.set_dungeon_state({"phase":"check","check":1,"waves":3,"free":1})
	check(not ui.speed_open and not ui.speed.visible and ui.primary.visible, "ready check preempts board")
	print("dungeonspeed_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
