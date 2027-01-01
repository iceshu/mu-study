extends SceneTree
var failures := 0
var out := OS.get_environment("DUNGEON_OUT")

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "苍穹"
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50,55)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	world._hud._ensure_hud_phase2()
	var roster = world._hud.get_node("PartyRoster")
	roster.set_open(true)
	roster.find_child("PartyDungeonButton", true, false).pressed.emit()
	check(not roster.visible, "party entry")
	var ui = app.dungeon_ui
	var data := {"phase":"check", "check":9, "checkLeft":43, "affix":{"name":"坚壁","hp":15,"attack":0,"reward":10}, "free":1, "fee":0, "leader":true, "waves":4, "seconds":300, "members":[]}
	for i in 5:
		data.members.append({"class":[1,2,3,7,6][i], "name":["苍穹", "寒霜之刃", "星夜", "流火", "银月"][i], "level":87-i*3, "leader":i==0, "ready":i in [1,3,4]})
	app._on_frame(1122, 0, data)
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		check(ui.visible and Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()), "panel fits %s" % dims)
		check(ui.primary.size.y >= 44 and not ui.primary.disabled and ui.action == "start", "leader start")
		if not out.is_empty():
			check(root.get_texture().get_image().save_png(out.path_join("panel-%dx%d.png" % [dims.x,dims.y])) == OK, "screenshot")
	check(ui.check_left > 0 and ui.check_left <= 43, "server check countdown")
	data.leader = false
	data.fee = 5000
	app._on_frame(1122, 0, data)
	check(ui.action == "confirm" and ui.primary.text.contains("5000"), "member fee consent")
	app._on_frame(1122, 0, {"phase":"run", "wave":2, "waves":4, "seconds":108, "remaining":3, "dead":true})
	await process_frame
	check(ui.visible and ui.action == "leave" and not ui.shade.visible, "spectate HUD")
	app._on_frame(1122, 0, {"phase":"result", "msg":"通关 · 经验 +1200 · 金币 +3500 · 祝福宝石 ×1"})
	await process_frame
	check(ui.visible and not ui.primary.visible and ui.close.visible, "result")
	ui.close.pressed.emit()
	check(not ui.visible, "dismiss")
	app._on_frame(1122, 0, {"phase":"result", "raid":true, "msg":"队伍覆灭", "regroup":true})
	check(ui.action == "regroup" and ui.primary.visible and ui.result_timer.is_stopped(), "wipe recovery persists")
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		check(ui.panel.get_global_rect().encloses(ui.primary.get_global_rect()), "regroup fits %s" % dims)
		if not out.is_empty():
			check(root.get_texture().get_image().save_png(out.path_join("wipe-%dx%d.png" % [dims.x,dims.y])) == OK, "wipe screenshot")
	ui.primary.pressed.emit()
	check(app.lfg_ui.visible and app.lfg_ui.activity == "团队副本", "disbanded raid returns to matching tab")
	world.queue_free()
	await process_frame
	print("party_dungeon_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
