extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/wheel2-g141/after/"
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
	daily.panel.get_node("Wheel").pressed.emit()
	var wheel = daily.get_node("WheelUI")
	var prizes := []
	for i in 8:
		prizes.append({"gold":[30000,0,2000,0,8000,0,1000,0][i],"exp":[0,3000,0,8000,0,5000,0,20000][i],"weight":[1,22,20,10,6,18,20,3][i],"jackpot":i==0})
	var run_state := {"rules":{"prizes":prizes,"fee":5000,"limit":6,"pity":20},"used":0,"misses":14,"gold":56000,"winner":-1}
	app._dispatch_frame(1230, 0, run_state)
	var state := {}
	var top := [{"rank":1,"name":"霜月","count":51},{"rank":2,"name":"星河","count":45},{"rank":3,"name":"风之旅人","count":42}]
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		await process_frame
		var entry: Button = wheel.panel.get_node("WheelSeason")
		check(entry.is_visible_in_tree() and entry.position.x + entry.size.x <= 733 and entry.get_global_rect().size.y >= 44, "wheel entry fits")
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(OUT + "wheel_%dx%d.png" % [dims.x,dims.y]) == OK, "capture entry")
		entry.pressed.emit()
		var ui = wheel.get_node("WheelBoard")
		check(not wheel.panel.visible and ui.personal.text.contains("连接服务器"), "offline season only")
		for mode in ["season", "empty"]:
			state.season = {"month":"2027-01","gold":[100000,60000,30000],"top":[] if mode=="empty" else top,"me":{"rank":0} if mode=="empty" else top[1]}
			app._dispatch_frame(1230, 1, JSON.parse_string(JSON.stringify(state)))
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			check(ui.is_visible_in_tree() and Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.get_global_rect()), "fits " + mode)
			for child in ui.get_children():
				if not ui.get_global_rect().encloses(child.get_global_rect()) or (child is Button and child.size.y < 44):
					check(false, child.name + " bounds")
			if mode == "season":
				check(ui.personal.text.contains("第 2 名") and ui.rows[2].text == "51" and ui.rows[11].text == "30000", "personal rank, spins and gold")
				app._dispatch_frame(1230, 0, run_state)
				check(ui.rows[2].text == "51", "wheel response preserves board")
			else:
				check(ui.personal.text.contains("未上榜") and ui.rows[1].text == "虚位以待", "empty refresh")
			var img := root.get_texture().get_image()
			check(img.get_size() == dims and img.save_png(OUT + "%s_%dx%d.png" % [mode,dims.x,dims.y]) == OK, "capture " + mode)
		ui.reload_board.pressed.emit()
		state.season = {"msg":"赛季榜查询失败，请刷新"}
		app._dispatch_frame(1230, 1, state)
		check(ui.personal.text == state.season.msg and ui.reload_board.is_visible_in_tree(), "retry")
		state.season = null
		app._dispatch_frame(1230, 1, state)
		check(ui.personal.text.contains("暂未开放"), "disabled")
		for child in ui.get_children():
			if child is Button and child.text == "返回转盘":
				child.pressed.emit()
		await process_frame
		check(wheel.panel.visible and wheel.state == run_state and not wheel.spin.disabled, "returns to active wheel")
	print("wheelseason_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
