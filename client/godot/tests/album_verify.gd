extends SceneTree

# ALBUM_FIXTURE=/absolute/state.json go test ./internal/game -run TestCardAlbumFixture -count=1
var failures := 0

func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var path := OS.get_environment("ALBUM_FIXTURE")
	if not FileAccess.file_exists(path):
		printerr("Set ALBUM_FIXTURE to TestCardAlbumFixture output")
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
	ui.tabs[5].pressed.emit()
	var a = ui.album
	check(a.visible and a.chosen == 1 and a.target == 3 and not a.action.disabled,"fuse available")
	check(a.data.bonus.def == 2 and a.data.bonus.hp == 21,"set and star bonus")
	var out := OS.get_environment("ALBUM_OUT")
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		for frame in 5: await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()),"panel fits %s" % dims)
		for child in ui.panel.get_children()+a.get_children():
			if child.visible and not ui.panel.get_global_rect().encloses(child.get_global_rect()): check(false,"overflow " + child.name)
		if out:
			var file := "album-%dx%d.png" % [dims.x,dims.y]
			check(root.get_texture().get_image().save_png(out.path_join(file)) == OK,file)
	a.picks[1].pressed.emit()
	check(a.action.disabled and a.action.text == "已满星","cap")
	a.picks[2].pressed.emit()
	check(a.action.disabled,"insufficient copies")
	check(a.action.text.contains("还差 1 张"),"fusion shortfall")
	a.next.pressed.emit()
	check(a.chosen == 9 and a.target == 1 and not a.action.disabled,"collect first copy")
	check(a.action.text.contains("消耗 1 张"),"first copy cost")
	a.picks[1].pressed.emit()
	check(a.chosen == 10 and a.action.disabled and a.action.text.contains("还差 1 张"),"missing first copy")
	a.picks[0].pressed.emit()
	data.album.cards["9"] = {"stars":1,"copies":2}
	app._on_frame(1160,0,data)
	check(a.action.disabled,"sync cannot retarget")
	a.next.pressed.emit()
	check(a.next.disabled and a.action.disabled,"undiscovered set")
	a.prev.pressed.emit()
	check(a.chosen == 9 and a.target == 2 and not a.action.disabled,"return to updated set")
	a.sync({},false)
	check(a.action.disabled and a.prev.disabled and a.next.disabled,"empty album locks controls")
	a.sync(data.album,true)
	check(a.chosen == 1 and not a.action.disabled,"recover after empty album")
	ui.tabs[0].pressed.emit()
	check(not a.visible and ui.search.visible,"normal codex restored")
	print("album_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
