extends SceneTree

var failures := 0

func check(ok: bool, msg: String) -> void:
	print("PASS " if ok else "FAIL ", msg)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func fixture() -> Dictionary:
	var path := OS.get_environment("SEVEN_FIXTURE")
	if path: return JSON.parse_string(FileAccess.get_file_as_string(path))
	var rows := []
	for id in range(1, 37):
		var day := 1 + (id - 1) / 4 if id <= 28 else mini(7, id - 28)
		rows.append({"id":id, "day":day, "name":["击败一名首领","竞技场获得首胜","交易行购买一次","累计签到 4 天"][(id-1)%4], "goal":7 if id == 36 else 4, "count":4 if id <= 14 else 3, "ready":id == 14, "claimed":id <= 13 or id in [29,30,31], "gold":50000 if id == 36 else 2000, "gems":5 if id == 36 else 1, "title":"七曜先锋"})
	return {"rows":rows, "claimable":true, "day":4}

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
	var state := fixture()
	app._on_frame(1149,0,state)
	hud.open_menu()
	await process_frame
	check(hud._seven_button.visible and hud._seven_button.get_node("RedDot").visible, "menu claim dot")
	hud._seven_button.pressed.emit()
	var ui = hud.get_node("SevenDayUI")
	await create_timer(0.5).timeout
	check(ui.selected == 4 and ui.tabs.size() == 7 and ui.claims.size() == 6, "seven tabs / four goals / two bonuses")
	check(ui.claims[0].disabled and not ui.claims[1].disabled and ui.claims[4].disabled and ui.claims[5].disabled, "only available claim enabled")
	var out := OS.get_environment("SEVEN_OUT")
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		for i in 5: await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()), "panel fits %s" % dims)
		for b in ui.claims + ui.tabs:
			check(ui.panel.get_global_rect().encloses(b.get_global_rect()) and b.size.y >= 44, "touch target")
		if out: check(root.get_texture().get_image().save_png(out.path_join("panel-%dx%d.png" % [dims.x,dims.y])) == OK, "panel screenshot")
	ui.tabs[6].pressed.emit()
	check(ui.selected == 7 and ui.claims[1].text == "未开放" and ui.claims[1].disabled, "future preview")
	ui.tabs[3].pressed.emit()
	state.rows[13].claimed = true
	state.rows[13].ready = false
	state.claimable = false
	app._on_frame(1149,1,state)
	check(ui.claims[1].disabled and not hud._red_dots.is_pending("sevenday"), "claim sync clears dot")
	print("sevenday_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
