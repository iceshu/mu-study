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
	var hud = world._hud
	hud._ensure_hud_phase2()
	var rows: Array = []
	var fixture := OS.get_environment("ACHIEVEMENT_FIXTURE")
	if fixture:
		rows = JSON.parse_string(FileAccess.get_file_as_string(fixture))
	else:
		for i in 8:
			rows.append({"id":i+1,"group":"成长" if i < 5 else "征战","metric":"level" if i < 5 else "kills","goal":[10,30,60,100,200,100,1000,10000][i],"count":48 if i < 5 else 97,"done": i<2,"name":["初踏大陆","崭露锋芒","独当一面","百级荣光","荣耀之巅","百战不殆","千军破","万夫莫敌"][i],"gold":[1000,3000,5000,8000,20000,1500,5000,15000][i],"gems":2 if i == 3 else 0,"title":["远行者","","破晓先锋","","星辰领主","猎魔人","","万人敌"][i],"defense":[0,0,2,0,5,1,0,4][i]})
	var state := {"rows":rows,"equipped":1,"title":"远行者","pending":0,"unlocks":null}
	app._on_frame(1124,0,state)
	hud.open_menu()
	await process_frame
	check(hud._achievement_button.visible,"menu entry")
	hud._achievement_button.pressed.emit()
	var ui = hud.get_node("AchievementUI")
	await create_timer(0.5).timeout
	check(ui.list.get_child_count() >= 5 and ui.list.get_child(0).get_child(0).text == "卸下", "equipped title control")
	for button in ui.list.get_child(4).get_children():
		check(button.text == "预览", "locked row cannot equip")
	state.pending = 2
	app._on_frame(1124,0,state)
	ui.near_button.pressed.emit()
	check(ui.claim_button.visible and ui.claim_button.pressed.is_connected(app.claim_all_achievements), "claim all wired")
	if not fixture:
		check(ui.list.get_child_count() == 6 and ui.list.get_child(0).get_meta("achievement_id") == 6 and ui.list.get_child(1).get_meta("achievement_id") == 3, "unfinished across categories sorted by ratio")
		check(ui._ratio({"metric":"rank","done":false,"goal":10,"count":20}) == 0.5, "inverse progress")
	var out := OS.get_environment("ACHIEVEMENT_OUT")
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		for i in 5: await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()), "panel fits %s" % dims)
		if out:
			check(root.get_texture().get_image().save_png(out.path_join("panel-%dx%d.png" % [dims.x,dims.y])) == OK,"panel screenshot")
		if not fixture:
			ui.list.get_child(1).get_child(0).pressed.emit()
			await RenderingServer.frame_post_draw
			check(ui.preview.visible and app.achievements.equipped == 1 and app.achievements.title == "远行者", "locked preview leaves equipment intact")
			if out:
				check(root.get_texture().get_image().save_png(out.path_join("preview-%dx%d.png" % [dims.x,dims.y])) == OK, "preview screenshot")
			ui.preview.get_child(0).get_child(0).pressed.emit()
			await process_frame
	state.pending = 0
	app._on_frame(1124,0,state)
	check(ui.selected == "即将达成" and app.achievements.pending == 0, "claim refresh preserves sort")
	ui.tabs[-1].pressed.emit()
	await process_frame
	check(ui.selected == "称号" and ui.list.get_child_count()>1,"titles filter")
	state.shop = {"balance":120,"lifetime":160,"tier":2,"tiers":[0,100,250],"offers":[
		{"id":1,"tier":1,"cost":20,"gems":1,"title":"","defense":0},
		{"id":61,"tier":2,"cost":70,"gems":0,"title":"星辉行者","defense":2},
		{"id":62,"tier":3,"cost":150,"gems":0,"title":"荣耀之巅","defense":4}]}
	rows.append({"id":61,"metric":"shop","group":"点数商店","title":"星辉行者","defense":2,"name":"70 点","done":false})
	app._on_frame(1124,0,state)
	ui.shop_button.pressed.emit()
	await process_frame
	check(ui.list.get_child_count() == 3 and not ui.list.get_child(1).get_child(0).disabled and ui.list.get_child(2).get_child(0).disabled, "shop tier gates")
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		for i in 5: await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()) and ui.scroll.get_global_rect().encloses(ui.list.get_child(2).get_global_rect()), "shop fits %s" % dims)
		if out:
			check(root.get_texture().get_image().save_png(out.path_join("shop-%dx%d.png" % [dims.x,dims.y])) == OK,"shop screenshot")
	rows[-1].done = true
	state.shop.balance = 50
	app._on_frame(1124,0,state)
	await process_frame
	check(ui.list.get_child(1).get_child(0).text == "已收藏", "purchase refresh")
	ui.tabs[-1].pressed.emit()
	state.equipped = 0
	state.title = ""
	state.unlocks = [rows[0].id]
	app._on_frame(1124,0,state)
	await process_frame
	check(hud.get_node("AchievementBanner").visible and ui.list.get_child(0).get_child(0).text == "佩戴", "unlock banner and unequip sync")
	var view = load("res://scripts/game/entity_view.gd").new()
	world.add_child(view)
	view.setup_logical(765,"Hero",50,55)
	app._on_frame(1125,0,{"id":765,"title":"猎魔人"})
	check(view.plate_title == "猎魔人", "remote title delta")
	print("achievement_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
