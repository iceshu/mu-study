extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + label)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var out := OS.get_environment("CAMPFIRE_OUT")
	if out.is_empty(): out = OS.get_user_data_dir()
	DirAccess.make_dir_recursive_absolute(out)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_name = "Preview"
	app.my_pos = Vector2i(50,55)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	var hud = world._hud
	var roster = hud.get_node("PartyRoster")
	var s := {"range":5,"seconds":30,"exp":60,"cap":3600,"earned":1440,"nearby":1}
	var data := {"leaderId":1,"members":[{"accountId":1,"name":"Preview"},{"accountId":2,"name":"Knight"}],"campfire":s}
	app._dispatch_frame(1061,0,data)
	var entry: Button = roster.find_child("CampfireButton",true,false)
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		for frame in 4: await process_frame
		check(entry.is_visible_in_tree() and roster.get_global_rect().encloses(entry.get_global_rect()), "roster entry")
		entry.pressed.emit()
		var ui = hud.get_node("Campfire")
		for frame in 4: await process_frame
		await RenderingServer.frame_post_draw
		check(ui.status.text.contains("2 人") and ui.total.text.contains("1440"), "personal sync")
		check(Rect2(Vector2.ZERO, Vector2(dims)).encloses(ui.panel.get_global_rect()), "fits " + str(dims))
		for c in ui.panel.get_children():
			check(ui.panel.get_global_rect().encloses(c.get_global_rect()), c.text)
		var img := root.get_texture().get_image()
		check(img.get_size() == dims and img.save_png(out.path_join("campfire_%dx%d.png" % [dims.x,dims.y])) == OK, "screenshot")
		ui.panel.get_node("Close").pressed.emit()
		await process_frame
	entry.pressed.emit()
	var fire = hud.get_node("Campfire")
	s.nearby = 0
	app._dispatch_frame(1061,0,data)
	check(fire.status.text.contains("等待"), "interrupted")
	s.earned = 3600
	app._dispatch_frame(1061,0,data)
	check(fire.status.text == "今日已满", "daily cap")
	app._dispatch_frame(1061,0,{"members":[]})
	check(app.campfire.is_empty() and fire.status.text == "等待队友", "left party")
	print("campfire_verify: ", "PASS" if failures==0 else "FAIL")
	quit(0 if failures==0 else 1)
