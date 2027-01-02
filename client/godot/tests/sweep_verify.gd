extends SceneTree

var OUT := OS.get_environment("SWEEP_OUT") if OS.has_environment("SWEEP_OUT") else "user://sweep"
var failures := 0

func check(ok: bool, text: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + text)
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
	app.set_offline_rewards({"minutes":30,"gold":1200,"exp":600,"capped":false})
	world._hud._offline_popup.close_button.pressed.emit()
	var daily = world._hud.open_daily()
	daily.panel.get_node("Sweep").pressed.emit()
	var ui = daily.get_node("SweepUI")
	check(ui._unlock_hint("party").contains("组队") and ui._unlock_hint("devilsquare").contains("积分"), "activity-specific unlock hints")
	var rows := [
		{"kind":"bloodcastle","name":"血色城堡","percent":60,"clear":true,"left":2,"gold":1800,"exp":1800,"fee":100},
		{"kind":"devilsquare","name":"恶魔广场","percent":60,"clear":false,"left":2,"gold":0,"exp":0,"fee":100},
		{"kind":"party","name":"组队副本","percent":60,"clear":true,"left":0,"gold":2100,"exp":720,"fee":100},
		{"kind":"tower","name":"万魔塔","percent":50,"clear":true,"left":1,"gold":3150,"exp":1575,"fee":0}]
	app.season_pass = {"claimable":true}
	app.daily_state = {"claimable":true,"signed":false,"tasks":[{"count":1,"target":1,"claimed":false}]}
	app._dispatch_frame(1156, 1, {"rows":rows})
	check(not ui.claim.disabled and not ui.buttons[0].disabled and ui.buttons[1].disabled and ui.buttons[2].disabled and not ui.buttons[3].disabled, "daily, locked, capped and tower states")
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var bounds := Rect2(Vector2.ZERO, Vector2(dims))
		check(bounds.encloses(ui.panel.get_global_rect()), "panel fits " + str(dims))
		for b in ui.buttons + [ui.claim]:
			check(bounds.encloses(b.get_global_rect()) and b.get_global_rect().size.y >= 44, "touch target " + b.text)
		var img := root.get_texture().get_image()
		check(img.get_size() == dims and img.save_png(OUT + "/sweep_%dx%d.png" % [dims.x,dims.y]) == OK, "saved " + str(dims))
	app.season_pass = {}
	app.set_daily_state({})
	check(world._hud._red_dots.is_pending("daily") and not daily.panel.visible, "offline alone lights daily; state refresh keeps panel open")
	app._dispatch_frame(1156, 2, {"rows":rows,"claimed":true,"msg":"已领取 4 项"})
	check(ui.claim.disabled and not world._hud._red_dots.is_pending("daily") and ui.summary == "已领取 4 项", "successful reply clears offline dot and shows summary")
	ui.queue_free()
	await process_frame
	check(daily.panel.visible, "return to daily")
	print("sweep_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
