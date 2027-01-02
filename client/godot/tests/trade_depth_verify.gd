extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("PASS: " if ok else "FAIL: ", label)

func shot(ui, label: String) -> void:
	for size in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = size
		for i in 5: await process_frame
		check(Rect2(Vector2.ZERO,Vector2(size)).encloses(ui.panel.get_global_rect()),label + " fits " + str(size.x))
		if label not in ["daily", "hourly"]:
			for row in ui.rows.get_children():
				check(row.get_global_rect().end.x <= ui.panel.get_global_rect().end.x, "row fits")
		var dir := OS.get_environment("G347_OUT")
		if dir and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png(dir.path_join("%s-%dx%d.png" % [label,size.x,size.y])) == OK, "capture")

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.inventory.apply_sync({"gold":259000,"slots":[{"slot":3,"tplId":201,"count":12,"lvl":0,"exc":[],"luck":false}]})
	var ui = load("res://scripts/ui/market_ui.gd").new()
	root.add_child(ui)
	ui.find_child("Orders",true,false).pressed.emit()
	var rules := {"goal":50000,"burned":38125,"fee":1,"tax":5,"limit":10,"maxPrice":1000000000,"hours":[24,48],"auctionHours":[12,24,48],"increment":5,"extensionMinutes":5,"extensionCap":3}
	var offers := []
	for i in 5:
		offers.append({"id":i+1,"seller":["晨星","霜月","夜航","银翼","流火"][i],"mine":i==1,"expires":15800+3400*i,"item":{"tplId":[201,202,101,201,202][i],"count":[6,3,20,1,1][i]},"price":[128000,86000,26000,9500,8700][i],"rate":[8,5,7,6,5][i],"order":true})
	ui.request_seq = 31
	app._on_frame(1117,31,JSON.parse_string(JSON.stringify({"ok":true,"action":"browse","config":rules,"now":100,"catalog":[201,202,101],"rows":offers})))
	check(ui.layout.get_node("Festival").get_child(2).value == 38125,"tax sink progress")
	check(ui.tab == 6 and ui.listings.size()==5,"orders book")
	var bar = ui.rows.get_child(0)
	bar.get_child(2).text = "5"
	bar.get_child(3).text = "108000"
	await shot(ui,"orders")
	bar.get_child(5).pressed.emit()
	check("自动成交" in ui.confirmation.dialog_text and "108,000" in ui.confirmation.dialog_text,"funded order confirmation")
	ui.confirmation.hide()
	ui.rows.get_child(2).get_child(0).get_child(-1).pressed.emit()
	check("117,760" in ui.confirmation.dialog_text,"server tax quote")
	ui.confirmation.hide()
	ui.rules.burned = 51400
	ui.rules.fee = 0
	ui._render()
	check("免上架费" in ui.layout.get_node("Festival").get_child(3).text,"festival active")
	await shot(ui,"festival")
	ui._toggle_stall()
	ui.rules = rules.duplicate()
	ui.rules.fee = 0
	ui._change_tab(2)
	ui._select(3)
	var batch = ui.rows.get_child(0).get_child(0).get_child(-1)
	batch.item_selected.emit(batch.get_item_index(4))
	ui._prices({"id":201,"floor":7200,"history":[{"unit":6950},{"unit":7400}]})
	ui.suggestions.get_child(1).pressed.emit()
	check(ui.price.text == "21600" and "每批 3 件" in ui.preview.text,"batch quote")
	await shot(ui,"restock")
	ui._watch(201)
	var watch = ui.get_node("PriceWatchUI")
	var days := []
	for i in 20:
		var base := 6300+int(450*sin(i*0.8))+i*55
		days.append({"day":1767225600+i*86400,"open":base,"high":base+400,"low":base-400,"close":base+int(340*cos(i*0.8)),"volume":100+i})
	var hours := days.duplicate(true)
	for i in hours.size():
		hours[i].day = 1767225600 + i*3600
		hours[i].turnover = hours[i].volume * hours[i].open
		hours[i].trades = i+2
	app.pricewatch_reply.emit({"hourly":hours,"id":201,"msg":"","items":[{"id":201,"price":7050,"name":"祝福宝石"},{"id":202,"price":0,"name":"灵魂宝石"}],"daily":days,"history":[{"unit":7400}],"floor":7200,"limit":10,"count":1,"cooldown":10})
	watch.interval.pressed.emit()
	check(watch.daily and watch.price.text=="7050","daily candles preserve watch")
	await shot(watch,"daily")
	watch.hours.pressed.emit()
	check(watch.hourly and not watch.daily and watch.price.text=="7050","hourly switch")
	await shot(watch,"hourly")
	ui.queue_free()
	await process_frame
	print("trade_depth_verify ","PASS" if failures==0 else "FAIL")
	quit(1 if failures else 0)
