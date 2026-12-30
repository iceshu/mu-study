extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func capture(ui: Control, tag: String) -> void:
	for dims in [Vector2i(1280, 720), Vector2i(844, 390)]:
		root.size = dims
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var box: Rect2 = ui.panel.get_global_rect()
		check(ui.visible and Rect2(Vector2.ZERO, Vector2(dims)).encloses(box), "%s fits %s" % [tag, dims])
		for item in ui.panel.get_children():
			check(box.encloses(item.get_global_rect()) and (not item is Button or item.size.y >= 44), item.text)
		var out := OS.get_environment("DUEL_OUT")
		if not out.is_empty():
			var path := out.path_join("%s-%dx%d.png" % [tag, dims.x, dims.y])
			var image := root.get_texture().get_image()
			check(image.get_size() == dims and image.save_png(path) == OK, path)

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "破晓剑士"
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50,55)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var ui = app.party_ui.get_parent().get_node("DuelUI")
	app.party_ui.show_player_menu(2, "月影游侠")
	app.party_ui.find_child("DuelEntry", true, false).pressed.emit()
	check(not app.party_ui.visible and not ui.visible, "entry waits for server")
	var data := {"phase":"setup", "target":2, "name":"月影游侠", "wins":17, "losses":5, "gold":0, "wager":1000, "seconds":30, "token":1234567890123456}
	app._on_frame(1235, 0, data.duplicate())
	await capture(ui, "setup")
	data.gold = 1000
	data.phase = "waiting"
	app._on_frame(1235, 0, data.duplicate())
	check(ui.visible and ui.action.text == "撤回邀请", "withdraw")
	data.phase = "incoming"
	app._on_frame(1235, 0, data.duplicate())
	check(ui.action.text.contains("1000") and ui.state.token == data.token, "explicit stake")
	await capture(ui, "invite")
	ui._process(31)
	check(ui.action.disabled, "expired")
	data.phase = "win"
	data.wins = 18
	data.rounds = [[980,810],[740,532],[512,204],[286,0]]
	app._on_frame(1235, 0, data.duplicate())
	ui._process(5)
	check(ui.note.text.contains("+1000") and ui.title.text == "切磋胜利", "record and gain")
	await capture(ui, "win")
	ui.action.pressed.emit()
	check(not ui.visible, "dismiss")
	data.phase = "loss"
	app._on_frame(1235, 0, data.duplicate())
	ui._process(5)
	check(ui.note.text.contains("-1000"), "loss")
	app._on_frame(1235, 0, {"phase":"closed"})
	check(not ui.visible, "server close")
	world.queue_free()
	await process_frame
	print("duel_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures else 0)
