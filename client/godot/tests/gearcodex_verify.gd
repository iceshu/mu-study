extends SceneTree

# Use the actual Go snapshot: GEARCODEX_FIXTURE=/absolute/state.json go test ./internal/game -run TestGearCodexFixture -count=1
var failures := 0

func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var path := OS.get_environment("GEARCODEX_FIXTURE")
	if not FileAccess.file_exists(path):
		printerr("Set GEARCODEX_FIXTURE to TestGearCodexFixture output")
		quit(1)
		return
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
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
	var achievements = hud.open_achievements()
	achievements.panel.get_node("CodexButton").pressed.emit()
	var ui = achievements.get_node("CodexUI")
	app._on_frame(1160,0,data)
	ui.tabs[4].pressed.emit()
	check(ui.selected == 4 and ui.matches.size() > 8 and ui.feed.disabled,"gear snapshot requires selection")
	ui.picks[2].pressed.emit()
	check(ui.feed.disabled and ui.feed.text == "已满星","cap")
	ui.picks[3].pressed.emit()
	check(ui.feed.disabled,"insufficient copies")
	ui.picks[0].pressed.emit()
	check(not ui.feed.disabled and ui.chosen == 1 and ui.target == 2,"affordable second star")
	var out := OS.get_environment("GEARCODEX_OUT")
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		for frame in 5: await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()),"panel fits %s" % dims)
		for child in ui.panel.get_children():
			if child.visible and not ui.panel.get_global_rect().encloses(child.get_global_rect()): check(false,"overflow " + child.name)
		if out:
			var name := "gearcodex-%dx%d.png" % [dims.x,dims.y]
			check(root.get_texture().get_image().save_png(out.path_join(name)) == OK,name)
	data.gear.rows[0].count = 2
	app._on_frame(1160,0,data)
	check(ui.feed.disabled,"no automatic retarget after sync")
	ui.next.pressed.emit()
	check(ui.chosen == 0 and ui.page == 1,"paging clears selection")
	ui.filter.pressed.emit()
	check(ui.matches.size() == 3 and ui.page == 0,"star filter")
	ui.tabs[1].pressed.emit()
	check(not ui.feed.visible and not ui.picks[0].visible,"normal codex restored")
	print("gearcodex_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
