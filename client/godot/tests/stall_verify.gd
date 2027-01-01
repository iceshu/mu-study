extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, what: String) -> void:
	print("PASS: " if ok else "FAIL: ", what)
	if not ok:
		failures += 1

func frame() -> void:
	for i in 5:
		await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw

func shot(ui, label: String) -> void:
	await frame()
	var bounds := Rect2(Vector2.ZERO, Vector2(root.size))
	check(bounds.encloses(ui.panel.get_global_rect()), label + " panel fits")
	check(ui.rows.get_child(0).get_global_rect().end.x <= ui.panel.get_global_rect().end.x, label + " row fits")
	var dir := OS.get_environment("STALL_OUT")
	if dir and DisplayServer.get_name() != "headless":
		var path := dir.path_join("%s-%dx%d.png" % [label, root.size.x, root.size.y])
		check(root.get_texture().get_image().save_png(path) == OK, path)

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280,720)
	var app := root.get_node("GameApp")
	app.offline = true
	app.inventory.apply_sync({"gold":2358100,"slots":[{"slot":3,"tplId":201,"count":5,"lvl":0,"exc":[],"luck":false}]})
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await frame()
	hud._ensure_hud_phase2()
	hud._market_button.pressed.emit()
	var ui = hud.get_node("MarketUI")
	ui.find_child("Stall", true, false).pressed.emit()
	check(ui.stall and ui.tab == 0, "stall entry")
	var fixture := {"action":"browse","ok":true,"now":100,"more":false,"config":{"fee":0,"tax":5,"hours":[24,48],"auctionHours":null,"limit":6,"maxPrice":1000000000},"rows":[]}
	for i in 6:
		fixture.rows.append({"id":i+1,"stallId":21+i/2,"seller":["暮色行者","星河","织梦"][i/2],"mine":i>=4,"expires":5200+i*13000,"price":[186000,32000,128800,5800,86000,34000][i],"item":{"tplId":[9,201,15,101,11,28][i],"level":[9,0,7,0,5,4][i],"count":[1,5,1,20,1,1][i],"luck":i==0,"exc":[["excDmg","atkPct"],[],["hpPct","dmgRed"],[],["atkLvl"],["reflect"]][i]}})
	ui.request_seq = 42
	app._on_frame(1117,42,JSON.parse_string(JSON.stringify(fixture)))
	for size in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = size
		await shot(ui, "stall")
	ui._visit(fixture.rows[0])
	fixture.rows.resize(2)
	ui.request_seq = 43
	app._on_frame(1117,43,fixture)
	check(ui.stall_id == 21 and ui.listings.size() == 2, "visit individual seller")
	await shot(ui,"visit")
	ui._confirm_listing(fixture.rows[0])
	check(ui.confirmation.visible and "186,000" in ui.confirmation.dialog_text, "buy confirmation")
	ui.confirmation.hide()
	ui._change_tab(2)
	ui._select(3)
	ui.price.text = "101"
	ui.price.text_changed.emit("101")
	check(not ui.auction_sale and "到账 96 金" in ui.preview.text and ui.stall_id == 0, "stall quote")
	ui._prices({"id":201,"floor":6400,"history":[{"unit":6900},{"unit":6800}]})
	check(ui.price.text == "101", "price response preserves input")
	ui.suggestions.get_child(1).pressed.emit()
	check(ui.price.text == "32000" and "30,400" in ui.preview.text, "floor times stack and net")
	ui.suggestions.get_child(2).pressed.emit()
	check(ui.price.text == "34000", "last sale times stack")
	for size in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = size
		await shot(ui,"list")
	ui._prices({"id":201,"floor":1000000000,"history":[]})
	check(ui.suggestions.get_child(1) is Label, "no out of range suggestion")
	ui._change_tab(3)
	var sales := []
	for i in 6:
		var row: Dictionary = fixture.rows[i%2]
		sales.append({"name":["卓越之剑","祝福宝石"][i%2],"level":row.item.level,"count":row.item.count,"price":row.price,"tax":row.price/20,"sold":1798344000-i*4130})
	ui.request_seq = 44
	app._on_frame(1117,44,JSON.parse_string(JSON.stringify({"ok":true,"action":"stallSales","config":fixture.config,"sales":sales})))
	check(ui.receipts.size() == 6 and "621,300" in ui.rows.get_child(0).get_child(0).text, "ledger tax totals")
	for size in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = size
		await shot(ui,"sales")
	ui._toggle_stall()
	check(not ui.stall and ui.rules.is_empty(), "clear stall rules on return")
	hud.queue_free()
	await frame()
	print("stall_verify ", "PASS" if not failures else "FAIL")
	quit(1 if failures else 0)
