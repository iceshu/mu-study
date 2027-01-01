extends SceneTree

var failures := 0

func check(ok: bool, msg: String) -> void:
	print("PASS " if ok else "FAIL ", msg)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "Preview"
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50,55)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var rows := []
	for i in 7:
		rows.append({"id":[1,2,3,5,8,10,29][i],"group":["成长","成长","成长","成长","成长","征战","试炼"][i],
			"name":["初踏大陆","崭露锋芒","独当一面","荣耀之巅","满月誓约","百战不殆","百胜王"][i],
			"title":["远行者","","破晓先锋","星辰领主","守望者","猎魔人","不败战魂"][i],
			"metric":["level","level","level","level","signin","kills","wins"][i],
			"goal":[10,30,60,200,30,100,100][i],"count":[78,78,78,78,14,120,3][i],
			"done":i in [0,1,2,5],"defense":[0,0,2,5,3,1,4][i],"gold":1000,"gems":0})
	var state := {"rows":rows,"equipped":3,"title":"破晓先锋","pending":0,"unlocks":null,
		"wall":{"owned":3,"total":6,"defense":2,"tiers":[{"count":3,"defense":2},{"count":8,"defense":5},{"count":15,"defense":9},{"count":25,"defense":15}]}}
	app._on_frame(1124,0,state)
	var ui = world._hud.open_achievements()
	await process_frame
	check(ui.tabs[-1].text == "称号墙", "wall entry")
	ui.tabs[-1].pressed.emit()
	await process_frame
	check(ui.list.get_child_count() == 6, "exclude ordinary achievements")
	check(ui.list.get_child(0).get_child(0).text == "佩戴" and ui.list.get_child(1).get_child(0).text == "卸下", "wear controls")
	var locked = ui.list.get_child(2)
	check(locked.get_child_count() == 1 and locked.get_child(0).text == "预览", "locked title can only preview")
	check(ui._unlock_hint(rows[3]) == "角色等级 200 · 还差 122", "level gap")
	check(ui._unlock_hint({"metric":"rank","goal":1,"count":3}).contains("前 1 名"), "rank is lower-is-better")
	check(ui._title_stats(rows[0]).after == 2 and ui._title_stats(rows[3]).current == 4, "decoration replaces worn bonus only")
	check(ui._title_stats(rows[3]).after == 7, "non-threshold preview")
	# Simulate one title short of a tier, then refresh the visible wall.
	state.wall.tiers[1].count = 4
	ui.panel.queue_redraw()
	state.shop = {"tier":1,"tiers":[0,100],"balance":50,"lifetime":80,"offers":[{"id":61,"tier":2,"cost":70}]}
	var offer := {"metric":"shop","id":61}
	check(ui._unlock_hint(offer).contains("累计还差 20 点"), "shop tier gap")
	state.shop.tier = 2
	state.shop.lifetime = 100
	check(ui._unlock_hint(offer) == "兑换还差 20 点", "shop spendable gap")
	state.shop.balance = 70
	check(ui._unlock_hint(offer).contains("可前往"), "shop ready")
	state.erase("shop")
	check(ui._title_stats(rows[3]).after == 10 and ui._title_stats(rows[2]).after == 4, "next tier only for new collection")
	var out := OS.get_environment("TITLE_OUT")
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		for i in 5: await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO, Vector2(dims)).encloses(ui.panel.get_global_rect()), "fits %s" % dims)
		check(ui.scroll.position.y == 142 and ui.scroll.get_global_rect().encloses(ui.list.get_child(2).get_global_rect()), "three full rows below tiers")
		if out:
			check(root.get_texture().get_image().save_png(out.path_join("title-%dx%d.png" % [dims.x,dims.y])) == OK, "screenshot")
		locked.get_child(0).pressed.emit()
		await RenderingServer.frame_post_draw
		check(ui.preview.visible and app.achievements.equipped == 3 and state.wall.owned == 3, "preview is local")
		if out:
			check(root.get_texture().get_image().save_png(out.path_join("preview-%dx%d.png" % [dims.x,dims.y])) == OK, "preview screenshot")
		ui.preview.get_child(0).get_child(0).pressed.emit()
		await process_frame
	state.equipped = 1
	state.title = "远行者"
	app._on_frame(1124,0,state)
	await process_frame
	check(ui.list.get_child(0).get_child(0).text == "卸下", "server refresh preserves wall and updates worn title")
	ui.tabs[0].pressed.emit()
	check(ui.scroll.position.y == 114 and ui.near_button.visible, "ordinary list restored")
	print("title_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
