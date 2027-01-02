extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + label)
	if not ok: failures += 1

func has_label(panel: Control, snippet: String) -> bool:
	for child in panel.get_children():
		if child is Label and snippet in child.text:
			return true
	return false

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var out := OS.get_environment("WANTED_OUT")
	if out.is_empty(): out = OS.get_user_data_dir()
	DirAccess.make_dir_recursive_absolute(out)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_name = "Preview"
	app.my_pos = Vector2i(50,55)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	world._hud._ensure_hud_phase2()
	var daily = world._hud.open_daily()
	daily.panel.get_node("Bounty").pressed.emit()
	var board = daily.get_node("BountyUI")
	board.panel.get_node("wanted_0").pressed.emit()
	var ui = board.get_node("WantedUI")
	check(not board.panel.visible and not ui.panel.has_node("Fund0"), "offline board")
	var s := {"page":0,"pages":2,"total":5,"gold":23600,"msg":"","step":1000,"cap":100000,"rows":[
		{"id":2,"name":"暗夜裁决者","level":278,"pk":16,"pool":82000,"rev":82,"mine":false},
		{"id":3,"name":"霜城孤影","level":203,"pk":7,"pool":45000,"rev":45,"mine":false},
		{"id":4,"name":"赤焰骑士","level":156,"pk":3,"pool":18000,"rev":18,"mine":false}]}
	app._dispatch_frame(1246,1,s)
	check(not ui.panel.get_node("Fund0").disabled and ui.panel.get_node("Prev").disabled and not ui.panel.get_node("Next").disabled, "fund and page controls")
	check(ui.priority == 0 and has_label(ui.panel, "距离未知") and has_label(ui.panel, "82000 / 100000"), "snapshot priority, distance fallback and progress")
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		for frame in 4: await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()), "fits " + str(dims))
		for c in ui.panel.get_children():
			check(ui.panel.get_global_rect().encloses(c.get_global_rect()) and (not c is Button or c.get_global_rect().size.y >= 44), c.text)
		var img := root.get_texture().get_image()
		check(img.get_size() == dims and img.save_png(out.path_join("wanted_%dx%d.png" % [dims.x,dims.y])) == OK, "saved " + str(dims))
	s.rows[0].pool = 100000
	s.rows[1].mine = true
	s.gold = 999
	app._dispatch_frame(1246,2,s)
	for i in 3:
		check(ui.panel.get_node("Fund%d" % i).disabled, "cap, self, insufficient gold")
	s.rows[0].mine = true
	s.rows[1].mine = false
	s.rows[2].pool = 0
	s.msg = "已加赏"
	app._dispatch_frame(1246,3,s)
	check(ui.priority == 1 and has_label(ui.panel, "暂无赏金") and has_label(ui.panel, "自动获得") and has_label(ui.panel, s.msg), "skip self and keep payout visible after funding")
	app._dispatch_frame(1246,4,{"rows":[{"name":"旧榜","pool":0}]})
	check(ui.priority == -1 and ui.panel.get_node("Fund0").disabled and ui.panel.get_node("Fund0").text == "请刷新", "incomplete packet cannot fund")
	await process_frame
	s.rows = []
	s.total = 0
	s.msg = ""
	app._dispatch_frame(1246,5,s)
	check(has_label(ui.panel, "红名玩家") and has_label(ui.panel, "加赏后"), "empty list explains listing and funding")
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(out.path_join("wanted_empty_844x390.png")) == OK, "empty screenshot")
	check(not ui.panel.has_node("Fund0"), "empty list clears targets")
	ui.panel.get_node("Close").pressed.emit()
	await process_frame
	check(board.panel.visible, "returns to bounty")
	print("wanted_verify: ", "PASS" if failures==0 else "FAIL")
	quit(0 if failures==0 else 1)
