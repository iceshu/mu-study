extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_name = "勇士"
	app.hp = 100
	app.max_hp = 100
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	var pos: Vector2i = app.my_pos
	app.aoi_spawn.emit([{"id":885,"kind":"monster","name":"哥布林王","tplId":13,"x":pos.x+2,"y":pos.y-1,"hp":1000,"maxHp":2600}])
	var warnings: Node = world.get_node("BossWarnings")
	for size in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = size
		await process_frame
		await RenderingServer.frame_post_draw
		var zones := [{"x":pos.x+2,"y":pos.y-1,"radius":3}]
		if size.x == 844:
			zones.append({"x":pos.x,"y":pos.y,"radius":2})
		app._on_frame(1592,0,{"entityId":885,"phase":zones.size()+1,"transition":true,"windupMs":2000,"zones":zones})
		await create_timer(0.55).timeout
		await RenderingServer.frame_post_draw
		if not warnings.active.has(885):
			quit(1)
			return
		var image := root.get_texture().get_image()
		var out := OS.get_environment("G332_OUT")
		if out.is_empty():
			out = "user://"
		if image.get_size() != size or image.save_png(out.path_join("boss-%d.png" % size.x)) != OK:
			quit(1)
			return
		app._on_frame(1592,0,{"entityId":885,"zones":null})
		if warnings.active.has(885):
			quit(1)
			return
	print("PASS boss casts and cancellation")
	quit()
