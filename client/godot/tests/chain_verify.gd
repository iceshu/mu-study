extends SceneTree

var failures := 0

func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func settle() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw

func run() -> void:
	var out := OS.get_environment("CHAIN_OUT")
	if out.is_empty():
		out = "user://chain/"
	DirAccess.make_dir_recursive_absolute(out)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.map_id = "lorencia"
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await settle()
	var daily = world._hud.open_daily()
	await settle()
	daily.panel.get_node("Chain").pressed.emit()
	var ui = daily.get_node("ChainUI")
	var rings := []
	var kinds := ["kill","recycle","kill","enhance","kill","event","recycle","kill","enhance","kill"]
	for i in 10:
		rings.append({"kind":kinds[i],"target":[5,1,10,1,15,1,2,20,2,30][i],"gold":500+i*150,"exp":50+i*15})
	var data := {"date":"2026-12-30","rings":rings,"gold":18650,"done":4,"count":9,"skipped":0,"bonus":8000,"skip":3000}
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		app._dispatch_frame(1217, 1, data.duplicate(true))
		await settle()
		check(ui.visible and not daily.panel.visible and ui.claim.disabled and not ui.skip.disabled, "daily entry and progress gates")
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()) and ui.claim.get_global_rect().size.y >= 44, "bounds and touch")
		var image := root.get_texture().get_image()
		check(image.get_size() == dims and image.save_png(out.path_join("chain-%dx%d.png" % [dims.x,dims.y])) == OK, "screenshot")
		ui.skip.pressed.emit()
		check(ui.confirming and not ui.claim.disabled, "fee confirmation")
		ui.claim.pressed.emit()
		check(not ui.confirming and ui.claim.disabled, "cancel")
		var ready_data := data.duplicate(true)
		ready_data.count = 15
		app._dispatch_frame(1217, 2, ready_data)
		check(not ui.claim.disabled and ui.skip.disabled, "ready")
		ready_data.done = 10
		app._dispatch_frame(1217, 3, ready_data)
		check(not ui.skip.visible and not ui.claim.visible, "finished")
	ui.queue_free()
	await settle()
	check(daily.panel.visible, "back to daily")
	print("chain_verify ", "PASS" if failures == 0 else "FAIL")
	quit(int(failures > 0))
