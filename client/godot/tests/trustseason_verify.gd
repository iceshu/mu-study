extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/trust2-g154/after/"
var failures := 0

func check(ok: bool, msg: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + msg)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func capture(tag: String, dims: Vector2i) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	check(img.get_size() == dims and img.save_png(OUT + "%s_%dx%d.png" % [tag,dims.x,dims.y]) == OK, tag + " " + str(dims))

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_name = "星河"
	app.hp = 100
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	world._hud._ensure_hud_phase2()
	var daily = world._hud.open_daily()
	daily.panel.get_node("Sweep").pressed.emit()
	var sweep = daily.get_node("SweepUI")
	sweep.panel.get_node("Trust").pressed.emit()
	var ui = sweep.get_node("TrustUI")
	var state := {"mask":7,"minutes":30,"fee":100,"arenaExp":150,"paid":200,"day":"2026-12-28","results":["金币 +1500 · 藏宝图 +1 · 经验 +120", "免费次数已用完", "扫荡 20 层 · 金币 +3150 · 经验 +1575"]}
	app._dispatch_frame(1220, 1, state)
	ui.buttons[1].pressed.emit()
	var top := [{"rank":1,"name":"霜月","count":78},{"rank":2,"name":"星河","count":71},{"rank":3,"name":"风之旅人","count":65}]
	var season := {"month":"2026-12","gold":[100000,60000,30000],"top":top,"me":top[1]}
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		await process_frame
		await process_frame
		var bounds := Rect2(Vector2.ZERO,Vector2(dims))
		var entry: Button = ui.panel.get_node("TrustSeason")
		check(bounds.encloses(ui.panel.get_global_rect()) and ui.panel.get_global_rect().encloses(entry.get_global_rect()) and entry.get_global_rect().size.y >= 44, "entry fits")
		await capture("trust", dims)
		entry.pressed.emit()
		var board = ui.get_node("TrustSeasonBoard")
		check(not ui.panel.visible and board.personal.text.contains("连接服务器"), "offline query")
		app._dispatch_frame(1220, 2, JSON.parse_string(JSON.stringify({"season":season})))
		await process_frame
		check(bounds.encloses(board.get_global_rect()), "board fits")
		for child in board.get_children():
			if not board.get_global_rect().encloses(child.get_global_rect()) or (child is Button and child.size.y < 44):
				check(false, child.name + " bounds")
		check(board.month.text.contains("托管赛季") and board.personal.text.contains("第 2 名") and board.rows[2].text == "78" and board.rows[11].text == "30000", "ranking and rewards")
		await capture("trustseason", dims)
		board.reload_board.pressed.emit()
		check(board.personal.text.contains("连接服务器"), "refresh")
		app._dispatch_frame(1220, 3, {"season":{"month":"2027-01","gold":season.gold,"top":[],"me":{"rank":0}}})
		check(board.personal.text.contains("未上榜") and board.rows[1].text == "虚位以待", "empty")
		app._dispatch_frame(1220, 4, {"season":{"msg":"查询失败"}})
		check(board.personal.text == "查询失败", "retry")
		app._dispatch_frame(1220, 5, {"season":null})
		check(board.personal.text.contains("暂未开放"), "disabled")
		for child in board.get_children():
			if child is Button and child.text == "返回托管": child.pressed.emit()
		await process_frame
		check(ui.panel.visible and ui.mask == 5 and ui.state == state, "preserve report and unsaved edits")
	print("trustseason_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
