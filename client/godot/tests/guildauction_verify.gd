extends SceneTree

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)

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
	var lot := {"lot":33,"tpl":204,"name":"生命宝石","count":3,"price":160,"next":180,"step":20,"bidder":8,"left":21810}
	var payload := {"guildId":9,"name":"苍穹","level":3,"leaderId":7,"members":[
		{"accountId":7,"name":"长风","balance":460},
		{"accountId":8,"name":"云舟","balance":140},
		{"accountId":9,"name":"微澜","balance":80}], "lots":[lot]}
	var path := OS.get_environment("GUILD_SHOTS")
	var requests := []
	var auction = ui.auction
	auction.request.connect(func(id, price): requests.append([id, price]))
	app._social_handler.handle_guild_sync(1095, 0, JSON.parse_string(JSON.stringify(payload)))
	ui.tabs.get_node("auction").pressed.emit()
	for res in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = res
		for i in 8:
			await process_frame
		print(res, " body ",ui.body.get_global_rect()," auction ",auction.get_global_rect()," bid ",auction.bids[0].get_global_rect())
		check(ui.panel.get_global_rect().encloses(ui.tabs.get_global_rect()), "tabs fit")
		check(ui.body.get_global_rect().encloses(auction.get_global_rect()), "auction fits")
		check(auction.visible and not auction.bids[0].disabled, "can bid")
		check(auction.cards.get_parent().get_global_rect().encloses(auction.cards.get_global_rect()), "lot fits")
		if not path.is_empty():
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			check(image.get_size() == res and image.save_png(path.path_join("auction_%dx%d.png" % [res.x,res.y])) == OK, "screenshot")
	auction.bids[0].pressed.emit()
	check(requests == [[33,180]], "server lot and price")
	lot.bidder = 7
	ui._on_guild_sync(payload)
	check(auction.bids[0].disabled, "leading")
	lot.bidder = 8
	payload.members[0].balance = 0
	ui._on_guild_sync(payload)
	check(auction.bids[0].disabled, "balance")
	payload.members[0].balance = 500
	lot.left = 0
	ui._on_guild_sync(payload)
	check(auction.bids[0].disabled, "deadline")
	payload.lots.clear()
	ui._on_guild_sync(payload)
	check(auction.bids.is_empty(), "settled")
	ui._on_guild_sync({"guildId":0})
	check(auction.get_child_count() == 1, "leave")
	print("guildauction_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(int(failures > 0))
