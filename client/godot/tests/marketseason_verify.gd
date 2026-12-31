extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + label)
	if not ok: failures += 1

func _initialize() -> void:
	call_deferred("run")

func frame() -> void:
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw

func run() -> void:
	var out := OS.get_environment("MARKET_OUT")
	if out.is_empty(): out = OS.get_user_data_dir()
	DirAccess.make_dir_recursive_absolute(out)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(844,390)
	var app := root.get_node("GameApp")
	app.offline = true
	app.map_id = "lorencia"
	app.my_entity_id = 1
	app.my_name = "Preview"
	app.my_pos = Vector2i(50,55)
	var world = load("res://scenes/map.tscn").instantiate()
	root.add_child(world)
	await frame()
	var hud = world._hud
	hud._ensure_hud_phase2()
	hud._market_button.pressed.emit()
	await frame()
	var ui = hud.get_node("MarketUI")
	var entry = ui.panel.find_child("Season",true,false)
	check(Rect2(Vector2.ZERO,Vector2(root.size)).encloses(entry.get_global_rect()),"mobile entry fits")
	entry.pressed.emit()
	var fixture := {"action":"season","ok":true,"season":{"month":"2026-12","gold":[100000,60000,30000],"top":[{"rank":1,"name":"风谷行商","sales":4386210510},{"rank":2,"name":"月光旅人","sales":963800},{"rank":3,"name":"霜林守望","sales":813500}],"me":{"rank":4,"sales":754200}}}
	ui.request_seq = 42
	app._on_frame(1117,41,fixture)
	check(ui.season.is_empty(), "stale reply ignored")
	app._on_frame(1117,42,JSON.parse_string(JSON.stringify(fixture)))
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		await frame()
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(ui.panel.get_global_rect()), "fits " + str(dims))
		var text := ""
		for c in ui.panel.find_children("*","Label",true,false):
			text += c.text
			if not ui.panel.get_global_rect().encloses(c.get_global_rect()): check(false,c.text)
		check("754,200" in text and "第 4 名" in text and "4,386,210,510" in text and "30,000" in text, "personal rank, sales, rewards")
		var img := root.get_texture().get_image()
		check(img.get_size() == dims and img.save_png(out.path_join("marketseason_%dx%d.png" % [dims.x,dims.y])) == OK, "saved " + str(dims))
	fixture.season.me = {"rank":0,"sales":0}
	fixture.season.top = []
	ui.request_seq = 43
	app._on_frame(1117,43,fixture)
	check("未上榜" in ui.layout.get_child(-1).text, "unranked")
	ui.panel.find_child("Refresh",true,false).pressed.emit()
	check("未连接服务器" in ui.status.text,"offline refresh")
	ui.panel.find_child("Back",true,false).pressed.emit()
	check(ui.panel.find_child("Season",true,false) != null,"back to market")
	print("marketseason_verify: ", "PASS" if failures==0 else "FAIL")
	quit(0 if failures==0 else 1)
