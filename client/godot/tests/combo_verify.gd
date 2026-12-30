extends SceneTree

var failures := 0

func check(ok: bool, description: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + description)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var out := OS.get_environment("COMBO_OUT")
	if out.is_empty():
		out = OS.get_user_data_dir().path_join("combo")
	DirAccess.make_dir_recursive_absolute(out)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "devias"
	app.my_pos = Vector2i(37, 12)
	app.my_entity_id = 1
	app.level = 17
	app.my_class = 1
	app.hp = 1234
	app.max_hp = 3303
	app.mp = 440
	app.max_mp = 500
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	var hud = world._hud
	hud._ensure_hud_phase2()
	var meter = hud._combo
	var state := {"hits": 12, "best": 37, "bonus": 20, "windowMs": 3000}
	app.damage_event.emit({"attackerId": 2, "combo": state})
	check(not meter.visible, "ignores nearby players")
	for dims in [Vector2i(1280, 720), Vector2i(844, 390)]:
		root.size = dims
		await process_frame
		await process_frame
		hud._layout_touch_ui()
		app.damage_event.emit({"attackerId": 1, "amount": 120, "combo": state})
		app.damage_event.emit({"attackerId": 1, "miss": true})
		await process_frame
		await RenderingServer.frame_post_draw
		check(meter.visible and meter.hits == 12 and meter.best == 37 and meter.bonus == 20, "server state survives miss")
		var rect: Rect2 = meter.get_rect()
		check(hud._safe_rect().encloses(rect) and not rect.intersects(hud._skill_cluster_rect(Vector2(dims))), "clear of skill pad: %s" % rect)
		var image := root.get_texture().get_image()
		check(image.get_size() == dims and image.save_png(out.path_join("combo_%dx%d.png" % [dims.x, dims.y])) == OK, "capture %s" % dims)
	meter._process(3.1)
	check(not meter.visible and meter.hits == 0, "timeout")
	app.damage_event.emit({"attackerId": 1, "combo": state})
	hud.open_bag()
	check(not meter.visible, "hidden behind panels")
	hud.close_panel()
	meter._death(1, 2)
	check(not meter.visible and meter.hits == 0, "death clears chain")
	world.queue_free()
	await process_frame
	print("combo_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
