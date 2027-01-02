extends SceneTree

var failures := 0

func check(ok: bool, title: String) -> void:
	print("PASS " if ok else "FAIL ", title)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "星辰"
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50,55)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var hud = world._hud
	hud._ensure_hud_phase2()
	hud.open_menu()
	await process_frame
	check(hud._arena_button.visible, "menu entry")
	hud._arena_button.pressed.emit()
	var ui = hud.get_node("ArenaUI")
	var data := {"rank": 18, "points": 1268, "free": 3, "fee": 0, "choices": []}
	for i in 3:
		data.choices.append({"id": 90+i, "name": ["暮光之刃", "霜月", "林间回响"][i], "class": i+1, "level": 68-i*3, "rank": 12+i*4, "points": 1320-i*34, "power": 15340-i*721})
	app._on_frame(1119, 0, data)
	check(ui.buttons[0].visible and ui._usage().contains("剩 3"), "legacy offer without fee schedule or previews")
	check(ui._preview(data.choices[0]).is_empty(), "no fabricated legacy rating")
	check(ui._matchup(14000, 0).contains("无法比较"), "unknown power is not an even match")
	data.merge({"daily":5, "paidFee":5000, "power":14000, "band":10, "seconds":120, "ladder":{},
		"rewards":[{"rank":1,"gold":50000},{"rank":10,"gold":20000},{"rank":50,"gold":10000},{"rank":100,"gold":5000}]})
	for i in 3:
		data.choices[i].merge({"rebirth":2-i, "winDelta":[17,16,15][i], "lossDelta":-8})
	data.choices[0].power = 17000
	data.choices[2].power = 11500
	data.choices[2].points = 1200
	app._on_frame(1119, 0, data)
	app._on_frame(1207, 0, {"current":2,"first":3000,"claimed":false,"best":7,"milestones":[{"wins":3,"gold":2000}]})
	check(ui._daily_reward().contains("10000") and ui._daily_reward().contains("再升 8") and ui._daily_reward().contains("20000"), "rank reward and next tier value")
	check(ui._matchup(14000, 17000).contains("更高  +3000") and ui._matchup(14000, 11500).contains("更低  -2500"), "opponent power direction")
	check(ui._matchup(14000, 14619).contains("接近"), "close matchup")
	check(ui._preview(data.choices[0]) == ["胜 1285 (+17)", "负 1260 (-8)"], "projected totals use server deltas")
	check(ui._reward_hint().contains("+5000"), "next win includes first and milestone")
	check(ui._usage().contains("3/5") and ui._usage().contains("5000"), "remaining and future price")
	for dims in [Vector2i(1280,720), Vector2i(1280,844), Vector2i(844,390)]:
		root.size = dims
		for i in 5:
			await process_frame
		await RenderingServer.frame_post_draw
		check(ui.visible and Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()), "panel fits %s" % dims)
		for i in 3:
			check(ui.buttons[i].visible and ui.buttons[i].size.y >= 44 and ui.portraits[i] != null and ui.targets[i] == 90+i, "opponent %d" % i)
		var dir := OS.get_environment("ARENA_OUT")
		if dir:
			check(root.get_texture().get_image().get_size() == dims and root.get_texture().get_image().save_png(dir.path_join("arena-%dx%d.png" % [dims.x,dims.y])) == OK, "capture")
	ui.watch.pressed.emit()
	var live = ui.get_node("ArenaLive")
	var match_row := {"id": 501, "score": [1,1], "names": ["暮光之刃", "霜月"], "classes": [1,2], "hp": [3460,1530], "maxHp": [4100,3200], "seconds": 48, "result": ""}
	var second := match_row.duplicate(true)
	second.id = 502
	app._on_frame(1119, 0, {"broadcasts": [match_row, second]})
	check(live.matches.size() == 2 and not ui.panel.visible and app.arena_state.fee == 0, "live feed does not overwrite offers")
	live.next.pressed.emit()
	app._on_frame(1119, 0, {"broadcasts": [second, match_row]})
	check(live.index == 0, "stick to selected live match after reorder")
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(live.get_global_rect()), "live fits %s" % dims)
		var dir := OS.get_environment("ARENA_OUT")
		if dir:
			check(root.get_texture().get_image().save_png(dir.path_join("live-%dx%d.png" % [dims.x,dims.y])) == OK, "live capture")
	app._on_frame(1119, 0, {"broadcasts": []})
	check(live.matches.is_empty() and not live.next.visible, "ended matches clear")
	live.get_child(2).pressed.emit()
	await process_frame
	check(ui.panel.visible, "back to challenge")
	data.free = 0
	data.fee = 5000
	data.paidUsed = 2
	data.rank = 101
	app._on_frame(1119, 0, data)
	check(ui.buttons[0].text.contains("5000"), "paid challenge")
	check(ui._usage().contains("付费已用 2") and ui._daily_reward().contains("暂无奖励"), "paid usage and out of rewards")
	check(ui._daily_reward().contains("5000"), "first eligible reward")
	data.rank = 1
	data.points = 3
	data.choices[0].points = 2
	app._on_frame(1119, 0, data)
	check(ui._daily_reward().contains("最高档") and ui._daily_reward().contains("50000"), "top tier has no further target")
	check(ui._preview(data.choices[0]) == ["胜 5 (+2)", "负 0 (-3)"], "both ratings floored at zero")
	ui.mail.pressed.emit()
	await process_frame
	check(hud.has_node("MailUI") and not hud.has_node("ArenaUI"), "open reward mail")
	if hud.has_node("MailUI"):
		hud.get_node("MailUI").queue_free()
	await process_frame
	hud.open_rank()
	var board = hud.get_node("RankUI")
	app._on_frame(1081, 0, {"ok":true, "entries":[], "arena":[{"rank":18,"name":"星辰","points":1268,"class":1}]})
	board.arena_tab.pressed.emit()
	check(board.footer.visible, "arena rank tab")
	board.queue_free()
	await process_frame
	world._on_aoi_spawn([{"id":92001,"name":"霜月","kind":"monster","tplId":-9,"class":2,"x":50,"y":58,"hp":100,"maxHp":100}])
	var bot = world._entities[92001]
	check(bot.kind == 1 and bot._glb_path(bot._class_id) == bot._preferred_character(load("res://scripts/game/class_visuals.gd").model(2)), "hostile class model")
	for outcome in ["胜利", "失败"]:
		app._on_frame(1119, 0, {"active":true,"result":outcome,"delta":16 if outcome == "胜利" else -8})
		await process_frame
		check(hud.get_node("ArenaBanner").visible and hud.get_node("ArenaBanner").state.result == outcome, outcome)
	world.queue_free()
	await process_frame
	print("arena_verify: ", "PASS" if not failures else "FAIL")
	quit(1 if failures else 0)
