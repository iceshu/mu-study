extends SceneTree

var failures := 0
var sent: Array = []

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func frame() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw

func run() -> void:
	var out := OS.get_environment("LFG_OUT")
	if out.is_empty(): out = "user://lfg"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.level = 48
	app.my_entity_id = 1
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50,55)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	world._hud._ensure_hud_phase2()
	await frame()
	var ui = app.lfg_ui
	app.inventory_command_requested.connect(func(cmd, payload):
		if cmd in [1202, 1339]: sent.append(payload))
	var roster = root.find_child("PartyRoster", true, false)
	roster.set_open(true)
	roster.find_child("PartyFinderButton", true, false).pressed.emit()
	check(ui.visible and sent.back().action == "view", "roster opens board")
	var sample := {"ok":true, "activities":["野外练级", "组队副本", "世界首领", "材料收集", "团队副本"], "capacity":8, "rows":[]}
	for i in range(4):
		sample.rows.append({"id":101+i, "class":[1,2,3,7][i], "activity":"组队副本", "capacity":5, "level":[55,72,61,34][i], "minLevel":[35,60,40,20][i], "name":["星河剑士", "霜月", "黎明守望者", "孤城"][i], "count":[3,2,4,1][i], "seconds":268-i*41, "mine":false})
	sample.role = "tank"
	sample.rows[0].need = "tank"
	sample.rows[2].need = "healer"
	app._frame_handlers[1203].call(1203, 0, sample)
	ui.tabs.get_child(1).pressed.emit()
	ui.level.value = 30
	ui.role_button.pressed.emit()
	ui.role_button.pressed.emit()
	check(ui.rows.get_child(2).get_child(0).get_child(-1).disabled, "role mismatch blocked")
	await create_timer(2.5).timeout
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		await frame()
		await frame()
		var rect: Rect2 = ui.panel.get_global_rect()
		check(Rect2(Vector2.ZERO, Vector2(dims)).encloses(rect) and rect.encloses(ui.cancel.get_global_rect()), "board and footer fit %s" % dims)
		check(rect.encloses(ui.role_button.get_global_rect()) and ui.role_button.size.y >= 44 and ui.role_button.text.contains("治疗"), "role selector fits")
		check(ui.rows.get_child_count() == 4 and ui.rows.get_child(1).get_child(0).get_child(-1).disabled, "filter and minimum level")
		var image := root.get_texture().get_image()
		check(image.get_size() == dims and image.save_png(out + "/lfg_%dx%d.png" % [dims.x,dims.y]) == OK, "saved %s" % dims)
	ui.filter.pressed.emit()
	check(ui.rows.get_child_count() == 3, "eligible only")
	ui.filter.pressed.emit()
	check(ui.rows.get_child_count() == 1, "eligible and similar level")
	ui.filter.pressed.emit()
	ui.post.pressed.emit()
	check(sent.back().action == "post" and sent.back().need == "healer" and sent.back().minLevel == 30 and sent.back().activity == "组队副本", "post payload")
	ui.queue.pressed.emit()
	check(sent.back().action == "queue" and sent.back().need == "" and sent.back().direct, "opt-in auto-match payload")
	sample.queue = "组队副本"
	sample.seconds = 120
	ui.apply_state(sample)
	check(not ui.cancel.disabled and "120" in ui.status.text, "queue state")
	ui.cancel.pressed.emit()
	check(sent.back().action == "cancel", "cancel payload")
	ui.rows.get_child(0).get_child(0).get_child(-1).pressed.emit()
	check(sent.back().action == "join" and sent.back().id == 101, "join listing")
	app.apply_party_invite({"fromId":42,"fromName":"星河剑士"})
	check(not ui.visible and app.party_ui.visible, "invite confirmation takes focus")
	app.party_incoming = {}
	app.party_invite_changed.emit()
	app.my_account_id = 1
	app._dispatch_frame(1141, 0, {"rows":[], "onlineFriend":"星河"})
	check("星河 上线了" in app.chat_messages.back().text, "online friend in chat")
	app.apply_party_sync({"leaderId":1,"lootMode":"round","members":[{"accountId":1,"name":"月影","hp":70,"maxHp":100,"class":2,"level":48}, {"accountId":2,"name":"星河","hp":90,"maxHp":100,"class":1,"level":52}]})
	roster._loot.get_child(2).pressed.emit()
	check(sent.back().mode == "roll", "leader requests loot mode")
	app.apply_party_sync({"leaderId":1, "lootMode":"roll", "members":app.party_members})
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		await frame()
		app._dispatch_frame(1340, 0, {"dropId":88,"tplId":201,"count":1,"level":0,"seconds":15})
		await frame()
		await frame()
		check(app.party_loot.visible and app.loot_mode == "roll", "server opens ballot")
		check(root.get_texture().get_image().save_png(out + "/loot_%dx%d.png" % [dims.x,dims.y]) == OK, "loot screenshot")
		app.party_loot.actions.get_child(0).pressed.emit()
		check(sent.back().choice == "need" and sent.back().dropId == 88, "vote by drop")
		app._dispatch_frame(1340, 0, {"closed":88,"msg":"需求 · 星河获得祝福宝石"})
		check(not app.party_loot.visible, "server closes ballot")
	print("lfg_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
