extends SceneTree

const OUT := "/home/hatch/workspace/mu-game-work/minigame-g99/after"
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
	daily.panel.get_node("Dice").pressed.emit()
	var ui = daily.get_node("DiceUI")
	check(ui.roll.disabled, "offline")
	var s := {"day":"2026-04-02", "daily":10, "played":0, "bonus":20, "wagers":[100,500,1000], "gold":500, "streak":0}
	app._dispatch_frame(1242, 1, s)
	check(not ui.roll.disabled, "ready")
	ui.bets[2].pressed.emit()
	check(ui.roll.disabled, "insufficient gold")
	ui.bets[1].pressed.emit()
	check(not ui.roll.disabled and ui.roll.text.contains("500"), "wager selection")
	s.merge({"played":4,"gold":12600,"streak":3,"mine":6,"npc":3,"delta":600}, true)
	app._dispatch_frame(1242, 2, s)
	check(ui.result.text.contains("+600"), "server result")
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var bounds := Rect2(Vector2.ZERO, Vector2(dims))
		check(bounds.encloses(ui.panel.get_global_rect()), "panel fits " + str(dims))
		for c in ui.panel.get_children():
			check(ui.panel.get_global_rect().encloses(c.get_global_rect()) and (not c is Button or c.get_global_rect().size.y >= 44), c.text)
		var img := root.get_texture().get_image()
		check(img.get_size() == dims and img.save_png(OUT + "/dice_%dx%d.png" % [dims.x,dims.y]) == OK, "saved " + str(dims))
	s.played = 10
	app._dispatch_frame(1242, 3, s)
	check(ui.roll.disabled, "daily cap")
	ui.queue_free()
	await process_frame
	check(daily.panel.visible, "return to daily")
	print("dice_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
