extends SceneTree
var failures := 0
func check(ok: bool, msg: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", msg)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280,720)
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
	var state := {"offlineDays":3,"cooldownDays":30,"start":12345,"day":3,"level":12,"expPct":50,"daily":[],"guide":[]}
	for i in 7:
		state.daily.append({"gold":20000 if i == 6 else 5000+i*1000,"ready":i==2,"claimed":i<2})
	for i in 6:
		state.guide.append({"gold":[500,1000,1500,2000,3000,5000][i],"name":["击败一只怪物","穿戴一件装备","学习职业技能","查看战盟信息","浏览交易行","通关万魔塔一层"][i],"level":[1,3,5,10,20,30][i],"claimed":i<2,"ready":i==2})
	app._on_frame(1168,0,state)
	await create_timer(0.4).timeout
	var ui = hud.get_node_or_null("JourneyUI")
	if not ui:
		print("FAIL welcome")
		quit(1)
		return
	check(ui.daily and ui.actions[0].disabled and not ui.actions[2].disabled and ui.actions[3].disabled,"welcome claim gates")
	var out := OS.get_environment("JOURNEY_OUT")
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		for tab in 2:
			ui.tabs[tab].pressed.emit()
			for i in 4: await process_frame
			await RenderingServer.frame_post_draw
			check(Rect2(Vector2.ZERO, Vector2(dims)).encloses(ui.panel.get_global_rect()),"panel fits")
			for b in ui.actions + ui.tabs:
				if b.visible: check(ui.panel.get_global_rect().encloses(b.get_global_rect()) and b.size.y>=44,"touch bounds")
			if out: check(root.get_texture().get_image().save_png(out.path_join("%s-%dx%d.png" % ["guide" if tab else "comeback",dims.x,dims.y]))==OK,"capture")
	check(not ui.actions[3].disabled and ui.actions[4].disabled,"guide level")
	state.guide[2].ready = false
	state.guide[2].claimed = true
	app._on_frame(1168,1,state)
	check(ui.actions[2].disabled,"claim sync")
	ui.actions[3].pressed.emit()
	await process_frame
	check(hud.has_node("GuildUI") and not hud.has_node("JourneyUI"),"guild shortcut")
	hud.get_node("GuildUI").queue_free()
	await process_frame
	hud.open_menu()
	await create_timer(0.3).timeout
	check(hud._journey_button.is_visible_in_tree(),"menu entry")
	hud._journey_button.pressed.emit()
	check(hud.has_node("JourneyUI"),"reopen")
	ui = hud.get_node("JourneyUI")
	state.day = 0
	state.start = 0
	state.guide[0].claimed = false
	app._on_frame(1168,2,state)
	await process_frame
	check(ui.actions[0].disabled,"expired track")
	ui.tabs[1].pressed.emit()
	app.hp = 100
	world._me.hp = 100
	var rules = load("res://scripts/game/server_rules.gd")
	rules.MONSTER_SPAWNS[1] = {"map":"lorencia","x":45,"y":64}
	ui.actions[0].pressed.emit()
	check(world._adventure.navigation_goal.get("tile") == Vector2i(45,64),"hunt path")
	print("comeback_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
