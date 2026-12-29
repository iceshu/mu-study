extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	print("PASS: " if ok else "FAIL: ", label)
	if not ok:
		failures += 1

func capture(ui, label: String) -> void:
	for i in 5:
		await process_frame
	var bounds := Rect2(Vector2.ZERO, Vector2(root.size))
	check(bounds.encloses(ui.panel.get_global_rect()), "panel fits " + str(root.size))
	check(ui.rows.get_child(0).get_global_rect().end.x <= ui.panel.get_global_rect().end.x, "row fits")
	if label == "bid":
		check(bounds.encloses(ui.bid_panel.get_global_rect()), "dialog fits")
	var dir := OS.get_environment("AUCTION_OUT")
	if dir and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var path := dir.path_join("%s-%dx%d.png" % [label, root.size.x, root.size.y])
		check(root.get_texture().get_image().save_png(path) == OK, path)

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.inventory.apply_sync({"gold":2358100,"slots":[{"slot":3,"tplId":2,"count":1,"lvl":9,"exc":["atkPct"],"luck":true}]})
	var ui = load("res://scripts/ui/market_ui.gd").new()
	root.add_child(ui)
	var data := {"action":"browse","ok":true,"now":100,"config":{"fee":1,"tax":5,"hours":[24,48],"auctionHours":[12,24,48],"increment":5,"extensionMinutes":5,"extensionCap":3,"limit":10,"maxPrice":1000000000},"rows":[]}
	for i in 6:
		var price: int = [186000,32000,128800,5800,86000,34000][i]
		var l := {"id":i+1,"seller":["暮色行者","长风","星河","橙子汽水","月落城","织梦"][i],"mine":i==4,"expires":100+186+i*14800,"price":price,"increment":5,"minimum":price*105/100,"item":{"tplId":[9,201,15,101,11,28][i],"level":[9,0,7,0,5,4][i],"count":[1,5,1,20,1,1][i],"luck":i==0,"exc":[["excDmg","atkPct"],[],["hpPct","dmgRed"],[],["atkLvl"],["reflect"]][i]}}
		if i % 2 == 0:
			l.buyout = price * 2
		if i == 1 or i == 2:
			l.myBid = price if i == 1 else 98000
			l.leading = i == 1
			l.watching = true
		data.rows.append(l)
	ui._change_tab(3)
	ui.request_seq = 31
	app._on_frame(1117,31,JSON.parse_string(JSON.stringify(data)))
	for size in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = size
		await capture(ui,"auction")
		check(ui.clocks.size()==6 and "剩余" in ui.clocks[0].text,"server countdown")
		ui._bid_dialog(ui.listings[0])
		check(ui.bid_input.text=="195300","minimum bid")
		await capture(ui,"bid")
		ui.bid_overlay.queue_free()
		await process_frame
	ui._change_tab(4)
	data.rows = data.rows.slice(1,3)
	ui.request_seq = 32
	app._on_frame(1117,32,data)
	await capture(ui,"my-bids")
	ui._change_tab(2)
	ui._select(3)
	ui.price.text = "50000"
	ui.price.text_changed.emit(ui.price.text)
	ui.buyout.text = "125000"
	await capture(ui,"auction-sell")
	ui._confirm_sale()
	check(ui.confirmation.visible and "125,000" in ui.confirmation.dialog_text and ui.hours.item_count==3,"auction sale")
	ui.queue_free()
	await process_frame
	print("auction_verify: ", "PASS" if failures==0 else "FAIL")
	quit(0 if failures==0 else 1)
