extends "res://tests/boss_verify.gd"

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_pos = Vector2i(50, 55)
	app.hp = 100
	app.static_data.start()
	while not StaticGameData.is_ready:
		await process_frame
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	var rows := []
	var epoch := 1700000000000
	for b in [
		[60, "暗黑魔王", "勇者大陆", 300], [13, "哥布林王", "仙踪林", 0],
		[18, "冰后", "冰风谷", 87], [23, "骷髅王", "地下城", 0],
		[38, "冰霜巨蛛", "冰霜之城", 0], [50, "美杜莎", "安宁池", 342],
		[67, "丛林召唤者（首领）", "幽暗森林", 0],
	]:
		rows.append({"id":str(b[0]), "tplId":b[0], "name":b[1], "world":b[0] == 60,
			"mapName":b[2], "x":40, "y":72, "alive":b[3] == 0, "nextMs":epoch + b[3]*1000})
	app.boss_contest = {"id":"60", "live":false, "maxHp":100000, "hp":0}
	app._on_frame(1113, 0, {"serverMs":epoch, "bosses":rows})
	var ui = world._hud.open_bosses()
	check(not ui.hint.visible, "no subscription control until server enables it")
	app._on_frame(1213, 0, {"warningSec":300, "ids":[]})
	var button = ui.list.get_child(0).find_child("Subscribe", true, false)
	check(button.text == "订阅" and ui.hint.text.contains("5 分钟"), "configured lead time")
	app._on_frame(1213, 1, {"warningSec":300, "ids":["60", "18"]})
	check(ui.list.get_child(0).find_child("Subscribe", true, false).text == "取消订阅", "confirmed subscription")
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		for i in 6:
			await process_frame
		var bounds := Rect2(Vector2.ZERO, Vector2(dims))
		check(bounds.encloses(ui.panel.get_global_rect()), "panel fits " + str(dims))
		check(ui.panel.get_global_rect().encloses(ui.list.get_child(0).get_global_rect()), "contest row fits")
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var dir := OS.get_environment("ALERT_SHOTS")
			if dir.is_empty(): dir = "user://"
			var path := dir.path_join("alert_%dx%d.png" % [dims.x, dims.y])
			check(root.get_texture().get_image().save_png(path) == OK, path)
	app._on_frame(1213, 2, {"warningSec":300, "ids":["18"]})
	check(ui.list.get_child(0).find_child("Subscribe", true, false).text == "订阅", "confirmed cancellation")
	ui.list.get_child(0).find_child("Subscribe", true, false).pressed.emit()
	check(not app.boss_alert_ids.has("60"), "offline click cannot grant subscription")
	app._on_frame(1051, 0, {"kind":"event", "text":"冰后将在 5 分钟后刷新"})
	check(world.tip.text.contains("冰后"), "private event warning reaches HUD")
	world.queue_free()
	await process_frame
	print("alert_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
