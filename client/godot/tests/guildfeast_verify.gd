extends SceneTree

var failures := 0

func check(ok: bool, msg: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", msg)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_account_id = 7
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var ui = load("res://scripts/ui/guild_ui.gd").new()
	root.add_child(ui)
	await process_frame
	var data := {"guildId":9,"name":"苍穹","leaderId":8,"level":4,"members":[{"accountId":7,"name":"长风"},{"accountId":8,"name":"微澜"}],
		"feast":{"day":"2026-01-07","open":false,"exp":10,"gold":5000}}
	app._social_handler.handle_guild_sync(1095,0,JSON.parse_string(JSON.stringify(data)))
	ui.tabs.get_node("feast").pressed.emit()
	var board = ui.feast
	var requests := []
	board.request.connect(func(day,action): requests.append([day,action]))
	check(board.button.disabled,"members cannot open")
	data.leaderId = 7
	ui._on_guild_sync(data)
	board.button.pressed.emit()
	data.leaderId = 8
	data.feast.open = true
	ui._on_guild_sync(data)
	var path := OS.get_environment("GUILD_SHOTS")
	for res in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = res
		for i in 8:
			await process_frame
		check(ui.panel.get_global_rect().encloses(ui.tabs.get_global_rect()),"tabs fit")
		check(board.visible and ui.body.get_global_rect().encloses(board.get_global_rect()),"board fits")
		var bottom := 0.0
		for item in [board.heading,board.reward,board.note,board.button]:
			check(board.get_global_rect().encloses(item.get_global_rect()) and item.position.y >= bottom,"no clipping or overlap")
			bottom = item.get_rect().end.y
		if not path.is_empty():
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			check(image.get_size() == res and image.save_png(path.path_join("guildfeast_%dx%d.png" % [res.x,res.y])) == OK,"screenshot")
	board.button.pressed.emit()
	data.members[0].feasted = true
	ui._on_guild_sync(data)
	board.button.pressed.emit()
	check(board.button.disabled and requests == [["2026-01-07","open"],["2026-01-07","join"]],"daily actions")
	ui._on_guild_sync({"guildId":0})
	check(not board.visible and ui.tabs.get_node("create").visible,"clear on leave")
	print("guildfeast_verify: ","PASS" if failures == 0 else "FAIL")
	quit(int(failures > 0))
