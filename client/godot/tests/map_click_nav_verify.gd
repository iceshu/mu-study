extends SceneTree

# X6 map-panel click pathfinding.
# xvfb-run -a ~/workspace/tools/godot/godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility --script res://tests/map_click_nav_verify.gd
const OUT := "/home/hatch/workspace/verification/ux-gap/x6"
const SIZES := [Vector2i(1280, 720), Vector2i(844, 390)]

var failures := 0

func check(ok: bool, text: String) -> void:
	print("%s: %s" % ["PASS" if ok else "FAIL", text])
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func _wait_sec(sec: float) -> void:
	var elapsed := 0.0
	while elapsed < sec:
		await process_frame
		var d := root.get_process_delta_time()
		if d <= 0.0:
			d = 1.0 / 60.0
		elapsed += d

func _settle() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw

func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(path) == OK, "screenshot " + path)

func _tap_map(hud, tile: Vector2i) -> void:
	var pos: Vector2 = hud.map_panel_pos_for_tile(tile)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = pos
	hud._shield_panel.gui_input.emit(ev)

func _drive_nav(world, budget: int = 240) -> void:
	var auto = world._adventure
	for _i in range(budget):
		if auto.navigation_goal.is_empty() and not world._me._moving:
			break
		auto._advance_navigation()
		if world._me._moving and world._me.has_method("_process"):
			# Advance follow_path tween by simulating frames.
			pass
		await process_frame

func run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_pos = Vector2i(50, 55)
	app.hp = 100
	app.max_hp = 100
	app.static_data.start()
	while not StaticGameData.is_ready:
		await process_frame

	var world = load("res://scenes/map.tscn").instantiate()
	world.name = "MapWorld"
	root.add_child(world)
	await process_frame
	await process_frame
	# Offline map load can leave process heavy; keep controller physics off for determinism.
	if world._controller:
		world._controller.set_physics_process(false)

	var hud = world._hud
	check(hud != null, "MuHud mounted")
	check(world._adventure != null, "auto_adventure mounted")
	check(is_instance_valid(world._me), "player entity ready")
	world._me.set_tile_instant(50, 55)
	world._me._attack_remaining = 0.0
	# X6 is same-map only; keep portal trigger from stealing the test into Devias.
	world._portal_cooldown = 9999.0
	if world._region_data.has("portals"):
		world._region_data["portals"] = []

	# Ensure minimap map_size matches lorencia.
	hud.set_minimap_entities([{"x": 50, "y": 55, "kind": 0, "self": true}], Vector2(world._map_w, world._map_h))

	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	root.size = Vector2i(1280, 720)
	if hud.get("_test_vp") != null:
		hud._test_vp = Vector2(1280, 720)
	await _settle()
	hud.open_map()
	await _settle()
	check(hud._panel == "map", "map panel open")

	var auto = world._adventure
	var wall_tile := Vector2i(100, 50)
	if not world.is_blocked(wall_tile.x, wall_tile.y):
		wall_tile = Vector2i(-1, 50)
	check(world.is_blocked(wall_tile.x, wall_tile.y), "picked wall tile %s" % wall_tile)
	var clicks := [
		{"tile": Vector2i(45, 55), "label": "west walkable", "wall": false},
		{"tile": Vector2i(50, 60), "label": "south walkable", "wall": false},
		{"tile": wall_tile, "label": "wall snap", "wall": true},
	]

	for spec in clicks:
		var want: Vector2i = spec.tile
		world._me.set_tile_instant(50, 55)
		world._me.stop_movement()
		auto.set_enabled(false)
		await process_frame
		check(world.is_blocked(want.x, want.y) == spec.wall, "%s blocked-state matches (%s)" % [spec.label, want])
		var map_rect: Rect2 = hud._panel_rect(hud._vp()).grow(-6.0)
		check(hud._top_bar.minimap_pos_to_tile(map_rect, hud.map_panel_pos_for_tile(want)) == want, "%s map coordinate round trip" % spec.label)
		var resolved: Vector2i = auto.resolve_map_click_tile(want)
		if spec.wall:
			check(resolved != want, "%s snaps off wall cell" % spec.label)
			check(not world.is_blocked(resolved.x, resolved.y), "%s snap cell walkable %s" % [spec.label, resolved])
		else:
			check(resolved == want, "%s keeps walkable target" % spec.label)
		_tap_map(hud, want)
		await process_frame
		check(not auto.navigation_goal.is_empty() or world._me.tile == resolved, "%s navigation_goal armed" % spec.label)
		if not auto.navigation_goal.is_empty():
			check(auto.navigation_goal.get("map_click", false), "%s goal tagged map_click" % spec.label)
			check(auto.navigation_goal.tile == resolved, "%s goal tile is resolved %s" % [spec.label, resolved])
		# Drive pathfinder slices until path is issued / arrived.
		for _i in range(200):
			if auto.navigation_goal.is_empty():
				break
			if world._me._moving:
				break
			auto._advance_navigation()
			await process_frame
		var moved_or_arriving: bool = world._me._moving or world._me.tile == resolved or auto.navigation_goal.is_empty()
		check(moved_or_arriving, "%s started moving or already at snap" % spec.label)
		check(not auto.navigation_path.is_empty() or world._me.tile == resolved, "%s path overlay data ready" % spec.label)

		hud._top_bar.guide.arrived_until = 0
		# Finish remaining navigation slices + frames so character reaches goal.
		for _j in range(400):
			if world._me.tile == resolved and auto.navigation_goal.is_empty() and not world._me._moving:
				break
			auto._advance_navigation()
			# Directly complete follow_path when offline test has no reliable tween clock.
			if world._me._moving and not auto.navigation_path.is_empty():
				var last: Dictionary = auto.navigation_path.back()
				world._me.set_tile_instant(int(last.x), int(last.y))
				world._me.stop_movement()
			auto._advance_navigation()
			await process_frame
		check(world._me.tile == resolved, "%s reached %s (at %s)" % [spec.label, resolved, world._me.tile])

		check(hud._top_bar.guide.arrived_until > 0, "%s arrival feedback armed" % spec.label)

	# Stick cancels navigation immediately.
	hud._top_bar.guide.arrived_until = 0
	world._me.set_tile_instant(50, 55)
	world._me.stop_movement()
	auto.set_enabled(false)
	_tap_map(hud, Vector2i(70, 70))
	await process_frame
	for _i in range(80):
		auto._advance_navigation()
		if world._me._moving or not auto.navigation_path.is_empty():
			break
		await process_frame
	check(not auto.navigation_goal.is_empty(), "pre-cancel navigation active")
	var before: Vector2i = world._me.tile
	# Real stick path: player_controller._physics_process clears navigation_goal.
	world._controller.set_physics_process(true)
	world._controller._acc = 1.0
	world._controller.set_stick(Vector2(1, 0))
	# Two physics ticks, not two rendered frames: under slow headless rendering
	# several physics ticks can land in one rendered frame, so process_frame
	# does not bound the step count (a held stick would take 2 steps, not 1).
	await physics_frame
	await physics_frame
	check(auto.navigation_goal.is_empty(), "stick clears navigation_goal")
	check(auto.navigation_path.is_empty(), "stick clears navigation_path")
	check(hud._top_bar.guide.arrived_until == 0, "cancel does not announce arrival")
	check(world._me.tile == before or world._chebyshev(world._me.tile, before) <= 1, "stick stop near place (%s -> %s)" % [before, world._me.tile])
	world._controller.set_stick(Vector2.ZERO)
	world._controller.set_physics_process(false)
	world._me.stop_movement()

	# Screenshots: arm a visible route then capture both resolutions.
	world._me.set_tile_instant(50, 55)
	world._me.stop_movement()
	auto.navigate_to_tile(Vector2i(45, 60))
	for _i in range(120):
		auto._advance_navigation()
		if not auto.navigation_path.is_empty():
			break
		await process_frame
	check(not auto.navigation_path.is_empty(), "screenshot route path present")
	hud.open_map()
	for sz in SIZES:
		root.size = sz
		if hud.get("_test_vp") != null:
			hud._test_vp = Vector2(sz)
		hud._layout_touch_ui()
		hud.open_map()
		await _settle()
		hud._panel_layer.queue_redraw()
		hud.queue_redraw()
		await _settle()
		await _shot("%s/map_click_route_%dx%d.png" % [OUT, sz.x, sz.y])

	# Regression helpers still callable.
	check(auto.resolve_map_click_tile(Vector2i(50, 55)) == Vector2i(50, 55), "resolve on self tile")

	world.queue_free()
	await process_frame
	print("map_click_nav_verify: %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
