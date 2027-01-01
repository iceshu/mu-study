extends SceneTree

# Generate BLACKMARKET_FIXTURE via go test ./internal/game -run TestBlackMarket -count=1
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func has_label(panel: Control, text: String) -> bool:
	for child in panel.get_children():
		if child is Label and child.text == text:
			return true
	return false

func run() -> void:
	var path := OS.get_environment("BLACKMARKET_FIXTURE")
	if not FileAccess.file_exists(path):
		printerr("Missing BLACKMARKET_FIXTURE")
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
	var entry = market.find_child("BlackMarket", true, false)
	check(Rect2(Vector2.ZERO,Vector2(root.size)).encloses(entry.get_global_rect()), "mobile entry fits")
	entry.pressed.emit()
	app._on_frame(1265, 0, data)
	var panel = market.get_node("BlackMarketUI").panel
	check(not market.panel.visible and panel.get_node("buy_0").disabled and not panel.get_node("buy_1").disabled, "sold out and available")
	var offer: Dictionary = data.offers[1]
	check(has_label(panel, "省 %d 金" % (offer.base - offer.price)), "unit saving")
	check(has_label(panel, "买后剩 %d 金" % (data.gold - offer.price)), "balance preview")
	check(has_label(panel, "刷新只同步报价和库存，不换货") and has_label(panel, "报价日期   2026-05-03  ·  北京时间"), "refresh scope and server date")
	# Exercise capped, exactly affordable and short in the same frame.
	data.gold = offer.price
	offer.bought = 1
	app._on_frame(1265, 0, data)
	check(panel.get_node("buy_0").text == "今日已达上限", "cap takes precedence over shortfall")
	check(has_label(panel, "今日已购 1/3   ·   还可买 2"), "personal limit")
	check(not panel.get_node("buy_1").disabled and has_label(panel, "买后剩 0 金"), "exact gold")
	check(panel.get_node("buy_2").disabled and has_label(panel, "还差 %d 金" % (data.offers[2].price - data.gold)), "shortfall")
	var out := OS.get_environment("BLACKMARKET_OUT")
	for dims in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = dims
		for i in 5: await process_frame
		check(Rect2(Vector2.ZERO,Vector2(dims)).encloses(panel.get_global_rect()), "panel fits %s" % dims)
		for child in panel.get_children():
			if not panel.get_global_rect().encloses(child.get_global_rect()): check(false, "overflow " + child.name)
		if out:
			await RenderingServer.frame_post_draw
			var filename := "blackmarket-%dx%d.png" % [dims.x,dims.y]
			check(root.get_texture().get_image().save_png(out.path_join(filename)) == OK, filename)
	data.gold = 0
	app._on_frame(1265, 0, data)
	check(panel.get_node("buy_1").disabled, "gold gate")
	panel.get_node("close").pressed.emit()
	await process_frame
	check(market.panel.visible, "return to market")
	print("blackmarket_verify: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
