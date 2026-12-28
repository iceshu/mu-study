extends SceneTree

var failures := 0

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _initialize() -> void:
	run.call_deferred()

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
	var hud = world._hud
	var settings = hud.open_settings()
	check(settings.controls.has("boss_reminders"), "reminder setting")
	settings.close()
	await process_frame
	var rows := []
	var epoch := 1700000000000
	# Fixture: template, display name, map, map label, spawn tile, seconds left.
	for b in [
		[60, "暗黑魔王", "lorencia", "勇者大陆", 50, 35, 285],
		[13, "哥布林王", "noria", "仙踪林", 40, 72, 0],
		[18, "冰后", "devias", "冰风谷", 40, 72, 87],
		[23, "骷髅王", "dungeon", "地下城", 70, 70, 0],
		[38, "冰霜巨蛛", "raklion", "冰霜之城", 55, 48, 0],
		[50, "美杜莎", "calmness", "安宁池", 40, 70, 312],
		[67, "丛林召唤者（首领）", "darkforest", "幽暗森林", 40, 62, 0],
		[78, "巴卡斯司令官", "crywolf", "狼魂要塞", 40, 66, 0],
		[87, "咒怨魔王", "kanturu", "坎特鲁", 40, 62, 0],
		[95, "昆顿幻影", "kalima", "卡利马", 40, 62, 0],
		[109, "炼狱魔王", "loren", "罗兰峡谷", 40, 66, 0],
	]:
		rows.append({
			"id": b[2], "tplId": b[0], "name": b[1], "map": b[2], "mapName": b[3],
			"x": b[4], "y": b[5], "world": b[0] == 60, "alive": b[6] == 0,
			"nextMs": epoch + b[6] * 1000 if b[6] else 0,
		})
	var notices := []
	app.toast.connect(func(text): notices.append(text))
	app.boss_reminders = true
	var count: int = app.chat_messages.size()
	app._on_frame(1113, 0, {"serverMs": epoch, "bosses": rows})
	check(notices.is_empty() and app.chat_messages.size() == count, "silent snapshot")
	hud.open_menu()
	await process_frame
	check(hud._boss_button.is_visible_in_tree(), "HUD menu entry")
	hud._boss_button.pressed.emit()
	var ui = hud.get_node("BossUI")
	check(ui.list.get_child_count() == rows.size() and ui.clocks.size() == 3, "full roster and cooldowns")
	var first: String = ui.clocks[0].text
	await create_timer(1.5).timeout
	check(first.begins_with("倒计时 04:") and first != ui.clocks[0].text, "clock ticks without packets or device Unix time")
	for size in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = size
		for i in 5:
			await process_frame
		check(Rect2(Vector2.ZERO, Vector2(size)).encloses(ui.panel.get_global_rect()), "panel fits " + str(size))
		check(ui.list.get_child(0).get_child(0).get_child(0).texture != null, "world portrait loaded")
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var dir := OS.get_environment("BOSS_SHOTS")
			if dir.is_empty(): dir = "user://"
			var path := dir.path_join("boss_%dx%d.png" % [size.x, size.y])
			check(root.get_texture().get_image().save_png(path) == OK, path)
	notices.clear()
	count = app.chat_messages.size()
	var update := rows.duplicate(true)
	update[0].alive = true
	update[0].nextMs = 0
	app._on_frame(1113, 0, {"serverMs": epoch + 285000, "bosses": update, "spawned": "lorencia"})
	check(ui.clocks.size() == 2 and notices.size() == 1 and notices[0].contains("暗黑魔王") and world.tip.text == notices[0], "live update and HUD toast: %s, clocks=%d" % [notices, ui.clocks.size()])
	check(app.chat_messages.size() == count + 1 and app.chat_messages.back().channel == "system", "system chat line")
	app.boss_reminders = false
	app._on_frame(1113, 0, {"serverMs": epoch, "bosses": rows, "spawned": "noria"})
	check(ui.clocks.size() == 3 and notices.size() == 1 and app.chat_messages.size() == count + 1, "muted reminders still refresh")
	ui.list.get_child(1).get_child(0).get_child(-1).pressed.emit()
	check(world._adventure.navigation_goal.get("npc") == 4, "no portal chain targets local teleport NPC")
	await process_frame
	ui = hud.open_bosses()
	ui.list.get_child(2).get_child(0).get_child(-1).pressed.emit()
	check(world._adventure.navigation_goal.get("portal", false), "other map targets first portal: %s, route: %s" % [world._adventure.navigation_goal, world._adventure.first_portal("devias")])
	await process_frame
	ui = hud.open_bosses()
	ui.list.get_child(0).get_child(0).get_child(-1).pressed.emit()
	check(world._adventure.navigation_goal.get("tile") == Vector2i(50,35), "same map targets boss tile")
	world.queue_free()
	await process_frame
	print("boss_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
