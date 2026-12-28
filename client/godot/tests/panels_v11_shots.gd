extends SceneTree
## Offline panel comparisons. Optionally override the runner's output directory after --.
var output_dir: String
var app
var hud
var chat
var suffix: String
var stick
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		var logs := OS.get_environment("GODOT_TEST_LOG_DIR")
		if logs.is_empty():
			logs = OS.get_user_data_dir()
		output_dir = logs.path_join("panels_v11_shots")
	else:
		output_dir = args[0]
	var err := DirAccess.make_dir_recursive_absolute(output_dir)
	if err != OK:
		push_error("Cannot create %s: %s" % [output_dir, error_string(err)])
		quit(1)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 720)
	app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_account_id = 1
	app.my_pos = Vector2i(50, 55)
	app.hp = 820
	app.max_hp = 900
	app.mp = 340
	app.max_mp = 500
	app.level = 17
	app.my_class = 1
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	hud = world._hud
	stick = world.get_node("UI/VirtualStick")
	chat = hud.get_node("ChatBox")
	app.quest_state.apply_sync({"quests": [{"id": 1, "kills": [{"tplId": 1, "count": 3}], "done": false}]})
	app.quest_state.set_npc_quests([1, 2, 3])
	app.apply_chat_msg({"fromId": 2, "fromName": "星辰", "channel": "world", "text": "南门集合，一起做任务！"})
	app.apply_chat_msg({"fromId": 3, "fromName": "月影", "channel": "world", "text": "我在喷泉旁边，马上到。"})
	for resolution in [Vector2i(1280, 720), Vector2i(844, 390)]:
		root.size = resolution
		root.content_scale_size = resolution
		suffix = "_%dx%d.png" % [resolution.x, resolution.y]
		await process_frame
		chat.set_expanded(true)
		await shot("chat")
		chat.set_expanded(false)
		app.apply_party_sync({"leaderId": 1, "members": [
			{"accountId": 1, "name": "夜风", "hp": 820, "maxHp": 900, "mapId": "lorencia"},
			{"accountId": 2, "name": "勇者·星辰", "hp": 350, "maxHp": 720, "mapId": "noria"}]})
		await shot("party")
		chat.set_expanded(true)
		await shot("together")
		chat.set_expanded(false)
		app.apply_party_sync({"leaderId": 0, "members": []})
		hud._tracker_party_btn.pressed.emit()
		await shot("empty")
		hud.get_node("PartyRoster").set_open(false)
		var quest = load("res://scripts/ui/quest_ui.gd").new()
		hud.add_child(quest)
		quest.open_quest(1)
		await shot("quest")
		quest.queue_free()
		await process_frame
		hud.open_menu()
		await create_timer(0.3).timeout
		await shot("menu")
		var settings = hud.open_settings()
		await create_timer(0.3).timeout
		for i in range(4):
			settings.show_tab(i)
			await shot("settings%d" % i)
		settings.close()
		await process_frame
	print("panels_v11_shots: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(int(failures > 0))

func shot(label: String) -> void:
	for i in range(4): await process_frame
	await RenderingServer.frame_post_draw
	if label == "together":
		var bounds: Array[Rect2] = [stick.default_stick_rect(), hud._skill_cluster_rect(hud._vp())]
		for c in [hud.quest_log_button, hud._tracker_party_btn, hud._tracker_toggle_btn, hud.quest_tracker, hud.get_node("PartyRoster/PartyRosterPanel"), chat._panel]:
			var rect: Rect2 = c.get_global_rect()
			print(c.name, " ", rect)
			if not c.is_visible_in_tree() or not hud._safe_rect().encloses(rect): failures += 1
			for other in bounds:
				if rect.intersects(other):
					push_error("%s overlaps %s" % [c.name, other])
					failures += 1
			bounds.append(rect)
	var path := output_dir.path_join(label + suffix)
	var err := root.get_texture().get_image().save_png(path)
	if err != OK: failures += 1
	print(path, " ", error_string(err))
