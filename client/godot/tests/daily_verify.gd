extends SceneTree

var failed := false
var sent := []

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_name = "Preview"
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	var hud = world._hud
	hud._ensure_hud_phase2()
	var state := {"date":"2026-12-08", "resetIn": 3723, "monthsignin": {"days":2,"milestones":[]}, "points": 60, "claimable": true, "day": 3, "signed": false,
		"signin": [1000,1500,2000,2500,3000,4000,7000], "tasks": [], "chests": []}
	var names := ["击败怪物", "通关血色城堡或恶魔广场", "尝试强化装备", "回收装备", "战盟频道发言"]
	for i in range(5):
		state.tasks.append({"id":i+1,"name":names[i],"count":[20,0,1,1,1][i],"target":20 if i==0 else 1,
			"points":[30,30,20,20,10][i],"gold":[1500,2500,1200,1000,500][i],"exp":[120,200,100,80,50][i],"claimed":i in [0,3,4]})
	for i in range(3):
		state.chests.append({"points":[30,60,100][i],"gold":[3000,6000,10000][i],"chance":[10,25,50][i],"claimed":i==0})
	app._dispatch_frame(1110, 0, state)
	hud.open_menu()
	await process_frame
	check(hud._daily_button.visible and hud._daily_button.get_node("RedDot").visible, "daily menu dot")
	check(hud._menu_button.get_node("FreePointsDot").visible, "aggregate dot")
	hud._daily_button.pressed.emit()
	await process_frame
	var ui = hud.get_node("DailyUI")
	var out := OS.get_environment("DAILY_OUT")
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		await process_frame
		await process_frame
		check(Rect2(Vector2.ZERO, Vector2(dims)).encloses(ui.panel.get_global_rect()), "daily fits " + str(dims))
		for child in ui.panel.get_children():
			check(ui.panel.get_global_rect().encloses(child.get_global_rect()), "contained: " + child.name)
		if DisplayServer.get_name() != "headless" and not out.is_empty():
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			check(image.get_size()==dims and image.save_png(out.path_join("daily_%dx%d.png" % [dims.x,dims.y]))==OK, "screenshot")
	check(ui.panel.get_node("Streak").text.ends_with("2 天"), "pending sign is not counted")
	check(ui.panel.get_node("ResetClock").text.contains("01:0"), "countdown uses snapshot")
	app.daily_reset_ms = Time.get_ticks_msec() - 1
	await process_frame
	await process_frame
	check(ui.panel.get_node("ResetClock").text.contains("等待"), "zero waits for server")
	ui.panel.get_node("Activities").pressed.emit()
	check(ui.panel.get_node("Chain").visible and not ui.panel.has_node("task_1"), "shortcuts view")
	ui.panel.get_node("Activities").pressed.emit()
	check(not ui.panel.get_node("Chain").visible and ui.panel.get_node("all_0").text.contains("（2）"), "back to batch preview")
	app.inventory_command_requested.connect(func(cmd, payload): sent.append([cmd,payload]))
	for key in ["task_1", "task_2", "chest_30", "chest_100", "signin_2", "signin_4"]:
		check(ui.panel.get_node(key).disabled, key + " disabled")
	for key in ["task_3", "chest_60", "signin_3", "all_0"]:
		var button = ui.panel.get_node(key)
		check(not button.disabled, key + " ready")
		button.pressed.emit()
		check(sent.back()==[1111, {"kind":key.get_slice("_",0),"id":int(key.get_slice("_",1)),"date":state.date}], key + " payload")
	state.claimable = false
	state.signed = true
	state.tasks[2].claimed = true
	state.chests[1].claimed = true
	app._dispatch_frame(1110, 0, state)
	check(ui.panel.get_node("all_0").disabled, "nothing left to batch claim")
	check(ui.panel.get_node("Streak").text.ends_with("3 天"), "confirmed streak")
	state.points = 80
	state.tasks[1].count = 1
	app._dispatch_frame(1110, 0, state)
	check(ui.panel.get_node("all_0").text.contains("（2）") and ui.panel.get_node("chest_100").disabled, "batch includes newly unlocked chest")
	state.tasks[1].count = 0
	app._dispatch_frame(1110, 0, state)
	check(not hud._red_dots.is_pending("daily") and ui.panel.get_node("signin_3").disabled, "state clears claimable")
	state.circuit = {"dungeon":"恶魔广场", "tomorrow":"血色城堡", "loot":2, "clear":true, "claimed":false, "recover":3, "freezeUsed":false, "rush":[
		{"name":"哥布林王", "site":"仙踪林 40,72", "gold":3000, "done":true, "claimed":false},
		{"name":"冰后", "site":"冰风谷 40,72", "gold":6000, "done":false, "claimed":false},
		{"name":"骷髅王", "site":"地下城 70,70", "gold":12000, "done":false, "claimed":false}]}
	state.date = "2027-01-03"
	state.signed = false
	state.day = 1
	state.claimable = true
	state.tasks[2].claimed = false
	state.points = 60
	state.monthsignin = {"days":6, "milestones":[{"days":7, "gold":5000, "claimed":false}]}
	app._dispatch_frame(1110, 0, state)
	check(ui.panel.get_node("collect_0").text.contains("（5）"), "includes restored sign, monthly milestone, dungeon and boss")
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		for page in ["daily", "circuit"]:
			await process_frame
			await process_frame
			for child in ui.panel.get_children():
				check(ui.panel.get_global_rect().encloses(child.get_global_rect()), "circuit contained: " + child.name)
			if DisplayServer.get_name() != "headless" and not out.is_empty():
				await RenderingServer.frame_post_draw
				var image := root.get_texture().get_image()
				check(image.get_size()==dims and image.save_png(out.path_join("%s_%dx%d.png" % [page,dims.x,dims.y]))==OK, "circuit shot")
			ui.panel.get_node("Circuit").pressed.emit()
	for key in ["collect_0", "recover_3", "featured_1", "rush_1"]:
		if key == "featured_1":
			ui.panel.get_node("Circuit").pressed.emit()
			check(ui.panel.get_node("rush_2").disabled, "unearned boss")
		var button = ui.panel.get_node(key)
		check(not button.disabled, key + " earned")
		button.pressed.emit()
		check(sent.back()==[1111, {"kind":key.get_slice("_",0),"id":int(key.get_slice("_",1)),"date":state.date}], key + " request")
	world.queue_free()
	await process_frame
	print("daily_verify ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)
