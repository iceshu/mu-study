extends SceneTree

var errors := 0
var requests := []

func check(ok: bool, msg: String) -> void:
	print("PASS " if ok else "FAIL ", msg)
	if not ok:
		errors += 1

func _initialize() -> void:
	call_deferred("run")

func capture(tag: String) -> void:
	var out := OS.get_environment("BAG_OUT")
	if out.is_empty(): return
	await create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.get_size() == root.size and image.save_png(out.path_join("%s_%dx%d.png" % [tag, root.size.x, root.size.y])) == OK, tag)

func run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var app := root.get_node("GameApp")
	app.offline = true
	app.recycle_include_blue = false
	app.inventory_command_requested.connect(func(cmd, payload): requests.append([cmd, payload]))
	var world = load("res://scripts/game/map_world.gd").new()
	world.tip = Label.new()
	world.add_child(world.tip)
	world._on_pick_up_result({"ok":true,"tplId":1,"count":1,"scoreDelta":18})
	check(world.tip.text.contains("+18"), "pickup compares against equipped slot")
	world._on_pick_up_result({"ok":true,"tplId":1,"count":0,"mailed":true,"scoreDelta":-5})
	check(world.tip.text.contains("已转邮件") and world.tip.text.contains("-5"), "mail overflow and downgrade")
	world.free()
	var hud = load("res://scripts/ui/mu_hud.gd").new()
	root.add_child(hud)
	await process_frame
	hud._ensure_hud_phase2()
	var panel = hud._bag_panel
	for vp in [Vector2i(1280,720), Vector2i(844,390)]:
		root.size = vp
		await process_frame
		requests.clear()
		var items := []
		for tpl in [1, 2, 3, 4, 14, 19, 101, 102, 201, 202, 203, 204, 205, 5, 6, 7]:
			items.append({"slot":items.size(), "tplId":tpl, "count":1 if tpl < 100 else 8})
		items[1].merge({"lvl":7,"score":227,"scoreDelta":90})
		items[2].exc = ["atk"]
		items[3].luck = true
		items.append({"slot":47,"tplId":8,"count":1})
		app.inventory.apply_sync({"capacity":48,"bagToken":"snapshot","gearScore":true,"slots":items,"gold":12880})
		hud.open_bag()
		await process_frame
		hud._on_item_pressed(0)
		hud.item_detail.favorite.pressed.emit()
		await capture("favorite")
		check(hud.item_detail.discard.disabled and app.inventory.locked(items[0]), "favorite lock")
		hud.item_detail.close()
		await capture("bag")
		check(not panel.search.get_global_rect().intersects(hud._item_buttons[0].get_global_rect()), "search clears grid")
		check(not panel.category.get_global_rect().intersects(panel.matches.get_global_rect()), "filter and count fit")
		check(hud._item_buttons[0].size.x >= 44, "touch target")
		panel.search.text = "8"
		panel.search.text_changed.emit("8")
		check(panel.page == 1 and panel.match_count == 1, "search jumps to second page")
		check(panel.recycle_button.text.ends_with(" 1"), "filtered preview count")
		await capture("filtered")
		panel.page_button.pressed.emit()
		check(panel.matches.text.contains("翻页"), "off-page match hint")
		panel.category.select(2)
		panel.category.item_selected.emit(2)
		check(panel.matches.text.contains("无匹配") and panel.space_warning.text.contains("31 / 48"), "empty result keeps global space")
		await capture("no_match")
		panel.clear_filters.pressed.emit()
		check(panel.clear_filters.disabled and panel.search.text.is_empty() and panel.category.selected == 0 and panel.page == 0 and requests.size() == 0, "local reset without sorting")
		panel.search.text = "8"
		panel.search.text_changed.emit("8")
		panel.sort_button.pressed.emit()
		check(panel.page == 0 and panel.search.text.is_empty() and panel.total_match_count == items.size(), "sort shows entire bag")
		check(requests.back() == [Proto.C2S_GEAR_SCORE, {"action":"sort"}] and app.inventory.bag.has(47), "sort waits for sync")
		check(panel.expand_button.text.contains("37120"), "expansion shortfall")
		panel.request_expand()
		await capture("shortfall")
		check(panel.confirm.get_ok_button().disabled and panel.confirm.dialog_text.contains("空余 31 → 39"), "insufficient gold and space preview")
		panel.confirm.hide()
		app.inventory.gold = 60000
		app.inventory.maximum = 52
		hud._refresh_inventory()
		panel.request_expand()
		await capture("expand")
		check(panel.confirm.dialog_text.contains("48 → 52") and panel.confirm.dialog_text.contains("剩余 10000"), "last expansion capped and balance shown")
		panel.confirm.hide()
		app.inventory.expand_cost += 1
		panel.confirm.confirmed.emit()
		check(requests.back()[0] == Proto.C2S_GEAR_SCORE, "changed price blocks purchase")
		panel.category.select(4)
		panel.category.item_selected.emit(4)
		check(panel.match_count == 1 and panel.recycle_preview(true).count == 0, "favorites excluded")
		panel.category.select(1)
		panel.category.item_selected.emit(1)
		check(panel.recycle_button.text.ends_with(" 6"), "all-page white preview count")
		panel.request_recycle()
		await capture("recycle")
		var heading: Label = panel.confirm.get_child(0).get_child(0)
		check(heading.text.contains("装备") and heading.text.contains("本页 5 件 + 其他页 1 件"), "preview explains cross-page selection")
		check(Rect2i(Vector2i.ZERO, vp).encloses(Rect2i(panel.confirm.position, panel.confirm.size)), "recycle fits")
		var n := requests.size()
		app.inventory.bag[0].lvl = 3
		panel.confirm.hide()
		panel.confirm.confirmed.emit()
		check(requests.size() == n, "stale preview blocked")
		panel.request_recycle()
		panel.confirm.hide()
		panel.confirm.confirmed.emit()
		var payload: Dictionary = requests.back()[1]
		check(payload.quality == "pick_white" and payload.token == "snapshot" and 47 in payload.slots and 0 not in payload.slots and 1 not in payload.slots and 2 not in payload.slots and 3 not in payload.slots, "safe recycle selection")
		hud.close_panel()
		await create_timer(0.25).timeout
		var shop = load("res://scripts/ui/shop_ui.gd").new()
		root.add_child(shop)
		shop.open_shop(1)
		shop.set_tab(true)
		shop._sell_all_white_gear()
		check(requests.size() == n + 1 and shop.batch_confirm.visible, "sale waits for confirmation")
		await capture("sell")
		check(Rect2i(Vector2i.ZERO, vp).encloses(Rect2i(shop.batch_confirm.position, shop.batch_confirm.size)), "sell fits")
		shop.batch_confirm.hide()
		shop.batch_confirm.confirmed.emit()
		check(requests.back()[1].quality == "sell" and requests.back()[1].slots == payload.slots, "safe sale selection")
		shop.queue_free()
		app.toggle_favorite(1)
		while items.size() < 48:
			items.append({"slot":items.size()-1, "tplId":101, "count":9})
		app.inventory.apply_sync({"capacity":48,"slots":items,"gearScore":true})
		hud.open_bag()
		await process_frame
		check(panel.space_warning.text.contains("已满") and panel.space_warning.text.contains("回收可腾 7 格"), "full bag shows recoverable space")
		await capture("full")
		app.inventory.bag.erase(46)
		panel.category.select(2)
		panel.category.item_selected.emit(2)
		check(panel.space_warning.text.contains("余 1 格") and not panel.space_warning.text.contains("回收"), "low space respects filter")
		hud.close_panel()
		await create_timer(0.25).timeout
		await process_frame
	hud.queue_free()
	await process_frame
	print("bag_verify: %d failures" % errors)
	quit(1 if errors else 0)
