extends SceneTree

var failures := 0
var commands: Array = []
var messages: Array = []

func check(ok: bool, description: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", description])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var app := root.get_node("GameApp")
	app.offline = true
	app.inventory_command_requested.connect(func(cmd: int, payload: Dictionary) -> void: commands.append([cmd, payload]))
	app.toast.connect(func(message: String) -> void: messages.append(message))
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	var panel = hud._bag_panel
	var out := OS.get_environment("RECYCLE_OUT")
	for vp in [Vector2i(1280, 720), Vector2i(844, 390)]:
		root.size = vp
		app.inventory.apply_sync({"gold": 12560, "capacity": 48, "slots": [
			{"slot": 0, "tplId": 1, "count": 1}, {"slot": 1, "tplId": 2, "count": 1, "lvl": 7},
			{"slot": 2, "tplId": 3, "count": 1, "exc": ["atk"]}, {"slot": 3, "tplId": 204, "count": 1},
			{"slot": 4, "tplId": 101, "count": 9}, {"slot": 47, "tplId": 1, "count": 1, "lvl": 6}],
			"equip": [{"slot": "weapon", "tplId": 1}]})
		hud.open_panel("bag")
		await process_frame
		check(panel.recycle_preview(false) == {"count": 2, "gold": 80, "exp": 8, "free_before": 42, "free_after": 44}, "white only, all pages")
		check(panel.recycle_preview(true) == {"count": 3, "gold": 155, "exp": 16, "free_before": 42, "free_after": 45}, "include blue, not jewels/excellent/worn")
		check(panel.recycle_button.visible and not panel.recycle_button.get_global_rect().intersects(panel.expand_button.get_global_rect()), "separate footer buttons")
		app.recycle_include_blue = vp.x == 1280
		panel.recycle_button.pressed.emit()
		await process_frame
		var dialog: ConfirmationDialog = panel.confirm
		check(dialog.visible and Rect2i(Vector2i.ZERO, vp).encloses(Rect2i(dialog.position, dialog.size)), "confirmation fits %s" % vp)
		if not out.is_empty() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png(out.path_join("recycle_scope_%dx%d.png" % [vp.x, vp.y])) == OK, "screenshot")
		dialog.hide()
		dialog.confirmed.emit()
		check(commands.back() == [1105, {"quality": "white_blue" if app.recycle_include_blue else "white"}], "confirmed filter")
		app._on_frame(1106, 1, {"ok": true, "count": 1, "gold": 40, "exp": 1})
		check(messages.back() == "已回收 1 件 · 金币 +40 · 经验 +1", "server result replaces estimate")
		check(app.inventory.bag.size() == 6 and app.inventory.gold == 12560, "wait for authoritative inventory")
		hud.close_panel()
	hud.queue_free()
	await process_frame
	print("bag_recycle_verify: %d failures" % failures)
	quit(1 if failures else 0)
