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
		if cmd == 1202: sent.append(payload))
	var roster = root.find_child("PartyRoster", true, false)
	roster.set_open(true)
	roster.find_child("PartyFinderButton", true, false).pressed.emit()
	check(ui.visible and sent.back().action == "view", "roster opens board")
	var sample := {"ok":true, "activities":["野外练级", "组队副本", "世界首领", "材料收集", "团队副本"], "capacity":8, "rows":[]}
	for i in range(4):
		sample.rows.append({"id":101+i, "class":[1,2,3,7][i], "activity":"组队副本", "level":[55,72,61,34][i], "minLevel":[35,60,40,20][i], "name":["星河剑士", "霜月", "黎明守望者", "孤城"][i], "count":[3,2,4,1][i], "seconds":268-i*41, "mine":false})
	app._frame_handlers[1203].call(1203, 0, sample)
	ui.tabs.get_child(1).pressed.emit()
	ui.level.value = 30
	await create_timer(2.5).timeout
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		await frame()
		await frame()
		var rect: Rect2 = ui.panel.get_global_rect()
		check(Rect2(Vector2.ZERO, Vector2(dims)).encloses(rect) and rect.encloses(ui.cancel.get_global_rect()), "board and footer fit %s" % dims)
		check(ui.rows.get_child_count() == 4 and ui.rows.get_child(1).get_child(0).get_child(-1).disabled, "filter and minimum level")
		var image := root.get_texture().get_image()
		check(image.get_size() == dims and image.save_png(out + "/lfg_%dx%d.png" % [dims.x,dims.y]) == OK, "saved %s" % dims)
	ui.filter.pressed.emit()
	check(ui.rows.get_child_count() == 3, "eligible only")
	ui.filter.pressed.emit()
	check(ui.rows.get_child_count() == 1, "eligible and similar level")
	ui.filter.pressed.emit()
	ui.post.pressed.emit()
	check(sent.back().action == "post" and sent.back().minLevel == 30 and sent.back().activity == "组队副本", "post payload")
	ui.queue.pressed.emit()
	check(sent.back().action == "queue", "queue payload")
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
	print("lfg_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
