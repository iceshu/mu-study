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
	var data := {"guildId":9,"name":"苍穹","level":2,"leaderId":7,"members":[
		{"accountId":7,"name":"长风","role":"leader","balance":160,"bought":{"201":1,"202":2},"taken":{"202":2}},
		{"accountId":8,"name":"云舟","balance":10}],"supply":{"funds":260,"offers":[
		{"tpl":201,"name":"祝福宝石","cost":30,"daily":3,"level":1,"stock":5},
		{"tpl":202,"name":"灵魂宝石","cost":60,"daily":2,"level":2,"stock":2},
		{"tpl":204,"name":"生命宝石","cost":100,"daily":1,"level":3,"stock":0}],"skills":[
		{"id":1,"parent":0,"name":"同心","exp":2,"gold":0,"active":true,"cost":80,"level":1},
		{"id":2,"parent":1,"name":"聚财","exp":0,"gold":5,"active":false,"cost":200,"level":2},
		{"id":3,"parent":1,"name":"传承","exp":3,"gold":0,"active":false,"cost":350,"level":3}]}}
	var path := OS.get_environment("GUILD_SHOTS")
	var rows = ui.supplies.rows
	var requests := []
	ui.supplies.request.connect(func(action, id): requests.append([action, id]))
	app._social_handler.handle_guild_sync(1095, 0, JSON.parse_string(JSON.stringify(data)))
	for res in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = res
		for tab in ["shop", "skills", "warehouse"]:
			ui.tabs.get_node(tab).pressed.emit()
			for i in 6:
				await process_frame
			check(rows.get_child_count() == 4 and ui.supplies.visible, tab + " rows")
			check(ui.panel.get_global_rect().encloses(ui.tabs.get_global_rect()), "tabs fit")
			check(ui.supplies.get_global_rect().encloses(rows.get_child(3).get_global_rect()), tab + " fits")
			var first = rows.get_child(1)
			var second = rows.get_child(2)
			match tab:
				"shop":
					check(not first.get_node("buy").disabled and second.get_node("buy").disabled and rows.get_child(3).get_node("buy").disabled, "purchase gates")
					first.get_node("buy").pressed.emit()
					check(requests.back() == ["buy",201], "buy request")
				"skills":
					check(first.get_node("learn").disabled and not second.get_node("learn").disabled, "skill gates")
				"warehouse":
					check(not first.get_node("stock").disabled and not first.get_node("take").disabled and second.get_node("take").disabled, "warehouse quota")
			if not path.is_empty():
				await RenderingServer.frame_post_draw
				var image := root.get_texture().get_image()
				check(image.get_size() == res and image.save_png(path.path_join("%s_%dx%d.png" % [tab,res.x,res.y])) == OK, "screenshot")
	app.my_account_id = 8
	ui._show_tab("skills")
	check(rows.get_child(2).get_node("learn").disabled, "member cannot learn")
	ui._on_guild_sync({"guildId":0})
	check(rows.get_child_count() == 1 and rows.get_child(0).text.contains("加入"), "clear on leave")
	print("guildshop_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(int(failures > 0))
