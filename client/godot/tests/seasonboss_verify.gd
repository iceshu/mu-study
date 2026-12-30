extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + label)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var out := OS.get_environment("SEASONBOSS_OUT")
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
	world._hud._ensure_hud_phase2()
	var daily = world._hud.open_daily()
	await process_frame
	var entry: Button = daily.panel.get_node("SeasonBoss")
	check(not entry.get_rect().intersects(daily.panel.get_node("WorldRaid").get_rect()), "daily entry spacing")
	entry.pressed.emit()
	var ui = daily.get_node("SeasonBossUI")
	check(not daily.panel.visible and not ui.panel.has_node("Strike"), "offline")
	var s := {"month":"2027-01","base":1460,"limit":30,"gold":[50000,30000,15000],"msg":"",
		"top":[],"me":{"damage":0,"rank":0,"used":0}}
	app._dispatch_frame(1260,1,s)
	check(not ui.panel.get_node("Strike").disabled, "empty ladder")
	s.me = {"used":30,"rank":2,"damage":2078}
	s.top = [{"name":"星河猎手","damage":2450},{"name":"月影","damage":2078},{"name":"霜刃骑士","damage":1916}]
	app._dispatch_frame(1260,2,s)
	check(ui.panel.get_node("Strike").disabled, "monthly limit")
	s.me.used = 8
	s.msg = "本次伤害  2078"
	app._dispatch_frame(1260,3,s)
	check(not ui.panel.get_node("Strike").disabled, "can strike")
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		for frame in 4: await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()), "fits " + str(dims))
		for c in ui.panel.get_children():
			check(ui.panel.get_global_rect().encloses(c.get_global_rect()) and (not c is Button or c.get_global_rect().size.y >= 44), c.text)
		var img := root.get_texture().get_image()
		check(img.get_size() == dims and img.save_png(out.path_join("seasonboss_%dx%d.png" % [dims.x,dims.y])) == OK, "saved " + str(dims))
	ui.panel.get_node("Close").pressed.emit()
	await process_frame
	check(daily.panel.visible, "returns to daily")
	print("seasonboss_verify: ", "PASS" if failures==0 else "FAIL")
	quit(0 if failures==0 else 1)
