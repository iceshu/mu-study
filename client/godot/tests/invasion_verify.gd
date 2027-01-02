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
	var state := {"active":true,"x":50,"y":74,"points":8920,"mine":685,
		"waves":6,"wave":5,"stage":1,"stages":2,"boss":"冰后","total":26,"left":1,
		"goal":26,"minimum":50,"reward":"灵魂宝石","count":4,"bonus":2,"seconds":141}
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
		state.merge({"wave":6,"stage":2,"boss":"暗黑魔王","total":27,"goal":27,"reward":"玛雅之石","seconds":98,"points":20920},true)
	hud.open_bag()
	check(not banner.visible, "bag hides banner")
	app._on_frame(1187,0,{"active":false})
	check(app.invasion.is_empty() and not banner.visible, "settlement clears state")
	quit(1 if failures else 0)
