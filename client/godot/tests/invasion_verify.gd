extends SceneTree

var failures := 0

func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "Preview"
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50,55)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var hud = world._hud
	hud._ensure_hud_phase2()
	var banner = hud._invasion
	check(not banner.visible, "idle hidden")
	var out := OS.get_environment("INVASION_OUT")
	var state := {"active":true,"wave":3,"waves":4,"seconds":210,"x":50,"y":74,"left":9,"total":24,"points":2720,"mine":685}
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		app._on_frame(1187,0,state)
		for frame in 5: await process_frame
		await RenderingServer.frame_post_draw
		check(banner.visible and Rect2(Vector2.ZERO,Vector2(dims)).encloses(banner.get_global_rect()),"visible within %s" % dims)
		check(not banner.get_global_rect().intersects(hud._vitals_block_rect(Vector2(dims))), "vitals remain clear")
		check(app.invasion.wave == state.wave and app.invasion.mine == 685, "server snapshot")
		if out:
			var filename := "invasion-%dx%d.png" % [dims.x,dims.y]
			check(root.get_texture().get_image().save_png(out.path_join(filename)) == OK, filename)
		state = state.duplicate()
		state.merge({"wave":4,"total":25,"left":4,"seconds":98,"points":5660},true)
	hud.open_bag()
	check(not banner.visible, "bag hides banner")
	app._on_frame(1187,0,{"active":false})
	check(app.invasion.is_empty() and not banner.visible, "settlement clears state")
	quit(1 if failures else 0)
