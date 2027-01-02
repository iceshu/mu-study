extends SceneTree

var failures := 0

func check(ok: bool, title: String) -> void:
	print("PASS " if ok else "FAIL ", title)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app = root.get_node("GameApp")
	app.offline = true
	app.my_entity_id = 1
	app.my_name = "星辰"
	app.map_id = "lorencia"
	app.my_pos = Vector2i(50,55)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var hud = world._hud
	hud._ensure_hud_phase2()
	var ui = hud.open_arena()
	var data := {"rank":18,"points":1268,"free":2,"choices":[{"id":9,"name":"星辰","rank":12,"class":1,"level":50}]}
	app._on_frame(1119,0,data)
	check(not ui.ladder_tab.visible,"optional on legacy server")
	var d := {"season":"2026-12","days":12,"lastDay":18,"nextDecay":22,"nextLoss":8,"division":2,"peak":2,"score":299,"promoting":true,"wins":1,"losses":0,"series":2,"grace":3,"decay":8,"win":25,"loss":10,"divisions":[]}
	for i in 6:
		d.divisions.append({"name":["青铜","白银","黄金","铂金","钻石","王者"][i],"min":100*i,"gold":[10000,25000,50000,80000,120000,200000][i]})
	data.ladder = d
	app._on_frame(1119,0,data)
	ui.ladder_tab.pressed.emit()
	check(ui.peak and not ui.buttons[0].visible and not ui.refresh.visible,"promotion series replaces targets")
	for dims in [Vector2i(1280,844),Vector2i(844,390)]:
		root.size = dims
		for i in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()) and ui.ladder_tab.size.y >= 44,"fits %s" % dims)
		var dir := OS.get_environment("LADDER_OUT")
		if dir:
			check(root.get_texture().get_image().save_png(dir.path_join("ladder-%dx%d.png" % [dims.x,dims.y])) == OK,"capture")
	d.merge({"division":5,"peak":5,"score":502,"promoting":false},true)
	app._on_frame(1119,0,data)
	await process_frame
	check(ui.state.ladder.score == 502,"king update")
	ui.ladder_tab.pressed.emit()
	check(ui.buttons[0].visible and ui.refresh.visible,"return to challenges")
	world.queue_free()
	await process_frame
	print("ladder_verify: ","PASS" if not failures else "FAIL")
	quit(1 if failures else 0)
