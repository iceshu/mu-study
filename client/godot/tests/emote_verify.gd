extends SceneTree

var failures := 0
var sent := []

func check(ok: bool, message: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", message])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func frame() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw

func run() -> void:
	var out := OS.get_environment("EMOTE_OUT")
	if out.is_empty():
		out = ProjectSettings.globalize_path("user://emote")
	DirAccess.make_dir_recursive_absolute(out)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "星辰"
	app.map_id = "lorencia"
	app.inventory_command_requested.connect(func(cmd, p):
		if cmd == 1013: sent.append(p))
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await frame()
	world._hud._ensure_hud_phase2()
	var chat = world._hud.get_node("ChatBox")
	var wheel = chat.wheel
	wheel.favorite_path = out.path_join("test_favorites.cfg")
	wheel.favorites.clear()
	wheel.shortcuts[0].pressed.emit()
	for i in 4:
		wheel.spokes[i].pressed.emit()
	check(wheel.managing and wheel.favorites.size() == 3 and sent.is_empty(), "editing caps at three without sending")
	check(wheel.heading.text.contains("3/3") and wheel.center_hint.text.contains("已满"), "full favorites explain removal")
	wheel.shortcuts[0].pressed.emit()
	wheel.manage.pressed.emit()
	wheel.favorites.clear()
	wheel._load_favorites()
	DirAccess.remove_absolute(wheel.favorite_path)
	check(not wheel.managing and wheel.favorites == [app.emotes[1], app.emotes[2]], "remove and reload favorites")
	for extent in [Vector2i(1280, 720), Vector2i(844, 390)]:
		root.size = extent
		await frame()
		chat.emote_button.pressed.emit()
		await frame()
		check(wheel.is_visible_in_tree() and Rect2(Vector2.ZERO, extent).encloses(wheel.get_global_rect()), "wheel fits %s" % extent)
		for c in wheel.get_children():
			if c is Button and c.visible:
				check(wheel.get_global_rect().encloses(c.get_global_rect()) and c.size.y >= 44, "touch: " + c.text)
		check(root.get_texture().get_image().save_png(out.path_join("wheel_%dx%d.png" % [extent.x, extent.y])) == OK, "save wheel")
		check(wheel.heading.text.contains("2/3") and wheel.spokes[1].get_node("Slot").text == "1" and wheel.shortcuts[0].get_node("Slot").text == "1", "favorite numbers follow removal")
		check(wheel.shortcuts[2].text.contains("收藏") and wheel.cooldown.text.contains("%.1f" % (app.CHAT_MIN_INTERVAL_MS / 1000.0)), "empty shortcut and shared interval preview")
		wheel.set_process(false)
		app._chat_last_sent_ms = Time.get_ticks_msec() - app.CHAT_MIN_INTERVAL_MS / 2
		wheel._process(0.0)
		check(wheel.recharge.ratio > 0 and wheel.recharge.ratio < 1 and wheel.spokes[0].disabled and wheel.phrases[0].disabled and wheel.shortcuts[0].disabled, "cooldown shows progress and locks send targets")
		var count := sent.size()
		wheel.shortcuts[0].pressed.emit()
		check(wheel.cooldown.text.contains("秒") and sent.size() == count, "shared throttle blocks favorite")
		await frame()
		check(root.get_texture().get_image().save_png(out.path_join("cooldown_%dx%d.png" % [extent.x, extent.y])) == OK, "save cooldown")
		wheel.shortcuts[2].pressed.emit()
		check(wheel.managing and not wheel.spokes[0].disabled and not wheel.shortcuts[0].disabled, "editing stays available during cooldown")
		wheel.manage.pressed.emit()
		app._chat_last_sent_ms = 0
		wheel._process(0.0)
		wheel.set_process(true)
		check(not wheel.shortcuts[0].disabled and wheel.recharge.ratio == 1, "ready restores shortcut")
		wheel.shortcuts[0].pressed.emit()
		check(wheel.cooldown.text.contains("可发送") and sent.back() == {"channel":"emote", "text":app.emotes[1]}, "favorite sends after cooldown")
		wheel.hide()
	var before: int = app.chat_messages.size()
	app._dispatch_frame(1014, 0, {"channel":"emote", "fromId":1, "text":"★ 赞"})
	check(world._bubbles.has(1) and app.chat_messages.size() == before, "echo bubble, not history")
	await frame()
	check(root.get_texture().get_image().save_png(out.path_join("bubble.png")) == OK, "save bubble")
	app._dispatch_frame(1014, 0, {"channel":"phrase", "slot":2, "text":"一起打首领！"})
	check(wheel.phrases[1].text == "一起打首领！" and app.quick_phrases[1] == wheel.phrases[1].text, "private slot ack")
	app.guild_id = 1
	app.party_members = [{"name":"星辰"}]
	for ch in ["party", "guild"]:
		app._chat_last_sent_ms = 0
		wheel._select(ch)
		wheel.phrases[1].pressed.emit()
		check(sent.back() == {"channel":ch, "text":"一起打首领！"}, "quick " + ch)
	app._chat_last_sent_ms = 0
	wheel._edit(0)
	wheel.editor.text = "出发"
	wheel.save.pressed.emit()
	check(sent.back() == {"channel":"phrase", "text":"出发", "slot":1}, "edit payload")
	for c in wheel.get_children():
		if c is Button and c.text == "你好":
			app._chat_last_sent_ms = 0
			c.pressed.emit()
	check(sent.back() == {"channel":"emote", "text":"你好"}, "emote request")
	print("emote_verify: %s (%d failures)" % ["PASS" if not failures else "FAIL", failures])
	quit(1 if failures else 0)
