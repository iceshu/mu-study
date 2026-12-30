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
	var me := {"guildId":9,"rank":2,"name":"苍穹","points":18750}
	var data := {"guildId":9,"name":"苍穹","leaderId":8,"level":4,"members":[{"accountId":7,"name":"长风"},{"accountId":8,"name":"微澜"}],
		"season":{"month":"2027-01","leader":[100000,60000,30000],"member":[50000,30000,15000],"me":me,
		"top":[{"guildId":3,"rank":1,"name":"永夜王庭","points":21600},me,{"guildId":4,"rank":3,"name":"霜火同盟","points":12400}]}}
	app._social_handler.handle_guild_sync(1095,0,JSON.parse_string(JSON.stringify(data)))
	ui.tabs.get_node("season").pressed.emit()
	var board = ui.season
	check(board.visible and board.get_child(0).text.contains("第 2 名"),"1095 season")
	var path := OS.get_environment("GUILD_SHOTS")
	for res in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = res
		for i in 8:
			await process_frame
		check(ui.panel.get_global_rect().encloses(ui.tabs.get_global_rect()),"tabs fit")
		check(ui.panel.get_global_rect().encloses(board.get_global_rect()),"board fits")
		for item in board.get_children():
			check(board.get_global_rect().encloses(item.get_global_rect()),"row fits")
		if not path.is_empty():
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			check(image.get_size() == res and image.save_png(path.path_join("guildseason_%dx%d.png" % [res.x,res.y])) == OK,"screenshot")
	data.season.top = []
	data.season.me = {"rank":0,"points":0}
	ui._on_guild_sync(data)
	check(board.get_child(0).text.contains("未上榜"),"reset on rollover")
	ui._on_guild_sync({"guildId":0})
	check(not board.visible and not ui.tabs.get_node("season").visible,"clear on leave")
	print("guildseason_verify: ","PASS" if failures == 0 else "FAIL")
	quit(int(failures > 0))
