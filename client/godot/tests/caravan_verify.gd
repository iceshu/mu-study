extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + label)
	if not ok: failures += 1

func has_label(panel: Control, text: String) -> bool:
	for child in panel.get_children():
		if child is Label and child.text == text:
			return true
	return false

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var out := OS.get_environment("CARAVAN_OUT")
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
	await process_frame
	var entry: Button = daily.panel.get_node("Caravan")
	check(not entry.get_rect().intersects(daily.panel.get_node("Dice").get_rect()), "daily entry spacing")
	entry.pressed.emit()
	var ui = daily.get_node("CaravanUI")
	check(not daily.panel.visible and not ui.panel.has_node("Buy0"), "offline market")
	var s := {"market":"勇者大陆","map":"lorencia","day":Time.get_date_string_from_unix_time(int(Time.get_unix_time_from_system()) + 28800),"used":3,"capacity":6,"gold":500,"msg":"","rows":[
		{"id":"wine","name":"橡木酒","buy":300,"sell":270,"held":2,"nextCost":300,"dest":"冰风谷","best":729},
		{"id":"silk","name":"月光绸","buy":760,"sell":684,"held":1,"nextCost":450,"dest":"冰风谷","best":495},
		{"id":"crystal","name":"霜水晶","buy":630,"sell":567,"held":0,"dest":"仙踪林","best":810}]}
	app._dispatch_frame(1248,1,s)
	check(not ui.panel.get_node("Buy0").disabled and not ui.panel.get_node("Sell1").disabled and ui.panel.get_node("Sell2").disabled, "trade controls")
	check(has_label(ui.panel, "新购转卖  +429") and has_label(ui.panel, "新购转卖  -265"), "route margins use today's buy, not held cost")
	check(has_label(ui.panel, "下件本地卖  +234") and has_label(ui.panel, "下件本地卖  -30"), "next FIFO local sale")
	check(has_label(ui.panel, "本地转卖  -63"), "immediate resale spread")
	check(has_label(ui.panel, "最优  勇者大陆买橡木酒 300 → 冰风谷卖 729  ·  每件 +429"), "best new purchase by margin, not sell price")
	check(has_label(ui.panel, "本地货值  1224 金币"), "all cargo at current local bids")
	check(ui._reset_text("1970-01-01", 86399).ends_with("00:00:01") and ui._reset_text("1970-01-01", 86400).contains("请刷新"), "Beijing rollover")
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		for frame in 4: await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()), "fits " + str(dims))
		for c in ui.panel.get_children():
			check(ui.panel.get_global_rect().encloses(c.get_global_rect()) and (not c is Button or c.get_global_rect().size.y >= 44), c.text)
		var img := root.get_texture().get_image()
		check(img.get_size() == dims and img.save_png(out.path_join("caravan_%dx%d.png" % [dims.x,dims.y])) == OK, "saved " + str(dims))
	s.rows[0].erase("nextCost")
	s.rows[2].best = s.rows[2].buy
	s.msg = "购入 橡木酒  ·  金币 −300"
	s.used = 6
	app._dispatch_frame(1248,2,s)
	check(has_label(ui.panel, "下件成本未知") and has_label(ui.panel, "新购转卖  持平"), "legacy cargo and break-even")
	check(has_label(ui.panel, s.msg) and ui.panel.get_children().any(func(c): return c is Label and c.text.contains("未扣传送费")), "receipt keeps travel warning")
	check(ui.panel.get_node("Buy0").disabled and not ui.panel.get_node("Sell0").disabled, "full cargo still sells")
	s.used = 3
	s.gold = 299
	app._dispatch_frame(1248,3,s)
	check(ui.panel.get_node("Buy0").disabled and ui.panel.get_node("Buy0").text == "差1金", "insufficient gold gap")
	s.erase("day")
	s.rows[0].erase("best")
	app._dispatch_frame(1248,4,s)
	check(has_label(ui.panel, "暂无异地报价") and has_label(ui.panel, "今日新购暂无盈利路线") and has_label(ui.panel, "北京 0 点换价 · 到站刷新"), "no profitable route and missing date")
	ui.panel.get_node("Refresh").pressed.emit()
	check(not ui.panel.has_node("Buy0"), "offline refresh clears quotes")
	ui.panel.get_node("Close").pressed.emit()
	await process_frame
	check(daily.panel.visible, "returns to daily")
	print("caravan_verify: ", "PASS" if failures==0 else "FAIL")
	quit(0 if failures==0 else 1)
