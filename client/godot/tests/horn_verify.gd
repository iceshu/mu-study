extends SceneTree

var failures := 0
var sent := []
const OUT := "/home/hatch/workspace/mu-game-work/horn-g26/after/"

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	print("PASS: " if ok else "FAIL: ", label)
	if not ok:
		failures += 1

func settle() -> void:
	for i in 4:
		await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "星夜"
	app.map_id = "lorencia"
	app.inventory_command_requested.connect(func(cmd, payload): sent.append([cmd, payload]))
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await settle()
	world._hud._ensure_hud_phase2()
	var chat = world._hud.get_node("ChatBox")
	chat.set_expanded(true)
	chat._input.text = "广场集合"
	chat._horn.pressed.emit()
	check(sent.back() == [1013, {"channel":"horn", "text":"广场集合"}], "horn action sends 1013")
	var banner = chat._banner
	banner.set_process(false)
	app.apply_chat_msg({"channel":"world", "horn":true, "fromName":"月影", "text":"冰风谷组队，广场喷泉旁集合！"})
	app.apply_sys_notice({"kind":"announcement", "text":"欢迎来到勇者大陆，祝旅途愉快！"})
	app.apply_sys_notice({"kind":"gm", "text":"双倍经验活动将在 20:00 开启！"})
	check(banner.current == "horn" and banner.pending.size() == 2 and banner.pending.front().kind == "gm", "single banner, GM priority")
	check(chat._list.get_children().any(func(line): return line.get_parsed_text().contains("喇叭  月影")), "world highlight")
	for size in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = size
		for panel in [false, true]:
			if panel:
				chat.find_child("Announcements", true, false).pressed.emit()
			else:
				chat._show_history(false)
			await settle()
			var bounds := Rect2(Vector2.ZERO, Vector2(size))
			check(banner.is_visible_in_tree() and bounds.encloses(chat._panel.get_global_rect()) and bounds.encloses(banner.get_global_rect()) and not banner.get_global_rect().intersects(chat._panel.get_global_rect()), "bounds %s panel=%s" % [size,panel])
			if panel:
				check(chat._history.visible and chat._list.get_child_count() == 3, "history shows all announcements")
			if DisplayServer.get_name() != "headless":
				check(root.get_texture().get_image().save_png(OUT + "%dx%d_%s.png" % [size.x,size.y,"history" if panel else "horn"]) == OK, "capture")
	banner._process(100)
	check(banner.current == "gm" and banner.pending.size() == 1, "advance queue")
	app._clear_chat_state()
	check(not banner.visible and banner.pending.is_empty() and app.announcement_history.is_empty(), "session reset")
	print("horn_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(int(failures > 0))
