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
	var out := OS.get_environment("MAP_EVENT_OUT")
	var state := {"active":true,"mapId":"noria","kind":"rain","seconds":129,"x":34,"y":78,"left":12,"mine":2,"goal":3,"reward":500}
	app._on_frame(1308,0,state)
	check(app.map_event.is_empty(),"ignore foreign map")
	state.mapId = "lorencia"
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		for kind in ["rain","surge","goblin"]:
			var update := state.duplicate()
			update.kind = kind
			if kind == "rain": update.piles = [{"id":9001,"count":80,"x":52,"y":55}]
			if kind == "surge": update.merge({"goal":100,"mine":57,"reward":800},true)
			if kind == "goblin": update.merge({"goal":100,"mine":312,"reward":1200,"left":1},true)
			app._on_frame(1308,0,update)
			for frame in 5: await process_frame
			await RenderingServer.frame_post_draw
			check(banner.visible and Rect2(Vector2.ZERO,Vector2(dims)).encloses(banner.get_global_rect()),"visible within %s" % dims)
			check(not banner.get_global_rect().intersects(hud._vitals_block_rect(Vector2(dims))), "vitals clear")
			check(app.map_event == update, "authoritative snapshot")
			check(world._drops.has(9001) == (kind == "rain"), "rain marker lifecycle")
			if out:
				var filename := "%s-%dx%d.png" % [kind,dims.x,dims.y]
				check(root.get_texture().get_image().save_png(out.path_join(filename)) == OK, filename)
	app._on_frame(1308,0,{"mapId":"lorencia","active":false})
	check(app.map_event.is_empty() and not banner.visible, "settlement clears banner")
	app._on_frame(1308,0,state)
	hud.open_bag()
	check(not banner.visible, "bag hides banner")
	quit(1 if failures else 0)
