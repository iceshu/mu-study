extends SceneTree

# Offline protocol fixture; set MARKET_OUT for GL screenshots.
var failures := 0

func check(ok: bool, label: String) -> void:
	print("PASS: " if ok else "FAIL: ", label)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func frame() -> void:
	for i in 5:
		await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw

func shot(label: String) -> void:
	var dir := OS.get_environment("MARKET_OUT")
	if dir and DisplayServer.get_name() != "headless":
		var path := dir.path_join("%s-%dx%d.png" % [label, root.size.x, root.size.y])
		check(root.get_texture().get_image().save_png(path) == OK, path)

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280,720)
	var app := root.get_node("GameApp")
	app.offline = true
	app.inventory.apply_sync({"gold":2358100,"slots":[{"slot":3,"tplId":2,"count":1,"lvl":9,"exc":["atkPct"],"luck":true}]})
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await frame()
	hud._ensure_hud_phase2()
	hud._market_button.pressed.emit()
	var ui = hud.get_node("MarketUI")
	var fixture := {"action":"browse","ok":true,"now":100,"more":true,"config":{"fee":1,"tax":5,"hours":[24,48],"limit":10,"maxPrice":1000000000},"rows":[]}
	for i in 7:
		fixture.rows.append({"id":i+1,"seller":["暮色行者","长风","星河","橙子汽水","月落城","织梦","暮雨"][i],"mine":i==2,"expires":100+5000+i*14800,"price":[186000,32000,128800,5800,86000,34000,46000][i],"item":{"tplId":[9,201,15,101,11,28,13][i],"level":[9,0,7,0,5,4,3][i],"count":[1,5,1,20,1,1,1][i],"luck":i==0,"exc":[["excDmg","atkPct"],[],["hpPct","dmgRed"],[],["atkLvl"],["reflect"],[]][i]}})
	ui.request_seq = 42
	app._on_frame(1117,41,fixture)
	check(ui.listings.is_empty(), "late reply ignored")
	app._on_frame(1117,42,JSON.parse_string(JSON.stringify(fixture)))
	for size in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = size
		await frame()
		check(ui.rows.get_child_count()==7 and ui.more, "market rows and pagination")
		check(Rect2(Vector2.ZERO,Vector2(size)).encloses(ui.panel.get_global_rect()),"panel fits %s: %s" % [size, ui.panel.get_global_rect()])
		check(ui.rows.get_child(0).get_global_rect().end.x <= ui.panel.get_global_rect().end.x,"row fits")
		shot("market")
	ui._confirm_listing(fixture.rows[0])
	check(ui.confirmation.visible and "186,000" in ui.confirmation.dialog_text,"buy confirmation")
	ui.confirmation.hide()
	ui._relist(fixture.rows[2])
	var info := {"id":15,"floor":140000,"history":[{"unit":125000},{"unit":135500},{"unit":130000},{"unit":150000}],"items":[{"id":15,"name":"铠甲","price":145000}],"count":1,"limit":10,"cooldown":10,"msg":""}
	app.pricewatch_reply.emit(info)
	check(ui.price.text == "128800" and "涨20.0%" in ui.reference.text and ui.warning.visible, "relist prefills, trend and undercut")
	ui._watch(15)
	var watch = ui.get_node("PriceWatchUI")
	app.pricewatch_reply.emit(info)
	check(watch.selected == 15 and watch.price.text == "145000", "watch uses selected template")
	for size in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = size
		await frame()
		check(watch.items.get_child(0).size.x >= 180, "watch list button visible")
		shot("watch")
	watch.queue_free()
	await frame()
	for size in [Vector2i(1280,720),Vector2i(844,390)]:
		root.size = size
		await frame()
		check(ui.preview.get_global_rect().end.y <= ui.status.get_global_rect().position.y, "preview fits")
		shot("relist")
	ui._confirm_sale()
	check(ui.confirmation.title == "确认重挂" and "低价提醒" in ui.confirmation.dialog_text, "relist warns before payment")
	ui.confirmation.hide()
	ui.price.text_changed.emit("140000")
	check(not ui.warning.visible, "no false warning at floor")
	ui._change_tab(1)
	ui._confirm_listing(fixture.rows[2])
	check(ui.confirmation.title == "确认下架", "cancel confirmation")
	ui.confirmation.hide()
	ui.queue_free()
	await frame()
	hud.item_detail.show_item(3)
	await frame()
	check(hud.item_detail.list_market.visible, "bag CTA")
	hud.item_detail.list_market.pressed.emit()
	ui = hud.get_node("MarketUI")
	ui.request_seq = 43
	app._on_frame(1117,43,JSON.parse_string(JSON.stringify(fixture)))
	ui.price.text = "101"
	ui.price.text_changed.emit("101")
	await frame()
	check(ui.tab == 2 and ui.selected == 3 and "上架费 2 金" in ui.preview.text and "到账 96 金" in ui.preview.text,"sell selection, fee and tax")
	check("净得 94 金" in ui.preview.text, "net after upfront fee")
	shot("sell")
	root.size = Vector2i(1280,720)
	await frame()
	shot("sell")
	ui._confirm_sale()
	check(ui.confirmation.visible and "24 小时" in ui.confirmation.dialog_text,"sell confirmation")
	hud.queue_free()
	await frame()
	print("market_verify ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
