extends SceneTree

# Generate PRICEWATCH_FIXTURE via go test ./internal/game -run TestPriceWatch -count=1
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool,label: String) -> void:
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures += 1

func run() -> void:
	var path := OS.get_environment("PRICEWATCH_FIXTURE")
	if not FileAccess.file_exists(path):
		printerr("Missing PRICEWATCH_FIXTURE")
		quit(1)
		return
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	root.size = Vector2i(844,390)
	var market = load("res://scripts/ui/market_ui.gd").new()
	root.add_child(market)
	for i in 4: await process_frame
	var entry = market.find_child("PriceWatch",true,false)
	check(Rect2(Vector2.ZERO,Vector2(root.size)).encloses(market.panel.get_global_rect()),"mobile entry fits")
	entry.pressed.emit()
	app._on_frame(1267,0,data)
	var ui = market.get_node("PriceWatchUI")
	var panel = ui.panel
	check(not market.panel.visible and ui.price.text == "50" and not panel.get_node("remove").disabled,"watch loaded")
	var out := OS.get_environment("PRICEWATCH_OUT")
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		for i in 5: await process_frame
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(panel.get_global_rect()),"panel fits %s" % dims)
		for child in panel.get_children():
			if not panel.get_global_rect().encloses(child.get_global_rect()): check(false,"overflow " + child.name)
		if out:
			await RenderingServer.frame_post_draw
			var filename := "pricewatch-%dx%d.png" % [dims.x,dims.y]
			check(root.get_texture().get_image().save_png(out.path_join(filename)) == OK,filename)
	ui.search.text_changed.emit("祝福宝石")
	check(ui.items.get_child_count() == 1,"filter")
	ui.price.text = "0"
	panel.get_node("save").pressed.emit()
	check(ui.status.text.contains("正整数"),"invalid price")
	data.items[0].price = 0
	data.history = []
	app._on_frame(1267,0,data)
	check(panel.get_node("remove").disabled,"unwatched")
	panel.get_node("close").pressed.emit()
	await process_frame
	check(market.panel.visible,"return to market")
	print("pricewatch_verify: ","PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
