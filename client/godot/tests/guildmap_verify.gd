extends SceneTree

var failures := 0

func check(ok: bool, msg: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",msg)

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
	var data := {"guildId":9,"name":"苍穹","level":4,"members":[{"accountId":7,"name":"长风","captures":1},{"accountId":8,"name":"微澜"}],
		"guildMap":{"day":"2026-01-07","week":"2026-01-05","daily":2,"exp":2,"gold":5,"nodes":[
		{"name":"星沙渡","exp":2,"gold":0,"taken":true,"open":false},
		{"name":"赤铜矿","exp":0,"gold":5,"taken":true,"open":false},
		{"name":"霜林哨","exp":3,"gold":0,"taken":false,"open":true},
		{"name":"烬火堡","exp":0,"gold":5,"taken":false,"open":false},
		{"name":"天穹塔","exp":5,"gold":5,"taken":false,"open":false}]}}
	app._social_handler.handle_guild_sync(1095,0,JSON.parse_string(JSON.stringify(data)))
	ui.tabs.get_node("map").pressed.emit()
	var board = ui.expedition
	var path := OS.get_environment("GUILD_SHOTS")
	for res in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = res
		for i in 8:
			await process_frame
		check(ui.panel.get_global_rect().encloses(ui.tabs.get_global_rect()),"tabs fit")
		check(board.visible and ui.body.get_global_rect().encloses(board.get_global_rect()),"board fits")
		for b in board.cards:
			check(board.get_global_rect().encloses(b.get_global_rect()),"node fits")
			for other in board.cards + [board.heading,board.footer]:
				check(b == other or not b.get_rect().intersects(other.get_rect()),"no overlap")
		if not path.is_empty():
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			check(image.get_size() == res and image.save_png(path.path_join("guildmap_%dx%d.png" % [res.x,res.y])) == OK,"screenshot")
	var requests := []
	board.request.connect(func(day,node,ordinal): requests.append([day,node,ordinal]))
	for b in board.cards:
		b.pressed.emit()
	check(requests == [["2026-01-07",3,2]],"only reachable node, server date and ordinal")
	data.members[0].captures = 2
	ui._on_guild_sync(data)
	check(board.cards[2].disabled,"quota")
	ui._on_guild_sync({"guildId":0})
	check(not board.cards[0].visible,"clear on leave")
	print("guildmap_verify: ","PASS" if failures == 0 else "FAIL")
	quit(int(failures > 0))
