extends SceneTree

var failed := false

func check(ok: bool, msg: String) -> void:
	if not ok:
		failed = true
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
	var supply := {"funds":760,"pactRaid":10,"partners":[{"id":5,"name":"北境之誓","state":"incoming"},{"id":10,"name":"星火骑士团","state":"open"},{"id":15,"name":"月影","state":"open"}],"skills":[],"offers":[]}
	for s in [[1,"同心",0,0,2,0,0,80,1,true],[2,"聚财",1,0,0,5,0,200,2,true],[3,"传承",1,0,3,0,0,350,3,true],[4,"军需",2,0,0,0,8,250,3,true],[5,"战术",3,0,0,0,12,300,4,false],[6,"破阵",4,5,0,0,15,500,5,false]]:
		supply.skills.append({"id":s[0],"name":s[1],"parent":s[2],"also":s[3],"exp":s[4],"gold":s[5],"raid":s[6],"cost":s[7],"level":s[8],"active":s[9]})
	for o in [[201,"祝福宝石",0,30,3,1],[202,"灵魂宝石",100,60,2,2],[204,"生命宝石",300,100,1,3],[203,"玛雅之石",300,120,2,3],[205,"攻防种子宝石",600,180,1,4]]:
		supply.offers.append({"tpl":o[0],"name":o[1],"earned":o[2],"cost":o[3],"daily":o[4],"level":o[5],"stock":2})
	var data := {"guildId":9,"name":"苍穹之翼","level":5,"leaderId":7,"members":[{"accountId":7,"name":"长风","role":"leader","contribution":420,"balance":240},{"accountId":8,"name":"云舟","balance":20}],"supply":supply}
	app._social_handler.handle_guild_sync(1095, 0, JSON.parse_string(JSON.stringify(data)))
	var rows = ui.supplies.rows
	var requests := []
	ui.supplies.request.connect(func(action, id): requests.append([action, id]))
	var path := OS.get_environment("GUILD_SHOTS")
	for res in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = res
		for tab in ["pact", "skills", "shop", "warehouse"]:
			ui.tabs.get_node(tab).pressed.emit()
			ui.supplies.scroll_vertical = 0
			for i in 6:
				await process_frame
			check(ui.panel.get_global_rect().encloses(ui.tabs.get_global_rect()), "tabs fit")
			check(ui.supplies.visible and rows.size.x <= ui.supplies.size.x, tab + " width")
			match tab:
				"pact":
					rows.get_child(1).get_node("pact_accept").pressed.emit()
					check(requests.back() == ["pact_accept",5], "accept peer")
				"skills":
					check(rows.get_child(6).get_node("learn").disabled and not rows.get_child(5).get_node("learn").disabled, "joint prerequisite")
				"shop":
					check(rows.get_child(5).get_node("buy").disabled and not rows.get_child(4).get_node("buy").disabled, "tier independent of balance")
				"warehouse":
					check(rows.get_child(5).get_node("take").disabled and rows.get_child(5).get_node("stock").disabled, "tier covers warehouse")
			if not path.is_empty():
				await RenderingServer.frame_post_draw
				var image := root.get_texture().get_image()
				check(image.get_size() == res and image.save_png(path.path_join("%s_%d.png" % [tab,res.x])) == OK, "screenshot")
	app.my_account_id = 8
	ui._show_tab("pact")
	check(rows.get_child(1).get_node("pact_accept").disabled, "member cannot sign")
	print("guilddepth_verify: ", "FAIL" if failed else "PASS")
	quit(int(failed))
