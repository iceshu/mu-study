extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/wheel-g88/after"
var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + label)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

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
	var state := {"rules":{"prizes":prizes,"fee":5000,"limit":6,"pity":20},"used":0,"misses":14,"gold":56000,"winner":-1}
	app._dispatch_frame(1230, 1, state.duplicate(true))
	check(not ui.spin.disabled and ui.spin.text.contains("免费"), "free")
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var bounds := Rect2(Vector2.ZERO, Vector2(dims))
		check(bounds.encloses(ui.panel.get_global_rect()) and ui.spin.get_global_rect().size.y >= 44, "fits " + str(dims))
		var img := root.get_texture().get_image()
		check(img.get_size() == dims and img.save_png(OUT + "/wheel_%dx%d.png" % [dims.x,dims.y]) == OK, "saved " + str(dims))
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
	state.gold = 0
	app._dispatch_frame(1230, 3, state.duplicate(true))
	check(ui.spin.disabled, "insufficient funds")
	state.gold = 56000
	state.used = 6
	app._dispatch_frame(1230, 4, state)
	check(ui.spin.disabled, "daily cap")
	ui.queue_free()
	await process_frame
	check(daily.panel.visible, "return to daily")
	print("wheel_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
