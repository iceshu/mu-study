extends SceneTree

var OUT := OS.get_environment("DUEL_SEASON_OUT") + "/" if OS.has_environment("DUEL_SEASON_OUT") else "/home/hatch/workspace/mu-game-work/duel2-g137/after/"
var failures := 0

func check(ok: bool, message: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + message)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 720)
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.my_name = "星河"
	app.my_entity_id = 1
	app.hp = 100
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	var daily = world._hud.open_daily()
	daily.panel.get_node("Activities").pressed.emit()
	var state := {"phase":"season"}
	var top := [{"rank":1,"name":"霜月","count":51},{"rank":2,"name":"星河","count":45},{"rank":3,"name":"风之旅人","count":42}]
	for dims in [Vector2i(1280,844), Vector2i(844,390)]:
		root.size = dims
		await process_frame
		var entry: Button = daily.panel.get_node("DuelSeason")
		check(entry.is_visible_in_tree() and entry.position.x + entry.size.x <= 800, "duel entry fits")
		entry.pressed.emit()
		var ui: Panel = daily.get_node("DuelBoard")
		for mode in ["season", "empty"]:
			state.season = {"month":"2027-01","gold":[100000,60000,30000],"top":[] if mode=="empty" else top,"me":{"rank":0} if mode=="empty" else top[1]}
			app._dispatch_frame(1235, 1, JSON.parse_string(JSON.stringify(state)))
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			check(ui.is_visible_in_tree() and Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.get_global_rect()), "fits " + mode)
			for child in ui.get_children():
				if not ui.get_global_rect().encloses(child.get_global_rect()) or (child is Button and child.size.y < 44):
					check(false, child.name + " bounds")
			if mode == "season":
				check(ui.personal.text.contains("第 2 名") and ui.rows[2].text == "51" and ui.rows[11].text == "30000", "personal rank, wins and gold")
				ui.reload_board.pressed.emit()
				app._dispatch_frame(1235, 0, {"phase":"closed"})
				check(ui.rows[2].text == "51", "duel response preserves board")
			else:
				check(ui.personal.text.contains("未上榜") and ui.rows[1].text == "虚位以待", "empty refresh")
			var img := root.get_texture().get_image()
			check(img.get_size() == dims and img.save_png(OUT + "%s_%dx%d.png" % [mode,dims.x,dims.y]) == OK, "capture " + mode)
		state.season = {"msg":"赛季榜查询失败，请刷新"}
		app._dispatch_frame(1235, 1, state)
		check(ui.personal.text == state.season.msg and ui.reload_board.is_visible_in_tree(), "retry")
		state.season = null
		app._dispatch_frame(1235, 1, state)
		check(ui.personal.text.contains("暂未开放"), "disabled")
		ui.queue_free()
		await process_frame
		check(daily.panel.visible, "returns to daily")
	print("duelseason_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
