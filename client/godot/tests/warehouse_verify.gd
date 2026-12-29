extends SceneTree

var failures := 0

func check(ok: bool, text: String) -> void:
	print("PASS: " if ok else "FAIL: ", text)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func items(ids: Array) -> Array:
	var result := []
	for id in ids:
		var slot := result.size()
		result.append({"slot": slot, "tplId": id, "count": 1 if id < 100 else slot + 2, "lvl": 0 if id >= 100 else slot % 10})
	return result

func run() -> void:
	var out := OS.get_environment("WAREHOUSE_OUT")
	var app = root.get_node("GameApp")
	app.offline = true
	var sent := []
	app.inventory_command_requested.connect(func(cmd, payload): sent.append([cmd, payload]))
	var ui = load("res://scripts/ui/vault_ui.gd").new()
	root.add_child(ui)
	ui.open_vault(2)
	app.inventory.apply_sync({"capacity": 48, "gold": 382650, "slots": items([101,102,201,202,203,204,205,401,1,6,11,16,21,26,31,36,402,403,411]), "equip": []})
	var cells := items([3,8,13,18,23,28,33,40,4,9,14,19,24,30,34,41,101,102,201,202,203,204,205,401,411,412,413])
	cells.append({"slot": 59, "tplId": 2, "count": 1})
	var sync := {"ok": true, "capacity": 60, "maximum": 120, "gold": 1250000, "expandStep": 20, "expandCost": 100000, "slots": cells}
	app._dispatch_frame(1076, 0, sync)
	ui.amount.text = "50000"
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		root.content_scale_size = dims
		for i in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		check(ui.panel.get_global_rect().encloses(ui.expand.get_global_rect()), "expand fits %s" % dims)
		check(ui.panel.get_global_rect().encloses(ui.message.get_global_rect()), "footer fits %s" % dims)
		check(ui.vault_buttons[0].size.x >= 44 and ui.vault_buttons[0].size.y >= 44, "touch targets %s" % ui.vault_buttons[0].size)
		if not out.is_empty():
			check(root.get_texture().get_image().save_png(out + "/warehouse_%dx%d.png" % [dims.x,dims.y]) == OK, "screenshot")
	for b in ui.actions:
		b.pressed.emit()
	for i in 3:
		var expected := {"npcId": 2, "action": ["deposit", "withdraw", "expand"][i], "amount": 50000 if i < 2 else 0}
		check(sent[i+1] == [1143, expected], str(expected))
	sync.capacity = 120
	cells.append({"slot":119, "tplId":101, "count":2})
	app._dispatch_frame(1076,0,sync)
	check(ui.expand.disabled and ui.vault_buttons.size() == 120 and not ui.vault_buttons[119].disabled, "max capacity and high slots")
	ui.search.text = "治疗药水"
	ui.search.text_changed.emit(ui.search.text)
	check(not ui.vault_buttons[0].visible and ui.vault_buttons[119].visible and ui.bag_buttons[0].visible, "filter both grids")
	ui.vault_buttons[119].pressed.emit()
	check(sent.back() == [1075, {"npcId":2, "slot":119}], "search preserves slot identity")
	ui.queue_free()
	await process_frame
	print("warehouse_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
