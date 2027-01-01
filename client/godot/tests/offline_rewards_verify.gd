extends SceneTree

var sent := []
var failed := false

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	failed = failed or not ok

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "Preview"
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50, 55)
	app.inventory_command_requested.connect(func(cmd, payload): sent.append([cmd, payload]))
	var out := OS.get_environment("OFFLINE_SCREENSHOTS")
	for vp in [Vector2i(1280, 720), Vector2i(844, 390)]:
		root.size = vp
		var summary := {"minutes": 720, "exp": 161280, "gold": 158400, "capped": true}
		app._dispatch_frame(1107, 0, summary)
		var world = load("res://scenes/map.tscn").instantiate()
		root.add_child(world)
		for i in 6: await process_frame
		var hud = world._hud
		var popup = hud.get_node("OfflineRewards")
		check(popup.visible and not hud._offline_entry.visible, "login popup")
		if not out.is_empty():
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			check(img.get_size() == vp and img.save_png(out.path_join("offline_%dx%d.png" % [vp.x, vp.y])) == OK, "capture")
		popup.resume.pressed.emit()
		check(world._adventure.enabled and not popup.visible and not app.offline_rewards.is_empty(), "resume without claiming")
		world._adventure.set_enabled(false)
		hud._offline_entry.pressed.emit()
		popup.close_button.pressed.emit()
		check(not popup.visible and hud._offline_entry.visible, "dismiss keeps HUD entry")
		hud._offline_entry.pressed.emit()
		check(popup.visible, "reopen")
		popup.claim.pressed.emit()
		check(sent.pop_back() == [1108, {}], "server claim only")
		app._dispatch_frame(1109, 1, {"ok": false, "msg": "retry"})
		check(popup.visible, "failed claim stays open")
		app._dispatch_frame(1109, 2, {"ok": true})
		check(not popup.visible and not hud._offline_entry.visible and app.offline_rewards.is_empty(), "clear on success")
		world.queue_free()
		await process_frame
	quit(1 if failed else 0)
