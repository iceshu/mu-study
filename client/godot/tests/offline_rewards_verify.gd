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
		var summary := {"minutes": 720, "exp": 161280, "gold": 158400, "capped": true, "sessionMinutes": 720}
		app._dispatch_frame(1107, 0, summary)
		var world = load("res://scenes/map.tscn").instantiate()
		root.add_child(world)
		for i in 6: await process_frame
		var hud = world._hud
		var popup = hud.get_node("OfflineRewards")
		check(popup.visible and not hud._offline_entry.visible, "login popup")
		check(popup.get_rect().encloses(popup.claim.get_rect()) and not popup.resume.get_rect().intersects(popup.claim.get_rect()), "claim fits beside resume")
		check(popup._estimate(161280, 720, 60) == 13440 and popup._estimate(2200, 10, popup.CAP_MINUTES) == 158400, "hourly and full interval estimates")
		check(popup._cap_hint(summary).contains("封顶"), "banked cap flagged")
		var accumulated := {"minutes": 900, "exp": 201600, "gold": 198000, "capped": false}
		check(popup._cap_hint(accumulated).contains("多次可累计") and popup._estimate(accumulated.exp, accumulated.minutes, popup.CAP_MINUTES) == 161280, "multiple logins do not imply a capped session")
		check(popup._session_hint(720).contains("已满") and popup._session_hint(719).contains("还差 0 小时 01 分"), "cap boundary")
		check(popup._session_hint(0).contains("未新增") and not popup._session_hint(-1).contains("还差"), "reconnect and legacy summaries")
		if not out.is_empty():
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			check(img.get_size() == vp and img.save_png(out.path_join("offline_%dx%d.png" % [vp.x, vp.y])) == OK, "capture")
		var mixed := {"minutes": 905, "exp": 202720, "gold": 199100, "capped": true, "sessionMinutes": 185}
		app._dispatch_frame(1107, 0, mixed)
		popup.queue_redraw()
		check(popup._session_hint(app.offline_rewards.sessionMinutes).contains("还差 8 小时 55 分"), "previous cap does not fill latest interval")
		if not out.is_empty():
			await RenderingServer.frame_post_draw
			var partial := root.get_texture().get_image()
			check(partial.get_size() == vp and partial.save_png(out.path_join("offline_partial_%dx%d.png" % [vp.x, vp.y])) == OK, "partial capture")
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
