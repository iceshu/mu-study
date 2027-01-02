extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/wheel3-g318/after"
var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + label)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func capture(tag: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	check(img.get_size() == root.size and img.save_png(OUT + "/%s_%dx%d.png" % [tag, root.size.x, root.size.y]) == OK, "saved " + tag + str(root.size))

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_name = "Preview"
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	world._hud._ensure_hud_phase2()
	var daily = world._hud.open_daily()
	daily.panel.get_node("Wheel").pressed.emit()
	var ui = daily.get_node("WheelUI")
	check(ui.spin.disabled and not daily.panel.visible, "offline, daily entry")
	var prizes := []
	for i in 8:
		prizes.append({"gold":[30000,0,2000,0,8000,0,1000,0][i],"exp":[0,3000,0,8000,0,5000,0,20000][i],"weight":[1,22,20,10,6,18,20,3][i],"jackpot":i==0})
	var state := {"rules":{"prizes":prizes,"fee":5000,"limit":6,"pity":20},"used":0,"misses":14,"gold":56000,"winner":-1,"history":[]}
	app._dispatch_frame(1230, 1, state.duplicate(true))
	check(not ui.spin.disabled and ui.spin.text.contains("免费"), "free")
	check(ui._odds(prizes[0], 100) == "1%" and ui._odds(prizes[1], 100) == "22%", "weighted odds")
	check(ui._jackpot_preview().contains("金币 +30000") and ui._jackpot_preview().ends_with("1%"), "configured jackpot preview")
	check(ui._pity_hint().contains("今日第 6 转"), "guarantee on final daily spin")
	ui.history.pressed.emit()
	check(ui.showing_history and ui.spin.disabled and not ui.spin.visible, "empty history cannot spin")
	root.size = Vector2i(844,390)
	await capture("empty")
	ui.history.pressed.emit()
	var sizes := [Vector2i(1280,720), Vector2i(844,390)]
	for dims in sizes:
		root.size = dims
		await capture("wheel")
		var bounds := Rect2(Vector2.ZERO, Vector2(dims))
		check(bounds.encloses(ui.panel.get_global_rect()) and ui.spin.get_global_rect().size.y >= 44, "fits " + str(dims))
		ui.spin.pressed.emit()
		check(ui.spin.disabled and ui.winner == -1, "offline no reward")
		state.used += 1
		state.winner = 3 if state.used == 1 else 0
		state.misses = 15 if state.used == 1 else 0
		app._dispatch_frame(1230, 2, state.duplicate(true))
		check(ui.spin.disabled and ui.busy, "locked during spin")
		await ui.motion.finished
		check(ui.winner == state.winner and ui.spin.text.contains("5000"), "server landing and price")
	check(ui.message.contains("大奖"), "jackpot")
	state.winner = -1
	state.misses = 19
	for i in 5:
		var p: Dictionary = prizes[i]
		state.history.append({"day":"2026-01-02" if i < 2 else "2026-01-01", "spin":[2,1,6,5,4][i], "fee":0 if i == 1 else 5000, "gold":p.gold, "exp":p.exp, "jackpot":p.jackpot, "pity":i == 0})
	state.gold = 0
	app._dispatch_frame(1230, 3, state.duplicate(true))
	check(ui.spin.disabled, "insufficient funds")
	check(ui._odds(prizes[0], 100) == "100%" and ui._odds(prizes[1], 100) == "0%", "guaranteed odds")
	check(ui._jackpot_preview().ends_with("100%") and ui._pity_hint().contains("仅出大奖"), "guaranteed preview")
	state.gold = 56000
	state.history[0].gold = 1000
	state.history[0].jackpot = false
	state.history[0].pity = false
	app._dispatch_frame(1230, 4, state.duplicate(true))
	for dims in sizes:
		root.size = dims
		await capture("pity")
	state.misses = 0
	state.history[0].gold = 30000
	state.history[0].jackpot = true
	state.history[0].pity = true
	app._dispatch_frame(1230, 5, state.duplicate(true))
	check(ui._pity_hint().contains("再转 16 次"), "carry over after four misses today")
	var totals: String = ui._history_summary(ui.state.history)
	check(totals.contains("+20000") and totals.contains("+11000"), "history net gold and exp across days")
	check(ui._history_summary([state.history[3]]).contains("-5000"), "paid exp spin deducts gold")
	await capture("carry")
	ui.history.pressed.emit()
	check(ui.showing_history and ui.state.history.size() == 5 and ui.state.history[0].pity, "server history")
	for dims in sizes:
		root.size = dims
		await capture("history")
	ui.history.pressed.emit()
	check(ui.spin.visible and not ui.spin.disabled and ui._odds(prizes[0], 100) == "1%", "back and reset")
	state.used = 6
	app._dispatch_frame(1230, 4, state)
	check(ui.spin.disabled and ui._pity_hint().contains("明日"), "daily cap")
	ui.queue_free()
	await process_frame
	check(daily.panel.visible, "return to daily")
	print("wheel_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
