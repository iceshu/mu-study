extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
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
	hud.open_menu()
	await process_frame
	hud._arena_button.pressed.emit()
	var ui = hud.get_node("ArenaUI")
	check(ui.honor_tab.visible and not ui.purchases[0].visible, "shop entry")
	ui.honor_tab.pressed.emit()
	var data := {"ok":true, "balance":165, "earned":575, "tier":2, "arena":10, "war":15, "siege":25,
		"ranks":[{"name":"新兵","min":0},{"name":"卫士","min":100},{"name":"骑士","min":300},{"name":"统领","min":800},{"name":"元帅","min":2000}],
		"offers":[{"id":201,"name":"祝福宝石","cost":20,"limit":5,"left":3},{"id":202,"name":"灵魂宝石","cost":30,"limit":4,"left":0},{"id":204,"tier":1,"count":2,"name":"生命宝石","cost":50,"limit":3,"left":2},{"id":205,"tier":3,"count":3,"name":"攻防种子宝石","cost":80,"limit":2,"left":2}]}
	app._on_frame(1205, 0, data)
	check(ui.shopping and ui.honor.tier == 2 and not ui.refresh.visible, "honor route and rank")
	check(ui.purchases[1].disabled and not ui.purchases[0].disabled, "weekly stock")
	check(ui.purchases[3].disabled and ui.purchases[3].text == "统领解锁" and not ui.purchases[2].disabled, "rank gates")
	for dims in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = dims
		for i in 5:
			await process_frame
		await RenderingServer.frame_post_draw
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()), "panel fits %s" % dims)
		for i in 4:
			var b = ui.purchases[i]
			check(b.visible and b.size.y >= 44 and ui.panel.get_global_rect().encloses(b.get_global_rect()) and ui.jewels[i] != null, "item %d" % i)
		var dir := OS.get_environment("HONOR_OUT")
		if dir:
			check(root.get_texture().get_image().save_png(dir.path_join("honor-%dx%d.png" % [dims.x,dims.y])) == OK, "capture")
	data.balance = 15
	data.tier = 4
	data.earned = 2100
	app._on_frame(1205, 1, data)
	await process_frame
	check(ui.purchases[0].disabled and ui.honor.tier == 4, "low funds and top rank")
	ui.honor_tab.pressed.emit()
	check(ui.refresh.visible and not ui.purchases[0].visible, "return to challenges")
	world.queue_free()
	await process_frame
	print("honor_verify: ", "PASS" if not failures else "FAIL")
	quit(1 if failures else 0)
